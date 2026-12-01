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
  final _pending =
      <String, ({String extension, String profile, DateTime time})>{};
  Map<String, dynamic> _grants() {
    final record = _vault.read('${browserVaultKey(_root)}.Grants');
    return record == null ? {} : (jsonDecode(record) as Map<String, dynamic>);
  }

  void _save(Map<String, dynamic> grants) =>
      _vault.write('${browserVaultKey(_root)}.Grants', jsonEncode(grants));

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
          grants.remove(key);
          _pending.removeWhere(
            (_, request) => '${request.extension}:${request.profile}' == key,
          );
        } else {
          if (body.length != 2) throw const BusinessFailure('invalid_request');
          (grants[key] as Map)['scopes'] = _scopes(body['scopes']);
          (grants[key] as Map)['revision'] = browserRandom(16);
        }
        _save(grants);
        onGrantChanged?.call(key);
      default:
        throw const BusinessFailure('not_found', status: 404);
    }
    return {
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
          {'id': entry.key, ...(entry.value as Map<String, dynamic>)},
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
    String profile,
  ) {
    final grant = _grants()['$extension:$profile'] as Map<String, dynamic>?;
    final now = _clock().toUtc();
    _pending.removeWhere(
      (_, request) =>
          now.difference(request.time) >= const Duration(minutes: 5),
    );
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
    return {
      'state': grant == null ? 'unpaired' : 'connected',
      'scopes': grant?['scopes'] ?? <String>[],
    };
  }
}
