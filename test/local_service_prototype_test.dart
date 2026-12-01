import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly_service/fly_service.dart';

Future<(int, Map<String, dynamic>, HttpHeaders)> call(
  Uri endpoint, {
  String path = '/v1/health',
  String? token,
  String method = 'GET',
  Map<String, String> headers = const {},
  String? body,
}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final request = await client.openUrl(method, endpoint.resolve(path));
    if (token != null) {
      request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
    }
    headers.forEach(request.headers.set);
    if (body != null) {
      request.contentLength = utf8.encode(body).length;
      request.write(body);
    }
    final response = await request.close().timeout(const Duration(seconds: 5));
    final text = await response.transform(utf8.decoder).join();
    return (
      response.statusCode,
      (jsonDecode(text) as Map).cast<String, dynamic>(),
      response.headers,
    );
  } finally {
    client.close(force: true);
  }
}

Future<String> dartExecutable() async {
  // Flutter's embedded test runtime cannot resolve package URIs via Isolate.
  // Resolve the pinned SDK from the generated package configuration instead.
  final config = File(
    '${Directory.current.path}/.dart_tool/package_config.json',
  );
  final data = jsonDecode(await config.readAsString()) as Map<String, dynamic>;
  final packages = data['packages'] as List<dynamic>;
  final flutter = packages.cast<Map<String, dynamic>>().singleWhere(
    (p) => p['name'] == 'flutter',
  );
  final root = Directory.fromUri(
    config.uri.resolve(flutter['rootUri'] as String),
  ).parent.parent;
  return '${root.path}/bin/cache/dart-sdk/bin/dart${Platform.isWindows ? '.exe' : ''}';
}

