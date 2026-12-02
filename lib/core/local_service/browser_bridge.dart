import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart'
    show AesGcm, SecretBox, SecretKey;
import 'package:path/path.dart' as p;

import 'business_service.dart';
import 'credential_vault.dart';
import 'service_identity.dart';

const browserBridgeVersion = 1;
const browserScopes = {
  'orders.create',
  'orders.update',
  'orders.financial.read',
  'files.screenshots.write',
  'ai.media.read',
  'ai.media.invoke',
  'ai.media.attachments',
  'customers.create',
  'customers.notes.write',
  'customers.followup.write',
  'tasks.create',
  'chat.bindings.read',
  'chat.bindings.write',
  'customers.read',
  'tasks.read',
  'orders.read',
  'files.list',
  'chat.messages.read',
  'chat.messages.write',
  'chat.capture',
  'chat.analysis.read',
  'chat.analysis.invoke',
  'memory.read',
  'memory.confirm',
  'customers.followups.read',
  'files.metadata.read',
  'files.customer.read',
  'files.preview',
  'files.transfer',
  'files.recent.read',
  'files.favorites.write',
  'ai.quick.read',
  'ai.quick.invoke',
  'ai.terms.read',
  'phrases.read',
  'phrases.write',
  'workspace.preferences.read',
  'workspace.preferences.write',
  'workspace.business.read',
  'customers.update',
  'tasks.update',
};
// Versioned allowlist, deliberately not an alias of browserScopes: new risky
// capabilities are never inherited merely by adding a new scope elsewhere.
const trustedBrowserExtension = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
const trustedBrowserWorkspaceScopesV1 = {
  'customers.read',
  'customers.create',
  'customers.notes.write',
  'customers.followup.write',
  'customers.followups.read',
  'tasks.read',
  'tasks.create',
  'orders.read',
  'files.list',
  'files.metadata.read',
  'files.customer.read',
  'files.preview',
  'files.transfer',
  'files.recent.read',
  'files.favorites.write',
  'chat.bindings.read',
  'chat.bindings.write',
  'chat.messages.read',
  'chat.messages.write',
  'chat.capture',
  'chat.analysis.read',
  'chat.analysis.invoke',
  'memory.read',
  'memory.confirm',
  'ai.quick.read',
  'ai.quick.invoke',
  'ai.terms.read',
  'phrases.read',
  'phrases.write',
};
const trustedBrowserWorkspaceScopesV2 = {
  ...trustedBrowserWorkspaceScopesV1,
  'workspace.preferences.read',
  'workspace.preferences.write',
  'workspace.business.read',
  'customers.update',
  'tasks.update',
};
const trustedBrowserWorkspaceScopes = {
  ...trustedBrowserWorkspaceScopesV2,
  'orders.create',
  'orders.update',
  'orders.financial.read',
};
final browserProfilePattern = RegExp(r'^[0-9a-f]{32}$');
final browserExtensionPattern = RegExp(r'^[a-p]{32}$');

