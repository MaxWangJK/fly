import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/browser_chat_bindings.dart';
import 'package:fly/core/local_service/browser_workspace.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/business_service.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/service_client.dart';

class _Vault implements CredentialVault {
  final _values = <String, String>{};
  @override
  String? read(String key) => _values[key];
  @override
  void write(String key, String secret) => _values[key] = secret;
  @override
  void delete(String key) => _values.remove(key);
}

void main() {
  final extension = 'a' * 32;
  final profile = '1' * 32;

  test('file-rate nonce window exceeds legacy ceiling but remains bounded and rejects replay', () {
    var now = DateTime.utc(2026, 11, 30, 12);
    final vault = _Vault(),
        bridge = BrowserBridge(
          'synthetic-window-root',
          vault,
          clock: () => now,
        );
    bridge.enable();
    final secret = vault.read(browserVaultKey('synthetic-window-root'))!;
    void request(int i) {
      final nonce = i.toRadixString(16).padLeft(32, '0'),
          time = now.millisecondsSinceEpoch;
      final data = <String, dynamic>{};
      bridge.authenticate(
        'Bearer ${browserProof(secret, ['instance', 'files', extension, profile, nonce, '$time', jsonEncode(data)])}',
        {
          'extension': extension,
          'profile': profile,
          'nonce': nonce,
          'time': time,
          'data': data,
        },
        'instance',
        'files',
      );
    }

    for (var i = 0; i < 8192; i++) {
      request(i);
    }
    expect(
      () => request(0),
      throwsA(isA<BusinessFailure>().having((e) => e.status, 'replay', 409)),
    );
    expect(
      () => request(8192),
      throwsA(
        isA<BusinessFailure>().having((e) => e.status, 'bounded busy', 429),
      ),
    );
    now = now.add(const Duration(seconds: 31));
    request(8192);
  });

  test(
    'workspace pages the actual Service projection beyond 100 customers',
    () async {
      final root = await Directory.systemTemp.createTemp('fly-chrome-pages-');
      final server = await LocalBusinessServer.start(
        root.path,
        vault: _Vault(),
      );
      try {
        server.browser.enable();
        final pending = server.browser.native('pair', extension, profile);
        server.browser.desktop('approve', {
          'code': pending['code'],
          'scopes': ['customers.read'],
        });
        final db = server.database;
        final now = DateTime.now();
        final workspace = BrowserWorkspace(server.business, server.browser);
        Future<Map<String, Object?>> page(int offset, [String query = '']) =>
            workspace.read(
              {
                'view': 'customers',
                'offset': offset,
                'limit': 20,
                'query': query,
              },
              extension,
              profile,
            );
        expect((await page(0))['total'], 0);
        await db.batch(
          (batch) => batch.insertAll(db.customers, [
            for (var index = 0; index < 1000; index++)
              CustomersCompanion.insert(
                id: 'synthetic-page-$index',
                name: 'Synthetic customer $index',
                sortOrder: index,
                createdAt: now,
                updatedAt: now,
              ),
          ]),
        );
        final unique = <String>{};
        int? offset = 0;
        do {
          final result = await page(offset!);
          expect(result['total'], 1000);
          for (final row in (result['items'] as List).cast<Map>()) {
            expect(unique.add(row['id'] as String), isTrue);
          }
          offset = result['nextOffset'] as int?;
        } while (offset != null);
        expect(unique, hasLength(1000));
        final filtered = await page(0, 'customer 999');
        expect(filtered['total'], 1);
        expect(filtered['nextOffset'], isNull);
      } finally {
        await server.close();
        await root.delete(recursive: true);
      }
    },
  );

  test('chat binding is scoped, versioned, idempotent, and durable', () async {
    final root = await Directory.systemTemp.createTemp('fly-chat-binding-');
    final vault = _Vault();
    var server = await LocalBusinessServer.start(root.path, vault: vault);
    final identity = {'account': '1' * 32, 'conversation': '2' * 32};
    Future<Map<String, Object?>> call(
      String view, [
      Map<String, Object?> args = const {},
    ]) => BrowserChatBindings(
      server.business,
      server.browser,
    ).handle({'view': view, ...identity, ...args}, extension, profile);
    Matcher code(String code) =>
        throwsA(isA<BusinessFailure>().having((e) => e.code, 'code', code));
    try {
      final customer = await server.business.customers.createCustomer(
        name: 'Synthetic Harbor',
      );
      await expectLater(call('chat_lookup'), code('browser_unpaired'));
      server.browser.enable();
      final pairing = server.browser.native('pair', extension, profile)['code'];
      final grant = '$extension:$profile';
      const read = ['customers.read', 'chat.bindings.read'];
      server.browser.desktop('approve', {'code': pairing, 'scopes': read});
      expect((await call('chat_lookup'))['version'], 0);
      final command = {
        'customerId': customer.id,
        'version': 0,
        'command': '3' * 32,
        'confirmed': true,
      };
      await expectLater(call('chat_bind', command), code('scope_required'));
      server.browser.desktop('update', {
        'id': grant,
        'scopes': [...read, 'chat.bindings.write'],
      });
      await expectLater(
        call('chat_bind', {...command, 'confirmed': false}),
        code('invalid_request'),
      );
      await expectLater(
        call('chat_bind', {...command, 'customerId': 'missing'}),
        code('customer_not_found'),
      );
      expect((await call('chat_bind', command))['version'], 1);
      expect((await call('chat_bind', command))['version'], 1);
      await expectLater(
        call('chat_bind', {...command, 'command': '4' * 32}),
        code('binding_conflict'),
      );
      expect(
        (await call('chat_lookup', {'account': '5' * 32}))['customer'],
        isNull,
      );
      await server.close();
      server = await LocalBusinessServer.start(root.path, vault: vault);
      expect(
        ((await call('chat_lookup'))['customer'] as Map)['name'],
        'Synthetic Harbor',
      );
      final removed = await call('chat_unbind', {
        'command': '6' * 32,
        'version': 1,
        'confirmed': true,
      });
      expect(removed, {
        'platform': 'whatsapp',
        'version': 2,
        'customer': null,
        'missingCustomer': false,
      });
      await expectLater(call('chat_bind', command), code('binding_conflict'));
      server.browser.desktop('revoke', {'id': grant});
      await expectLater(call('chat_lookup'), code('browser_unpaired'));
    } finally {
      await server.close();
      await root.delete(recursive: true);
    }
  });

  test('pairing is expiring, single use and explicitly scoped', () {
    final vault = _Vault();
    var now = DateTime.utc(2026, 11, 30);
    BrowserBridge bridge() =>
        BrowserBridge('work-root', vault, clock: () => now);
    final access = bridge()..enable();
    final stale = access.native('pair', extension, profile)['code'];
    now = now.add(const Duration(minutes: 5));
    expect(
      () => access.desktop('approve', {'code': stale, 'scopes': []}),
      throwsA(isA<BusinessFailure>()),
    );
    final code = access.native('pair', extension, profile)['code'];
    expect(access.native('status', extension, '2' * 32)['state'], 'unpaired');
    expect(
      () => access.desktop('approve', {
        'code': code,
        'scopes': ['desktop.sql'],
      }),
      throwsA(isA<BusinessFailure>()),
    );
    access.desktop('approve', {
      'code': code,
      'scopes': ['customers.read'],
    });
    expect(
      () => access.desktop('approve', {'code': code, 'scopes': []}),
      throwsA(isA<BusinessFailure>()),
    );
    final restarted = bridge();
    expect(restarted.native('status', extension, profile)['scopes'], [
      'customers.read',
    ]);
    final key = '$extension:$profile';
    restarted.desktop('update', {'id': key, 'scopes': []});
    expect(restarted.native('status', extension, profile)['scopes'], isEmpty);
    restarted.desktop('revoke', {'id': key});
    expect(restarted.native('status', extension, profile)['state'], 'unpaired');
    expect(
      BrowserBridge(
        'different-root',
        vault,
      ).native('status', extension, profile)['state'],
      'unpaired',
    );
  });

  test('real loopback rejects browser origin, unsigned requests, replay and privilege escalation', () async {
    final root = await Directory.systemTemp.createTemp('fly-chrome-test-');
    final vault = _Vault();
    final server = await LocalBusinessServer.start(root.path, vault: vault);
    final desktop = await ServiceClient.connect(
      root.path,
      vault: vault,
      launch: false,
    );
    final http = HttpClient();
    try {
      await desktop.request('POST', '/internal/browser/enable', body: {});
      final discovery = jsonDecode(
        await File('${root.path}/.fly-service.json').readAsString(),
      ) as Map;
      final instance = discovery['browserInstance'] as String;
      final secret = vault.read(browserVaultKey(desktop.root))!;
      expect(jsonEncode(discovery), isNot(contains(secret)));
      final time = DateTime.now().millisecondsSinceEpoch;
      final nonce = browserRandom(16);
      final body = utf8.encode(
        jsonEncode({
          'extension': extension,
          'profile': profile,
          'nonce': nonce,
          'time': time,
          'data': {},
        }),
      );
      final proof = browserProof(secret, [
        instance,
        'pair',
        extension,
        profile,
        nonce,
        '$time',
        '{}',
      ]);
      Future<(int, Map)> send(
        String path, {
        String? bearer,
        bool origin = false,
        List<int>? bytes,
      }) async {
        final request = await http.postUrl(server.endpoint.resolve(path));
        if (origin) {
          request.headers.set('Origin', 'chrome-extension://$extension');
        }
        if (bearer != null) {
          request.headers.set('Authorization', 'Bearer $bearer');
        }
        request.headers.contentType = ContentType.json;
        request.contentLength = (bytes ?? body).length;
        request.add(bytes ?? body);
        final response = await request.close();
        return (
          response.statusCode,
          jsonDecode(await utf8.decodeStream(response)) as Map,
        );
      }

      expect((await send('/v1/browser/pair')).$1, 401);
      expect(
        (await send('/v1/browser/pair', bearer: proof, origin: true)).$1,
        403,
      );
      expect((await send('/v1/browser/status', bearer: proof)).$1, 401);
      expect(
        (await send(
          '/internal/browser/list',
          bearer: server.identity.business,
        )).$1,
        403,
      );
      expect((await send('/internal/browser/approve', bearer: proof)).$1, 401);
      expect((await send('/v1/customers', bearer: proof)).$1, 401);
      expect((await send('/internal/desktop-db', bearer: proof)).$1, 401);
      final valid = await send('/v1/browser/pair', bearer: proof);
      expect(valid.$1, 200);
      final signed = valid.$2['data'] as Map;
      final payload = signed['payload'] as String;
      expect(signed['proof'], browserProof(secret, [instance, nonce, payload]));
      expect((jsonDecode(payload) as Map)['state'], 'pending');
      expect((await send('/v1/browser/pair', bearer: proof)).$1, 409);
      expect(
        (await desktop.request(
          'POST',
          '/internal/browser/list',
          body: {},
        ))['pending'],
        hasLength(1),
      );
      final pairingCode = (jsonDecode(payload) as Map)['code'];
      await desktop.request(
        'POST',
        '/internal/browser/approve',
        body: {
          'code': pairingCode,
          'scopes': ['customers.read'],
        },
      );
      await server.business.customers.createCustomer(name: 'Synthetic Harbor');
      await server.business.customers.createCustomer(name: 'Synthetic Grove');
      Future<Map<String, dynamic>> workspace(
        String view,
        String query,
        int limit,
      ) async {
        final time = DateTime.now().millisecondsSinceEpoch;
        final nonce = browserRandom(16);
        final request = {
          'sealed': await encryptBrowserWorkspace(secret, {
            'view': view,
            'query': query,
            'limit': limit,
            'offset': 0,
          }),
        };
        if (query.isNotEmpty) expect(request['sealed'], isNot(contains(query)));
        final authorization = browserProof(secret, [
          instance,
          'workspace',
          extension,
          profile,
          nonce,
          '$time',
          jsonEncode(request),
        ]);
        final reply = await send(
          '/v1/browser/workspace',
          bearer: authorization,
          bytes: utf8.encode(
            jsonEncode({
              'extension': extension,
              'profile': profile,
              'nonce': nonce,
              'time': time,
              'data': request,
            }),
          ),
        );
        expect(reply.$1, 200);
        final response = reply.$2['data'] as Map;
        final payload = response['payload'] as String;
        expect(
          response['proof'],
          browserProof(secret, [instance, nonce, payload]),
        );
        return jsonDecode(payload) as Map<String, dynamic>;
      }

      final encrypted = await workspace('customers', 'Harbor', 3);
      expect(encrypted['state'], 'ready');
      expect(encrypted['sealed'], isNot(contains('Harbor')));
      final page = await decryptBrowserWorkspace(
        secret,
        encrypted['sealed'] as String,
      );
      expect(page['total'], 1);
      final projection = (page['items'] as List).single as Map;
      expect(projection['name'], 'Synthetic Harbor');
      expect(
        projection.keys,
        unorderedEquals([
          'id',
          'name',
          'company_name',
          'country',
          'status',
          'next_follow_up_date',
        ]),
      );
      expect((await workspace('tasks', '', 3))['state'], 'scope_required');
      expect((await workspace('customers', '', 21))['state'], 'invalid_page');
      await desktop.request(
        'POST',
        '/internal/browser/revoke',
        body: {'id': '$extension:$profile'},
      );
      expect(
        (await workspace('customers', '', 3))['state'],
        'browser_unpaired',
      );
    } finally {
      http.close(force: true);
      desktop.dispose();
      await server.close();
      await root.delete(recursive: true);
    }
  });
}
