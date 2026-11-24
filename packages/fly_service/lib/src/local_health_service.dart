import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'service_session.dart';

/// An opt-in prototype: no DB, file access, browser grants or outbound requests.
final class LocalHealthService {
  LocalHealthService._(this._server, this._session) {
    _server.idleTimeout = const Duration(seconds: 5);
    _expiry = Timer(_session.remaining, () => unawaited(close()));
    _subscription = _server.listen(
      _dispatch,
      onError: (Object _) => unawaited(close()),
      onDone: () => unawaited(close()),
    );
  }

  final HttpServer _server;
  final ServiceSession _session;
  final _random = Random.secure();
  late final Timer _expiry;
  late final StreamSubscription<HttpRequest> _subscription;
  final _done = Completer<void>();
  Future<void>? _closing;
  int _inFlight = 0;
  static const maximumConcurrentRequests = 16;

  static Future<LocalHealthService> start({
    required ServiceSession session,
    int port = 0,
  }) async {
    if (!session.active || port < 0 || port > 65535) {
      throw ArgumentError('Invalid service configuration');
    }
    // Deliberately no address override, discovery, LAN or shared port binding.
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    if (!session.active) {
      await server.close(force: true);
      throw StateError('Service session expired');
    }
    return LocalHealthService._(server, session);
  }

  Uri get endpoint =>
      Uri(scheme: 'http', host: '127.0.0.1', port: _server.port);
  Future<void> get done => _done.future;

  void _dispatch(HttpRequest request) {
    if (_closing != null || _inFlight >= maximumConcurrentRequests) {
      unawaited(_respond(request, 503, error: 'service_unavailable'));
      return;
    }
    _inFlight++;
    unawaited(_handle(request).whenComplete(() => _inFlight--));
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      final remote = request.connectionInfo?.remoteAddress;
      final host = request.headers[HttpHeaders.hostHeader];
      final expectedHosts = {
        '127.0.0.1:${_server.port}',
        'localhost:${_server.port}',
      };
      if (remote?.isLoopback != true ||
          host == null ||
          host.length != 1 ||
          !expectedHosts.contains(host.single.toLowerCase()) ||
          request.requestedUri.scheme != 'http') {
        return await _respond(request, 403, error: 'request_denied');
      }
      // Includes Origin: null; no website/extension is provisioned in this MVP.
      if (request.headers['origin'] != null ||
          request.headers['sec-fetch-site'] != null) {
        return await _respond(request, 403, error: 'request_denied');
      }
      final auth = request.headers[HttpHeaders.authorizationHeader];
      if (auth == null ||
          auth.length != 1 ||
          !_session.authenticates(auth.single)) {
        return await _respond(request, 401, error: 'unauthorized');
      }
      if (request.uri.query.isNotEmpty || request.uri.path != '/v1/health') {
        return await _respond(request, 404, error: 'not_found');
      }
      if (request.method != 'GET') {
        return await _respond(request, 405, error: 'method_not_allowed');
      }
      // Health is bodyless. Refuse streaming/unknown bodies without buffering.
      if (request.contentLength > 0 ||
          request.headers[HttpHeaders.transferEncodingHeader] != null) {
        return await _respond(request, 413, error: 'body_not_allowed');
      }
      await _respond(
        request,
        200,
        data: const {
          'service': 'fly-service',
          'status': 'ok',
          'capabilities': ['health.read'],
          'databaseAttached': false,
        },
      );
    } on Object {
      await _respond(request, 400, error: 'invalid_request');
    }
  }

  Future<void> _respond(
    HttpRequest request,
    int status, {
    String? error,
    Map<String, Object?>? data,
  }) async {
    try {
      final response = request.response;
      response.statusCode = status;
      response.persistentConnection = false;
      response.headers
        ..contentType = ContentType.json
        ..set(HttpHeaders.cacheControlHeader, 'no-store')
        ..set('X-Content-Type-Options', 'nosniff');
      final id = List.generate(
        16,
        (_) => _random.nextInt(256),
      ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      response.write(
        jsonEncode({
          'apiVersion': 1,
          'requestId': id,
          if (error != null)
            'error': {'code': error, 'retryable': status == 503}
          else
            'data': data,
        }),
      );
      await response.close().timeout(const Duration(seconds: 2));
    } on Object {
      // Broken clients do not expose payloads, headers, credentials or traces.
    }
  }

  Future<void> close() => _closing ??= _close();

  Future<void> _close() async {
    _expiry.cancel();
    _session.revoke();
    await _server.close(force: true);
    await _subscription.cancel();
    if (!_done.isCompleted) _done.complete();
  }
}