void main() {
  test('secure session tokens are canonical 256-bit values and distinct', () {
    final tokens = List.generate(100, (_) => ServiceSession.generateToken());
    expect(tokens.toSet().length, 100);
    for (final token in tokens) {
      expect(token.length, 43);
      expect(base64Url.decode(base64Url.normalize(token)), hasLength(32));
    }
  });

  test('session rejects malformed and noncanonical tokens without echoing', () {
    final now = DateTime.now().toUtc();
    for (final token in ['', 'secret-sentinel', 'a' * 44, '${'A' * 42}B']) {
      expect(
        () => ServiceSession(
          token: token,
          expiresAt: now.add(const Duration(minutes: 1)),
        ),
        throwsA(
          isA<FormatException>().having(
            (e) => e.toString().contains('secret-sentinel'),
            'does not echo input',
            false,
          ),
        ),
      );
    }
  });

  test(
    'session TTL is bounded, UTC, current and not extendable by request',
    () {
      final now = DateTime.utc(2026, 11, 24);
      final token = ServiceSession.generateToken();
      for (final expiry in [
        now,
        now.subtract(const Duration(seconds: 1)),
        now.add(const Duration(minutes: 11)),
        DateTime(2026, 11, 24, 0, 1),
      ]) {
        expect(
          () =>
              ServiceSession(token: token, expiresAt: expiry, clock: () => now),
          throwsFormatException,
        );
      }
    },
  );

  test('bearer auth, expiry and revocation fail closed', () {
    var now = DateTime.utc(2026, 11, 24);
    final token = ServiceSession.generateToken();
    final session = ServiceSession(
      token: token,
      expiresAt: now.add(const Duration(minutes: 1)),
      clock: () => now,
    );
    expect(session.authenticates('Bearer $token'), isTrue);
    for (final auth in [
      null,
      token,
      'bearer $token',
      'Bearer invalid',
      'Bearer ${ServiceSession.generateToken()}',
    ]) {
      expect(session.authenticates(auth), isFalse);
    }
    now = now.add(const Duration(minutes: 1));
    expect(session.authenticates('Bearer $token'), isFalse);
    now = now.subtract(const Duration(seconds: 1));
    session.revoke();
    expect(session.active, isFalse);
    expect(session.authenticates('Bearer $token'), isFalse);
  });

  group('real loopback HTTP', () {
    late LocalHealthService server;
    late String token;
    setUp(() async {
      token = ServiceSession.generateToken();
      server = await LocalHealthService.start(
        session: ServiceSession(
          token: token,
          expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 1)),
        ),
      );
    });
    tearDown(() async => server.close());

    test(
      'only binds loopback and reports a restricted bodyless health capability',
      () async {
        expect(server.endpoint.host, '127.0.0.1');
        expect(server.endpoint.port, greaterThan(0));
        final (status, json, headers) = await call(
          server.endpoint,
          token: token,
        );
        expect(status, 200);
        expect(json['apiVersion'], 1);
        expect(json['requestId'], matches(r'^[a-f0-9]{32}$'));
        expect(json['data'], {
          'service': 'fly-service',
          'status': 'ok',
          'capabilities': ['health.read'],
          'databaseAttached': false,
        });
        expect(headers.value('cache-control'), 'no-store');
        expect(headers.value('x-content-type-options'), 'nosniff');
        expect(headers.value('access-control-allow-origin'), isNull);
        expect(jsonEncode(json), isNot(contains(token)));
      },
    );

    test(
      'unauthorized/wrong token never disclose capabilities or supplied input',
      () async {
        for (final supplied in [
          null,
          'sentinel-secret',
          ServiceSession.generateToken(),
        ]) {
          final (status, json, _) = await call(
            server.endpoint,
            token: supplied,
          );
          expect(status, 401);
          expect(json['error']['code'], 'unauthorized');
          expect(json['data'], isNull);
          expect(jsonEncode(json), isNot(contains('sentinel-secret')));
        }
      },
    );

    for (final origin in [
      'null',
      'https://evil.example',
      'chrome-extension://unpaired',
    ]) {
      test(
        'refuses browser Origin $origin even with valid native token',
        () async {
          final (status, json, _) = await call(
            server.endpoint,
            token: token,
            headers: {'Origin': origin},
          );
          expect(status, 403);
          expect(json['error']['code'], 'request_denied');
        },
      );
    }

    test('refuses browser fetch metadata without Origin', () async {
      final (status, _, _) = await call(
        server.endpoint,
        token: token,
        headers: {'Sec-Fetch-Site': 'cross-site'},
      );
      expect(status, 403);
    });

    for (final host in [
      'evil.example',
      '127.0.0.1:1',
      '127.0.0.1.evil.example:80',
    ]) {
      test('refuses untrusted Host $host', () async {
        final (status, _, _) = await call(
          server.endpoint,
          token: token,
          headers: {'Host': host},
        );
        expect(status, 403);
      });
    }

    test('accepts explicit matching localhost authority', () async {
      final (status, _, _) = await call(
        server.endpoint,
        token: token,
        headers: {'Host': 'localhost:${server.endpoint.port}'},
      );
      expect(status, 200);
    });

    test(
      'never exposes business, SQL, files or token-in-query routes',
      () async {
        for (final path in [
          '/v1/customers',
          '/v1/commands',
          '/sql',
          '/api/sync/pull',
          '/files/fly.db',
          '/v1/health?token=$token',
        ]) {
          final (status, json, _) = await call(
            server.endpoint,
            token: token,
            path: path,
          );
          expect(status, 404);
          expect(json['data'], isNull);
          expect(jsonEncode(json), isNot(contains(token)));
        }
      },
    );

    test('rejects mutation methods and preflights', () async {
      for (final method in ['POST', 'PUT', 'DELETE', 'OPTIONS']) {
        final (status, _, _) = await call(
          server.endpoint,
          token: token,
          method: method,
        );
        expect(status, 405);
      }
    });

    test(
      'rejects a request body without buffering unbounded contents',
      () async {
        final (status, _, _) = await call(
          server.endpoint,
          token: token,
          body: 'private-data',
        );
        expect(status, 413);
      },
    );

    test(
      'port collision fails and shutdown releases the port idempotently',
      () async {
        final endpoint = server.endpoint;
        final otherSession = ServiceSession(
          token: ServiceSession.generateToken(),
          expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 1)),
        );
        await expectLater(
          LocalHealthService.start(session: otherSession, port: endpoint.port),
          throwsA(isA<SocketException>()),
        );
        await Future.wait([server.close(), server.close(), server.done]);
        final socket = await ServerSocket.bind(
          InternetAddress.loopbackIPv4,
          endpoint.port,
        );
        await socket.close();
      },
    );
  });

  test('TTL closes a listening server without polling', () async {
    final server = await LocalHealthService.start(
      session: ServiceSession(
        token: ServiceSession.generateToken(),
        expiresAt: DateTime.now().toUtc().add(
          const Duration(milliseconds: 150),
        ),
      ),
    );
    await server.done.timeout(const Duration(seconds: 3));
    await server.close();
  });

  test('invalid port and revoked session never bind', () async {
    final session = ServiceSession(
      token: ServiceSession.generateToken(),
      expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 1)),
    );
    await expectLater(
      LocalHealthService.start(session: session, port: -1),
      throwsArgumentError,
    );
    await expectLater(
      LocalHealthService.start(session: session, port: 65536),
      throwsArgumentError,
    );
    session.revoke();
    await expectLater(
      LocalHealthService.start(session: session),
      throwsArgumentError,
    );
  });

  test('standalone Dart process authenticates, hides secrets and exits on parent EOF', () async {
    final process = await Process.start(await dartExecutable(), [
      'bin/fly_service.dart',
    ], workingDirectory: '${Directory.current.path}/packages/fly_service');
    final output = StreamIterator(
      process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
    );
    final errors = process.stderr.transform(utf8.decoder).join();
    final token = ServiceSession.generateToken();
    try {
      process.stdin.writeln(
        jsonEncode({
          'token': token,
          'expiresAt': DateTime.now()
              .toUtc()
              .add(const Duration(minutes: 1))
              .toIso8601String(),
        }),
      );
      await process.stdin.flush();
      expect(
        await output.moveNext().timeout(const Duration(seconds: 20)),
        isTrue,
      );
      final line = output.current;
      expect(line, isNot(contains(token)));
      final ready = jsonDecode(line) as Map;
      expect(ready['type'], 'ready');
      final (status, json, _) = await call(
        Uri.parse(ready['endpoint'] as String),
        token: token,
      );
      expect(status, 200);
      expect(json['data']['databaseAttached'], false);
      await process.stdin.close();
      expect(await process.exitCode.timeout(const Duration(seconds: 5)), 0);
      expect(await errors, isEmpty);
    } finally {
      process.kill();
      await output.cancel();
    }
  });

  for (final input in [
    '',
    '{"token":"SENTINEL","expiresAt":"invalid"}\n',
    '${'SENTINEL' * 150}\n',
    '{}\n',
    '{"token":"SENTINEL"}\n',
  ]) {
    test(
      'bootstrap rejects malformed or oversized input without echo',
      () async {
        final process = await Process.start(await dartExecutable(), [
          'bin/fly_service.dart',
        ], workingDirectory: '${Directory.current.path}/packages/fly_service');
        final out = process.stdout.transform(utf8.decoder).join();
        final err = process.stderr.transform(utf8.decoder).join();
        process.stdin.write(input);
        await process.stdin.flush();
        await process.stdin.close();
        expect(await process.exitCode.timeout(const Duration(seconds: 20)), 1);
        expect(await out, isEmpty);
        expect(await err, 'service_start_failed\n');
      },
    );
  }

  test('standalone process expires with parent pipe still open', () async {
    final process = await Process.start(await dartExecutable(), [
      'bin/fly_service.dart',
    ], workingDirectory: '${Directory.current.path}/packages/fly_service');
    final lines = StreamIterator(
      process.stdout.transform(utf8.decoder).transform(const LineSplitter()),
    );
    final errors = process.stderr.transform(utf8.decoder).join();
    try {
      // Give the Dart compiler startup headroom; expiry is still an absolute
      // deadline, and the parent pipe remains open throughout the assertion.
      final expiresAt = DateTime.now().toUtc().add(const Duration(seconds: 15));
      process.stdin.writeln(
        jsonEncode({
          'token': ServiceSession.generateToken(),
          'expiresAt': expiresAt.toIso8601String(),
        }),
      );
      await process.stdin.flush();
      expect(
        await lines.moveNext().timeout(const Duration(seconds: 10)),
        isTrue,
      );
      expect((jsonDecode(lines.current) as Map)['type'], 'ready');
      expect(await process.exitCode.timeout(const Duration(seconds: 20)), 0);
      expect(
        DateTime.now().toUtc().isBefore(
          expiresAt.subtract(const Duration(milliseconds: 100)),
        ),
        isFalse,
      );
      expect(await errors, isEmpty);
    } finally {
      process.kill();
      await lines.cancel();
      await process.stdin.close();
    }
  });

  test('CLI refuses credentials in arguments without echoing them', () async {
    final process = await Process.start(await dartExecutable(), [
      'bin/fly_service.dart',
      '--token=SENTINEL',
    ], workingDirectory: '${Directory.current.path}/packages/fly_service');
    final out = process.stdout.transform(utf8.decoder).join();
    final err = process.stderr.transform(utf8.decoder).join();
    await process.stdin.close();
    expect(await process.exitCode.timeout(const Duration(seconds: 10)), 64);
    expect(await out, isEmpty);
    expect(await err, 'service_configuration_invalid\n');
  });
}
