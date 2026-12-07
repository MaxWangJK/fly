import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
// ignore: experimental_member_use
import 'package:drift/remote.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../storage/data_paths.dart';
import '../database/app_database.dart';
import 'business_service.dart';
import 'credential_vault.dart';
import 'service_identity.dart';
import 'wire_channel.dart';

final class ServiceClient {
  ServiceClient._(this.root, this.endpoint, this.identity);
  final String root;
  final Uri endpoint;
  final ServiceIdentity identity;
  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 2);
  void Function()? onDisconnect;
  final _sockets = <WebSocket>{};

  static String get bundledExecutable => Platform.isMacOS
      ? p.normalize(
          p.join(
            p.dirname(Platform.resolvedExecutable),
            '..',
            'Helpers',
            'fly_service',
            'bin',
            'fly_service',
          ),
        )
      : p.join(
          p.dirname(Platform.resolvedExecutable),
          'fly_service',
          'bin',
          'fly_service.exe',
        );

  static Future<ServiceClient> connect(
    String root, {
    String? executable,
    CredentialVault? vault,
    bool launch = true,
  }) async {
    final canonical = await Directory(root).resolveSymbolicLinks();
    final identity = ServiceIdentity.loadOrCreate(
      canonical,
      vault ?? CredentialVault.system(),
    );
    var incompatible = false;
    Future<ServiceClient?> discover() async {
      ServiceClient? client;
      try {
        final value = jsonDecode(
          await File(DataPaths(canonical).discovery).readAsString(),
        ) as Map;
        final uri = Uri.parse(value['endpoint'] as String);
        if (value['protocol'] != 1 ||
            uri.scheme != 'http' ||
            uri.host != '127.0.0.1' ||
            !uri.hasPort ||
            uri.userInfo.isNotEmpty ||
            uri.path.isNotEmpty ||
            uri.hasQuery ||
            uri.hasFragment) {
          return null;
        }
        client = ServiceClient._(canonical, uri, identity);
        final status = await client
            .request('GET', '/v1/status')
            .timeout(const Duration(seconds: 2));
        if (status['protocol'] != 1 ||
            status['schema'] != 28 ||
            !(status['features'] as List? ?? []).contains(
              'ai.business.workflow.v1',
            )) {
          incompatible = true;
          throw StateError('service_version_mismatch');
        }
        return client;
      } catch (_) {
        client?.dispose();
        return null;
      }
    }

    final existing = await discover();
    if (existing != null) return existing;
    if (incompatible) throw StateError('service_version_mismatch');
    if (!launch) throw StateError('service_not_running');
    final binary = File(executable ?? bundledExecutable).absolute.path;
    if (!await File(binary).exists()) {
      throw StateError('service_binary_missing');
    }
    await Process.start(
      binary,
      ['--root', canonical],
      mode: ProcessStartMode.detached,
      runInShell: false,
    );
    // An old database may need a consistent snapshot and several migrations.
    // Bound total startup time instead of assuming a fresh database's ~8s boot.
    final startup = Stopwatch()..start();
    while (startup.elapsed < const Duration(seconds: 60)) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final client = await discover();
      if (client != null) return client;
    }
    throw StateError('service_start_failed');
  }

  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, Object?>? body,
    String? commandId,
  }) async {
    final request = await _http.openUrl(method, endpoint.resolve(path));
    // RPC calls are short and infrequent; don't retain an HTTP connection across
    // service restarts. Live notifications use the dedicated WebSocket channel.
    request.persistentConnection = false;
    request.followRedirects = false;
    request.headers.set(
      HttpHeaders.authorizationHeader,
      'Bearer ${identity.desktop}',
    );
    if (commandId != null) request.headers.set('Idempotency-Key', commandId);
    if (body != null) {
      final bytes = utf8.encode(jsonEncode(body));
      request.headers.contentType = ContentType.json;
      request.contentLength = bytes.length;
      request.add(bytes);
    }
    final response = await request.close();
    final decoded =
        jsonDecode(await utf8.decodeStream(response)) as Map<String, dynamic>;
    if (response.statusCode != 200) {
      throw BusinessFailure(
        (decoded['error'] as Map?)?['code'] as String? ?? 'service_unavailable',
        status: response.statusCode,
      );
    }
    return (decoded['data'] as Map).cast<String, dynamic>();
  }

  Future<Map<String, dynamic>> command(
    String kind,
    Map<String, Object?> body, {
    String? id,
    String? commandId,
  }) => request(
    id == null ? 'POST' : 'PUT',
    '/v1/$kind${id == null ? '' : '/${Uri.encodeComponent(id)}'}',
    body: body,
    commandId: commandId ?? const Uuid().v4(),
  ).timeout(const Duration(seconds: 20));

  Future<DatabaseConnection> databaseConnection() async {
    final socket = await WebSocket.connect(
      endpoint.replace(scheme: 'ws', path: '/internal/desktop-db').toString(),
      headers: {
        HttpHeaders.authorizationHeader: 'Bearer ${identity.desktop}',
        'X-Fly-Desktop-Protocol': 'drift-2.34.3',
      },
    ).timeout(const Duration(seconds: 3));
    socket.pingInterval = const Duration(seconds: 45);
    _sockets.add(socket);
    socket.done.whenComplete(() {
      _sockets.remove(socket);
      onDisconnect?.call();
    }).ignore();
    return connectToRemoteAndInitialize(websocketChannel(socket));
  }

  Future<void> stop() async {
    await request('POST', '/internal/stop');
  }

  Stream<List<Map<String, dynamic>>> watchView(
    AppDatabase database,
    String kind,
    Map<String, Object?> filter,
    Set<String> tables,
  ) {
    late StreamController<List<Map<String, dynamic>>> controller;
    StreamSubscription<Object?>? subscription;
    var canceled = false, running = false, dirty = true;
    Future<void> refresh() async {
      if (running || canceled) return;
      running = true;
      try {
        while (dirty && !canceled) {
          dirty = false;
          final rows = <Map<String, dynamic>>[];
          int? offset = 0;
          do {
            final page = await request(
              'POST',
              '/v1/$kind/query',
              body: {...filter, 'offset': offset, 'limit': 500},
            );
            rows.addAll(
              (page['items'] as List).map(
                (item) => (item as Map).cast<String, dynamic>(),
              ),
            );
            offset = page['nextOffset'] as int?;
          } while (offset != null && !canceled);
          if (!canceled) controller.add(rows);
        }
      } catch (error, stack) {
        if (!canceled) controller.addError(error, stack);
      } finally {
        running = false;
      }
    }

    controller = StreamController(
      onListen: () {
        // Subscribe before the first read so a concurrent write cannot be missed.
        subscription = database.tableUpdates().listen((updates) {
          if (updates.any((update) => tables.contains(update.table))) {
            dirty = true;
            unawaited(refresh());
          }
        });
        unawaited(refresh());
      },
      onCancel: () async {
        canceled = true;
        await subscription?.cancel();
      },
    );
    return controller.stream;
  }

  void dispose() {
    _http.close(force: true);
    for (final socket in _sockets.toList()) {
      socket.pingInterval = null;
      socket.close().ignore();
    }
  }
}
