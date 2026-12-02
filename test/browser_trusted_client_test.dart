import 'package:flutter_test/flutter_test.dart';

import 'dart:convert';
import 'dart:io';

import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/business_service.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/service_client.dart';

class _Vault implements CredentialVault {
  final values = <String, String>{};
  @override
  String? read(String key) => values[key];
  @override
  void write(String key, String value) => values[key] = value;
  @override
  void delete(String key) => values.remove(key);
}

void main() {
  const ext = trustedBrowserExtension,
      profile = '11111111111111111111111111111111';
  final hash = 'b' * 64;
  Map<String, dynamic> host() => {
    'trustedClient': 1,
    'chromeParentVerified': true,
    'hostSha256': hash,
    'nativeHostVersion': '1.1.0',
  };
  void enable(BrowserBridge b, {bool migrate = false}) => b.desktop(
    'trust_enable',
    {'confirmed': true, 'hostSha256': hash, 'migrateExisting': migrate},
  );
  test('automatic trust needs explicit Desktop opt in, pinned host, verified Chrome parent and exact extension', () {
    final b = BrowserBridge('trust-root', _Vault());
    expect(b.native('status', ext, profile, host())['state'], 'unpaired');
    enable(b);
    for (final h in [
      <String, dynamic>{},
      {...host(), 'chromeParentVerified': false},
      {...host(), 'hostSha256': 'c' * 64},
      {...host(), 'nativeHostVersion': '0.0.0'},
      {...host(), 'extra': true},
    ]) {
      expect(b.native('status', ext, profile, h)['state'], 'unpaired');
    }
    expect(b.native('status', 'a' * 32, profile, host())['state'], 'unpaired');
    final result = b.native('status', ext, profile, host());
    expect(result['state'], 'connected');
    expect((result['scopes'] as List).toSet(), trustedBrowserWorkspaceScopes);
    expect(
      () => b.checkTrustedHost(ext, profile, {}),
      throwsA(isA<BusinessFailure>()),
    );
    b.checkTrustedHost(ext, profile, host());
  });
  test('OS vault state survives restart, isolates workspaces/profiles and never exports a secret', () {
    final vault = _Vault(), first = BrowserBridge('one-root', vault);
    enable(first);
    first.native('status', ext, profile, host());
    final next = BrowserBridge('one-root', vault);
    expect(next.native('status', ext, profile, host())['state'], 'connected');
    expect(
      BrowserBridge(
        'different-root',
        vault,
      ).native('status', ext, profile, host())['state'],
      'unpaired',
    );
    expect(next.hasScope(ext, '2' * 32, 'files.list'), false);
    final scopes =
        (next.native('status', ext, profile, host())['scopes'] as List)
            .cast<String>();
    for (final forbidden in [
      'desktop.sql',
      'desktop.token',
      'api.keys',
      'shell',
      'files.path',
      'finance.read',
      'ai.media.invoke',
      'files.screenshots.write',
    ]) {
      expect(scopes.contains(forbidden), false);
    }
  });
  test('frozen preset v1 is not expanded by v2 or unrelated saves; explicit migration upgrades it', () {
    final vault = _Vault(), bridge = BrowserBridge('preset-root', vault);
    enable(bridge);
    bridge.native('status', ext, profile, host());
    final key = '${browserVaultKey('preset-root')}.Grants';
    final grants = jsonDecode(vault.read(key)!) as Map<String, dynamic>;
    (grants['$ext:$profile'] as Map)['presetVersion'] = 1;
    vault.write(key, jsonEncode(grants));
    expect(bridge.hasScope(ext, profile, 'workspace.preferences.write'), false);
    bridge.native('status', ext, '2' * 32, host());
    expect(bridge.hasScope(ext, profile, 'workspace.preferences.write'), false);
    expect(bridge.hasScope(ext, '2' * 32, 'workspace.preferences.write'), true);
    expect(
      (jsonDecode(vault.read(key)!) as Map)['$ext:$profile']['presetVersion'],
      1,
    );
    enable(bridge, migrate: true);
    expect(bridge.hasScope(ext, profile, 'workspace.preferences.write'), true);
  });
  test('disable revokes auto grants and notifies every active principal; reenable is explicit', () {
    final b = BrowserBridge('disable-root', _Vault());
    enable(b);
    b.native('status', ext, profile, host());
    final changed = <String>[];
    b.onGrantChanged = changed.add;
    b.desktop('trust_disable', {'confirmed': true});
    expect(b.hasScope(ext, profile, 'files.list'), false);
    expect(changed, ['$ext:$profile']);
    expect(b.native('status', ext, profile, host())['state'], 'unpaired');
    enable(b);
    expect(b.native('status', ext, profile, host())['state'], 'connected');
  });
  test('individual revocation persists across restart and master switch until explicitly restored', () {
    final vault = _Vault(), b = BrowserBridge('revoked-root', vault);
    enable(b);
    b.native('status', ext, profile, host());
    b.desktop('revoke', {'id': '$ext:$profile'});
    final next = BrowserBridge('revoked-root', vault);
    enable(next);
    expect(
      next.native('status', ext, profile, host())['state'],
      'disabled_by_user',
    );
    expect(next.hasScope(ext, profile, 'files.list'), false);
    next.desktop('trust_restore', {'id': '$ext:$profile', 'confirmed': true});
    expect(next.native('status', ext, profile, host())['state'], 'connected');
  });
  test('existing manual grants are preserved unless Desktop explicitly confirms migration', () {
    final b = BrowserBridge('manual-root', _Vault())..enable();
    final code = b.native('pair', ext, profile)['code'];
    b.desktop('approve', {
      'code': code,
      'scopes': ['customers.read'],
    });
    enable(b);
    expect(b.native('status', ext, profile)['scopes'], ['customers.read']);
    enable(b, migrate: true);
    expect(
      b.native('status', ext, profile, host())['scopes'],
      contains('files.list'),
    );
    expect(
      () => b.native('status', ext, profile),
      throwsA(isA<BusinessFailure>()),
    );
    b.desktop('update', {
      'id': '$ext:$profile',
      'scopes': ['customers.read'],
    });
    expect(b.native('status', ext, profile)['scopes'], ['customers.read']);
    b.desktop('trust_disable', {'confirmed': true});
    expect(b.native('status', ext, profile)['state'], 'connected');
  });
  test('invalid confirmation or host pin cannot silently enable trust', () {
    final b = BrowserBridge('validation-root', _Vault());
    for (final body in [
      {'hostSha256': hash, 'migrateExisting': false, 'confirmed': false},
      {'hostSha256': 'bad', 'migrateExisting': false, 'confirmed': true},
    ]) {
      expect(
        () => b.desktop('trust_enable', body),
        throwsA(isA<BusinessFailure>()),
      );
    }
    expect(b.desktop('list', {})['trustedAutoEnabled'], false);
  });
  test('eight auto profiles fit a Windows generic credential and disabled policy fails closed', () {
    final vault = _Vault(), b = BrowserBridge('compact-root', vault);
    enable(b);
    for (var i = 0; i < 8; i++) {
      expect(
        b.native(
          'status',
          ext,
          i.toRadixString(16).padLeft(32, '0'),
          host(),
        )['state'],
        'connected',
      );
    }
    final stored = vault.read('${browserVaultKey('compact-root')}.Grants')!;
    expect(utf8.encode(stored).length, lessThanOrEqualTo(2560));
    expect(stored.contains('customers.read'), false);
    expect(b.hasScope(ext, profile, 'customers.read'), false);
    expect(b.hasScope(ext, '0' * 32, 'customers.read'), true);
    vault.write(
      '${browserVaultKey('compact-root')}.Trust',
      '{"enabled":false}',
    );
    expect(b.hasScope(ext, '0' * 32, 'customers.read'), false);
  });

  test('Windows OS vault actually roundtrips eight compact trusted grants', () {
    final root = 'isolated-chrome6e-vault-${browserRandom(16)}';
    final vault = CredentialVault.system(), b = BrowserBridge(root, vault);
    try {
      enable(b);
      for (var i = 0; i < 8; i++) {
        b.native('status', ext, i.toRadixString(16).padLeft(32, '0'), host());
      }
      expect(
        BrowserBridge(root, vault).hasScope(ext, '0' * 32, 'files.list'),
        true,
      );
      expect((b.desktop('list', {})['grants'] as List).length, 8);
    } finally {
      for (final suffix in ['', '.Grants', '.Trust']) {
        vault.delete('${browserVaultKey(root)}$suffix');
      }
    }
  }, skip: !Platform.isWindows);
  test('real loopback pins host metadata on every encrypted business request and rejects replay/origin', () async {
    final root = await Directory.systemTemp.createTemp('fly-trust-wire-');
    final vault = _Vault(),
        server = await LocalBusinessServer.start(root.path, vault: vault);
    final desktop = await ServiceClient.connect(
      root.path,
      vault: vault,
      launch: false,
    );
    final http = HttpClient();
    try {
      await desktop.request(
        'POST',
        '/internal/browser/trust_enable',
        body: {'confirmed': true, 'hostSha256': hash, 'migrateExisting': false},
      );
      await server.business.customers.createCustomer(
        name: 'Synthetic trusted customer',
      );
      final discovery = jsonDecode(
        await File('${desktop.root}/.fly-service.json').readAsString(),
      ) as Map;
      expect(discovery['browserTrustedClient'], 1);
      final secret = vault.read(browserVaultKey(desktop.root))!,
          instance = discovery['browserInstance'] as String;
      Future<(int, Map)> request(
        String op,
        Map<String, dynamic> data, {
        String? reusedNonce,
        bool origin = false,
      }) async {
        final nonce = reusedNonce ?? browserRandom(16),
            time = DateTime.now().millisecondsSinceEpoch;
        final body = {
          'extension': ext,
          'profile': profile,
          'nonce': nonce,
          'time': time,
          'data': data,
        };
        final req = await http.postUrl(
          server.endpoint.resolve('/v1/browser/$op'),
        );
        req.headers.contentType = ContentType.json;
        req.headers.set(
          'Authorization',
          'Bearer ${browserProof(secret, [instance, op, ext, profile, nonce, '$time', jsonEncode(data)])}',
        );
        if (origin) req.headers.set('Origin', 'https://example.invalid');
        final bytes = utf8.encode(jsonEncode(body));
        req.contentLength = bytes.length;
        req.add(bytes);
        final reply = await req.close();
        return (
          reply.statusCode,
          jsonDecode(await utf8.decodeStream(reply)) as Map,
        );
      }

      final status = await request('status', {'host': host()});
      expect(status.$1, 200);
      expect(
        (jsonDecode((status.$2['data'] as Map)['payload'] as String)
            as Map)['state'],
        'connected',
      );
      final query = {
        'sealed': await encryptBrowserWorkspace(secret, {
          'view': 'customers',
          'query': '',
          'offset': 0,
          'limit': 20,
        }),
        'host': host(),
      };
      final nonce = browserRandom(16),
          ok = await request('workspace', query, reusedNonce: nonce);
      expect(ok.$1, 200);
      final payload =
          jsonDecode((ok.$2['data'] as Map)['payload'] as String) as Map;
      final result = await decryptBrowserWorkspace(
        secret,
        payload['sealed'] as String,
      );
      expect(
        (result['items'] as List).single['name'],
        'Synthetic trusted customer',
      );
      expect((await request('workspace', query, reusedNonce: nonce)).$1, 409);
      expect((await request('workspace', {'sealed': query['sealed']})).$1, 403);
      expect(
        (await request('workspace', {
          ...query,
          'host': {...host(), 'hostSha256': 'f' * 64},
        })).$1,
        403,
      );
      expect((await request('workspace', query, origin: true)).$1, 403);
      await desktop.request(
        'POST',
        '/internal/browser/trust_disable',
        body: {'confirmed': true},
      );
      final denied = await request('workspace', query);
      expect(denied.$1, 200);
      expect(
        (jsonDecode((denied.$2['data'] as Map)['payload'] as String)
            as Map)['state'],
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