String browserRandom(int size) {
  final random = Random.secure();
  return List.generate(
    size,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

String browserProof(String secret, List<String> fields) => Hmac(
  sha256,
  utf8.encode(secret),
).convert(utf8.encode(jsonEncode(fields))).toString();

String browserVaultKey(String root) =>
    '${ServiceIdentity.key(root)}.Browser.v1';

final _workspaceCipher = AesGcm.with256bits();
SecretKey _workspaceKey(String secret) => SecretKey(
  Hmac(
    sha256,
    utf8.encode(secret),
  ).convert(utf8.encode('Fly Browser workspace encryption v1')).bytes,
);

Future<String> encryptBrowserWorkspace(String secret, Object data) async {
  final box = await _workspaceCipher.encrypt(
    utf8.encode(jsonEncode(data)),
    secretKey: _workspaceKey(secret),
  );
  return base64Encode(box.concatenation());
}

Future<Map<String, dynamic>> decryptBrowserWorkspace(
  String secret,
  String data,
) async {
  final box = SecretBox.fromConcatenation(
    base64Decode(data),
    nonceLength: 12,
    macLength: 16,
  );
  final bytes = await _workspaceCipher.decrypt(
    box,
    secretKey: _workspaceKey(secret),
  );
  return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
}

File browserLocator(String windowsRoamingPath) =>
    File(p.join(windowsRoamingPath, 'FlyBrowserBridge', 'workspace-v1.txt'));

final class BrowserBridge {
  BrowserBridge(this._root, this._vault, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final String _root;
  final CredentialVault _vault;
  final DateTime Function() _clock;
  void Function(String principal)? onGrantChanged;
  final _nonces = <String, DateTime>{};
  final _lastSeen = <String, DateTime>{};
  final _pending =
      <String, ({String extension, String profile, DateTime time})>{};
  Map<String, dynamic> _grants() {
    final record = _vault.read('${browserVaultKey(_root)}.Grants');
    final grants = record == null
        ? <String, dynamic>{}
        : (jsonDecode(record) as Map<String, dynamic>);
    // Store a frozen preset identifier rather than 29 duplicated scope strings
    // per profile, keeping the existing Windows generic credential bounded.
    for (final grant in grants.values.cast<Map<String, dynamic>>()) {
      if (grant['mode'] == 'trusted_browser_workspace') {
        grant['scopes'] = _trust()['enabled'] != true
            ? <String>[]
            : switch (grant['presetVersion']) {
                1 => trustedBrowserWorkspaceScopesV1.toList(),
                2 => trustedBrowserWorkspaceScopesV2.toList(),
                3 => trustedBrowserWorkspaceScopes.toList(),
                _ => <String>[],
              };
      }
    }
    return grants;
  }

  void _save(Map<String, dynamic> grants) {
    final stored = <String, dynamic>{};
    for (final entry in grants.entries) {
      final value = Map<String, dynamic>.from(entry.value as Map);
      if (value['mode'] == 'trusted_browser_workspace') {
        value['scopes'] = <String>[];
        value['presetVersion'] ??= 2;
      }
      stored[entry.key] = value;
    }
    _vault.write('${browserVaultKey(_root)}.Grants', jsonEncode(stored));
  }

  Map<String, dynamic> _trust() {
    final value = _vault.read('${browserVaultKey(_root)}.Trust');
    return value == null ? {} : jsonDecode(value) as Map<String, dynamic>;
  }

  void _saveTrust(Map<String, dynamic> value) =>
      _vault.write('${browserVaultKey(_root)}.Trust', jsonEncode(value));

  bool _trustedHost(Map<String, dynamic> host) {
    final policy = _trust();
    return policy['enabled'] == true &&
        host.length == 4 &&
        host['trustedClient'] == 1 &&
        host['chromeParentVerified'] == true &&
        host['hostSha256'] == policy['hostSha256'] &&
        host['nativeHostVersion'] == '1.1.0';
  }

  void checkTrustedHost(String extension, String profile, Object? host) {
    final grant = _grants()['$extension:$profile'] as Map?;
    if (grant?['mode'] == 'trusted_browser_workspace' &&
        (extension != trustedBrowserExtension ||
            host is! Map<String, dynamic> ||
            !_trustedHost(host))) {
      throw const BusinessFailure('authentication_failed', status: 403);
    }
  }

  bool _autoConnect(
    String extension,
    String profile,
    Map<String, dynamic> host,
  ) {
    final policy = _trust();
    final principal = '$extension:$profile';
    if (policy['enabled'] != true ||
        extension != trustedBrowserExtension ||
        (policy['revoked'] as List? ?? []).contains(principal) ||
        !_trustedHost(host)) {
      return false;
    }
    final grants = _grants();
    if (grants.containsKey(principal)) return false;
    if (grants.length >= 8) {
      throw const BusinessFailure('browser_grant_limit', status: 409);
    }
    grants[principal] = {
      'name': 'Fly Chrome · ${profile.substring(0, 8)}',
      'scopes': trustedBrowserWorkspaceScopes.toList(),
      'createdAt': _clock().toUtc().toIso8601String(),
      'revision': browserRandom(16),
      'mode': 'trusted_browser_workspace',
      'presetVersion': policy['presetVersion'] ?? 2,
    };
    _save(grants);
    _pending.removeWhere(
      (_, value) => value.extension == extension && value.profile == profile,
    );
    onGrantChanged?.call(principal);
    return true;
  }

  void enable() {
    final key = browserVaultKey(_root);
    if (_vault.read(key) == null) _vault.write(key, browserRandom(32));
  }

  String grantRevision(String extension, String profile) =>
      jsonEncode(_grants()['$extension:$profile']);
  bool hasScope(String extension, String profile, String scope) =>
      ((_grants()['$extension:$profile'] as Map?)?['scopes'] as List? ??
              const [])
          .contains(scope);

  void requireScope(String extension, String profile, String scope) {
    final grant = _grants()['$extension:$profile'] as Map?;
    if (grant == null) {
      throw const BusinessFailure('browser_unpaired', status: 403);
    }
    if (!(grant['scopes'] as List).contains(scope)) {
      throw const BusinessFailure('scope_required', status: 403);
    }
  }

  Map<String, dynamic> desktop(String operation, Map<String, dynamic> body) {
    final now = _clock().toUtc();
    _pending.removeWhere(
      (_, request) =>
          now.difference(request.time) >= const Duration(minutes: 5),
    );
    final grants = _grants();
    switch (operation) {
      case 'trust_enable':
        final hash = body['hostSha256'];
        if (body.length != 3 ||
            body['confirmed'] != true ||
            body['migrateExisting'] is! bool ||
            hash is! String ||
            !RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
          throw const BusinessFailure('invalid_request');
        }
        enable();
        final policy = _trust();
        policy.addAll({
          'enabled': true,
          'hostSha256': hash,
          'presetVersion': 3,
        });
        _saveTrust(policy);
        if (body['migrateExisting'] == true) {
          final changed = <String>[];
          for (final entry in grants.entries) {
            if (entry.key.startsWith('$trustedBrowserExtension:') &&
                !(policy['revoked'] as List? ?? []).contains(entry.key)) {
              (entry.value as Map<String, dynamic>).addAll({
                'scopes': trustedBrowserWorkspaceScopes.toList(),
                'mode': 'trusted_browser_workspace',
                'presetVersion': 3,
                'revision': browserRandom(16),
              });
              changed.add(entry.key);
            }
          }
          _save(grants);
          for (final id in changed) {
            onGrantChanged?.call(id);
          }
        }
      case 'trust_disable':
        if (body.length != 1 || body['confirmed'] != true) {
          throw const BusinessFailure('invalid_request');
        }
        _saveTrust({..._trust(), 'enabled': false});
        final removed = grants.entries
            .where(
              (e) => (e.value as Map)['mode'] == 'trusted_browser_workspace',
            )
            .map((e) => e.key)
            .toList();
        for (final id in removed) {
          grants.remove(id);
        }
        _save(grants);
        for (final id in removed) {
          onGrantChanged?.call(id);
        }
      case 'trust_restore':
        final id = body['id'];
        if (body.length != 2 ||
            body['confirmed'] != true ||
            id is! String ||
            !RegExp(r'^[a-p]{32}:[0-9a-f]{32}$').hasMatch(id)) {
          throw const BusinessFailure('invalid_request');
        }
        final policy = _trust();
        final revoked = [...(policy['revoked'] as List? ?? [])]..remove(id);
        _saveTrust({...policy, 'revoked': revoked});
      case 'enable':
        if (body.isNotEmpty) throw const BusinessFailure('invalid_request');
        enable();
      case 'list':
        if (body.isNotEmpty) throw const BusinessFailure('invalid_request');
      case 'reject':
        if (body.length != 1 || body['code'] is! String) {
          throw const BusinessFailure('invalid_request');
        }
        _pending.remove(body['code']);
      case 'approve':
        final code = body['code'];
        final scopes = _scopes(body['scopes']);
        if (body.length != 2 || code is! String) {
          throw const BusinessFailure('invalid_request');
        }
        final request = _pending[code];
        if (request == null) {
          throw const BusinessFailure('pairing_expired', status: 409);
        }
        final key = '${request.extension}:${request.profile}';
        if (grants.length >= 8 && !grants.containsKey(key)) {
          throw const BusinessFailure('browser_grant_limit', status: 409);
        }
        grants[key] = {
          'name': 'Chrome · ${request.profile.substring(0, 8)}',
          'scopes': scopes,
          'createdAt': now.toIso8601String(),
          'revision': browserRandom(16),
        };
        _save(grants);
        onGrantChanged?.call(key);
        _pending.remove(code);
      case 'update':
      case 'revoke':
        final key = body['id'];
        if (key is! String || !grants.containsKey(key)) {
          throw const BusinessFailure('not_found', status: 404);
        }
        if (operation == 'revoke') {
          if (body.length != 1) throw const BusinessFailure('invalid_request');
          if (key.startsWith('$trustedBrowserExtension:') &&
              _trust()['enabled'] == true) {
            final policy = _trust();
            final revoked = {...(policy['revoked'] as List? ?? []), key};
            if (revoked.length > 32) {
              throw const BusinessFailure('browser_revoke_limit', status: 409);
            }
            _saveTrust({...policy, 'revoked': revoked.toList()});
          }
          grants.remove(key);
          _pending.removeWhere(
            (_, request) => '${request.extension}:${request.profile}' == key,
          );
        } else {
          if (body.length != 2) throw const BusinessFailure('invalid_request');
          (grants[key] as Map)['mode'] = 'manual';
          (grants[key] as Map)['scopes'] = _scopes(body['scopes']);
          (grants[key] as Map)['revision'] = browserRandom(16);
        }
        _save(grants);
        onGrantChanged?.call(key);
      default:
        throw const BusinessFailure('not_found', status: 404);
    }
    return {
      'trustedAutoEnabled': _trust()['enabled'] == true,
      'trustedPresetVersion': 1,
      'revokedTrustedClients': _trust()['revoked'] ?? [],
      'discoveryEnabled': _vault.read(browserVaultKey(_root)) != null,
      'pending': [
        for (final entry in _pending.entries)
          {
            'code': entry.key,
            'extension': entry.value.extension,
            'profile': entry.value.profile,
            'createdAt': entry.value.time.toIso8601String(),
          },
      ],
      'grants': [
        for (final entry in grants.entries)
          {
            'id': entry.key,
            ...(entry.value as Map<String, dynamic>),
            'recentlyConnected':
                _lastSeen[entry.key] != null &&
                now.difference(_lastSeen[entry.key]!) <
                    const Duration(seconds: 90),
          },
      ],
    };
  }

  List<String> _scopes(Object? value) {
    if (value is! List ||
        value.length > browserScopes.length ||
        value.any((scope) => !browserScopes.contains(scope)) ||
        value.toSet().length != value.length) {
      throw const BusinessFailure('invalid_scopes');
    }
    return value.cast<String>();
  }

  /// Signs both directions without putting credentials in the loopback request.
  /// The service instance, nonce, operation and parsed payload are all bound.
  ({String secret, String nonce, String extension, String profile})
  authenticate(
    String? proof,
    Map<String, dynamic> body,
    String instance,
    String operation,
  ) {
    final secret = _vault.read(browserVaultKey(_root));
    final extension = body['extension'];
    final profile = body['profile'];
    final nonce = body['nonce'];
    final data = body['data'];
    final now = _clock().toUtc();
    final timestamp = body['time'];
    if (secret == null ||
        body.length != 5 ||
        extension is! String ||
        !browserExtensionPattern.hasMatch(extension) ||
        profile is! String ||
        !browserProfilePattern.hasMatch(profile) ||
        nonce is! String ||
        !browserProfilePattern.hasMatch(nonce) ||
        timestamp is! int ||
        (now.millisecondsSinceEpoch - timestamp).abs() > 30000 ||
        data is! Map<String, dynamic>) {
      throw const BusinessFailure('unauthorized', status: 401);
    }
    final expected = browserProof(secret, [
      instance,
      operation,
      extension,
      profile,
      nonce,
      '$timestamp',
      jsonEncode(data),
    ]);
    if (!ServiceIdentity.matches(proof, expected)) {
      throw const BusinessFailure('unauthorized', status: 401);
    }
    _nonces.removeWhere((_, expires) => expires.isBefore(now));
    if (_nonces.containsKey(nonce)) {
      throw const BusinessFailure('bridge_replay_or_busy', status: 409);
    }
    // Metadata-only traffic used a 512-entry ceiling. Native file chunks can
    // legitimately consume that in seconds. Keep the entire timestamp window
    // (no early eviction/replay hole), bounded to roughly 2 MiB of metadata.
    if (_nonces.length >= 8192) {
      throw const BusinessFailure('bridge_busy', status: 429);
    }
    _nonces[nonce] = DateTime.fromMillisecondsSinceEpoch(
      timestamp + 30001,
      isUtc: true,
    );
    return (
      secret: secret,
      nonce: nonce,
      extension: extension,
      profile: profile,
    );
  }

  Map<String, dynamic> native(
    String operation,
    String extension,
    String profile, [
    Map<String, dynamic> host = const {},
  ]) {
    if (operation == 'status' && host.isNotEmpty) {
      _autoConnect(extension, profile, host);
    }
    checkTrustedHost(extension, profile, host);
    final grant = _grants()['$extension:$profile'] as Map<String, dynamic>?;
    final now = _clock().toUtc();
    _pending.removeWhere(
      (_, request) =>
          now.difference(request.time) >= const Duration(minutes: 5),
    );
    if (grant == null &&
        operation == 'status' &&
        (_trust()['revoked'] as List? ?? []).contains('$extension:$profile')) {
      return {'state': 'disabled_by_user'};
    }
    if (grant == null) {
      for (final entry in _pending.entries) {
        if (entry.value.extension == extension &&
            entry.value.profile == profile) {
          return {'state': 'pending', 'code': entry.key};
        }
      }
    }
    if (operation == 'pair' && grant == null) {
      if (_pending.length >= 8) {
        throw const BusinessFailure('pairing_busy', status: 409);
      }
      String code;
      do {
        code = browserRandom(4).toUpperCase();
      } while (_pending.containsKey(code));
      _pending[code] = (extension: extension, profile: profile, time: now);
      return {'state': 'pending', 'code': code};
    }
    if (grant != null) _lastSeen['$extension:$profile'] = now;
    return {
      'state': grant == null ? 'unpaired' : 'connected',
      'scopes': grant?['scopes'] ?? <String>[],
    };
  }
}
