import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/native_host_identity.dart';
import 'package:fly/core/local_service/native_host_limits.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/service_identity.dart';
import 'package:fly/core/storage/data_paths.dart';

// Each build accepts one stable extension ID. Production builds use their
// own public ID and a separate registration from the unpacked development build.
const extensionId = String.fromEnvironment(
  'FLY_CHROME_EXTENSION_ID',
  defaultValue: 'aedkbfkpaakddjnknbdaehlnlcbfkeia',
);
const _maximumFrame = 64 * 1024;
Future<Map<String, Object>>? _hostIdentity;
Stopwatch? _hostIdentityAge;
Future<Map<String, Object>> _identityFor(String operation) {
  if (_hostIdentity == null ||
      (operation == 'status' &&
          nativeHostParentDiagnostic != 'verified' &&
          (_hostIdentityAge?.elapsed ?? Duration.zero) >=
              const Duration(seconds: 10))) {
    _hostIdentityAge = Stopwatch()..start();
    _hostIdentity = nativeHostIdentity();
  }
  return _hostIdentity!;
}

HttpClient? _serviceHttp;
String? _serviceHttpTarget;

void _closeServiceHttp() {
  _serviceHttp?.close(force: true);
  _serviceHttp = null;
  _serviceHttpTarget = null;
}

HttpClient _serviceTransport(String target) {
  if (_serviceHttpTarget != target) _closeServiceHttp();
  _serviceHttpTarget = target;
  return _serviceHttp ??= (HttpClient()
    ..findProxy = ((_) => 'DIRECT')
    ..connectionTimeout = const Duration(seconds: 2)
    ..idleTimeout = const Duration(seconds: 15)
    ..maxConnectionsPerHost = 1);
}

Future<void> main(List<String> args) async {
  if (!Platform.isWindows ||
      !browserExtensionPattern.hasMatch(extensionId) ||
      args.isEmpty ||
      args.first != 'chrome-extension://$extensionId/') {
    exitCode = 64;
    return;
  }
  try {
    await for (final request in _frames(stdin)) {
      final id = request['id'];
      final op = request['op'];
      final profile = request['profile'];
      final data = request['data'];
      if (id is! String ||
          !browserProfilePattern.hasMatch(id) ||
          request.length !=
              ({'workspace', 'chat', 'files', 'tools'}.contains(op) ? 5 : 4) ||
          request['protocol'] != browserBridgeVersion ||
          profile is! String ||
          !browserProfilePattern.hasMatch(profile) ||
          !{
            'ping',
            'status',
            'pair',
            'workspace',
            'chat',
            'files',
            'tools',
          }.contains(op) ||
          ({'workspace', 'chat', 'files', 'tools'}.contains(op) &&
              (data is! Map<String, dynamic> ||
                  utf8.encode(jsonEncode(data)).length >
                      nativeHostRequestLimit(op, data)))) {
        throw const FormatException('invalid_native_request');
      }
      Map<String, dynamic> result;
      try {
        result = op == 'ping'
            ? {
                'state': 'host_ready',
                'nativeHostVersion': '1.1.0',
                'protocol': browserBridgeVersion,
                'chatHistory': true,
                'fileBridge': 1,
                'quickTools': 1,
                'workspaceBridge': 1,
                if (_hostIdentity != null)
                  'parentProof': nativeHostParentDiagnostic,
                if (_hostIdentity != null)
                  'hostDigest': (await _hostIdentity!)['hostSha256'],
              }
            : await _callService(op as String, profile, data);
      } on Object {
        result = {'state': 'service_unavailable'};
      }
      final bytes = utf8.encode(
        jsonEncode({'id': id, 'protocol': browserBridgeVersion, ...result}),
      );
      if (bytes.length > nativeHostResponseLimit(op, data)) {
        throw const FormatException('long_response');
      }
      final header = ByteData(4)..setUint32(0, bytes.length, Endian.host);
      stdout.add(header.buffer.asUint8List());
      stdout.add(bytes);
      await stdout.flush().timeout(const Duration(seconds: 5));
    }
  } on Object {
    exitCode = 65;
  } finally {
    _closeServiceHttp();
  }
}

Stream<Map<String, dynamic>> _frames(Stream<List<int>> input) async* {
  final buffer = Uint8List(_maximumFrame);
  final header = ByteData(4);
  var headerBytes = 0;
  var length = 0;
  var written = 0;
  await for (final chunk in input) {
    var offset = 0;
    while (offset < chunk.length) {
      if (length == 0) {
        header.setUint8(headerBytes++, chunk[offset++]);
        if (headerBytes < 4) continue;
        length = header.getUint32(0, Endian.host);
        if (length < 2 || length > _maximumFrame) {
          throw const FormatException('invalid_frame_length');
        }
      }
      final remaining = chunk.length - offset;
      final need = length - written;
      final count = remaining < need ? remaining : need;
      buffer.setRange(written, written + count, chunk, offset);
      written += count;
      offset += count;
      if (written == length) {
        yield jsonDecode(utf8.decode(Uint8List.sublistView(buffer, 0, length)))
            as Map<String, dynamic>;
        length = headerBytes = written = 0;
      }
    }
  }
  if (headerBytes != 0) throw const FormatException('truncated_frame');
}

Future<Map<String, dynamic>> _callService(
  String op,
  String profile,
  Object? data,
) async {
  final appData = Platform.environment['APPDATA'];
  if (appData == null) return {'state': 'service_unavailable'};
  final locator = browserLocator(appData);
  if (!await locator.exists()) return {'state': 'desktop_setup_required'};
  if (await locator.length() > 4096) return {'state': 'service_unavailable'};
  final configured = await locator.readAsString();
  final root = await Directory(configured).resolveSymbolicLinks();
  final discovery = File(DataPaths(root).discovery);
  if (!await discovery.exists()) return {'state': 'service_stopped'};
  if (await discovery.length() > 4096) return {'state': 'service_unavailable'};
  final info =
      jsonDecode(await discovery.readAsString()) as Map<String, dynamic>;
  final instance = info['browserInstance'];
  if (info['protocol'] != 1 ||
      instance is! String ||
      !browserProfilePattern.hasMatch(instance)) {
    return {'state': 'version_mismatch'};
  }
  if (op == 'files' && info['browserFiles'] != 1) {
    return {'state': 'service_update_required'};
  }
  if (op == 'tools' && info['browserTools'] != 1) {
    return {'state': 'service_update_required'};
  }
  if (op == 'chat' && !{26, 27, 28}.contains(info['schema'])) {
    return {'state': 'version_mismatch'};
  }
  final endpoint = Uri.parse(info['endpoint'] as String);
  if (endpoint.scheme != 'http' ||
      endpoint.host != '127.0.0.1' ||
      !endpoint.hasPort ||
      endpoint.userInfo.isNotEmpty ||
      endpoint.path.isNotEmpty ||
      endpoint.hasQuery ||
      endpoint.hasFragment) {
    return {'state': 'service_unavailable'};
  }
  final secret = CredentialVault.system().read(browserVaultKey(root));
  if (secret == null) return {'state': 'discovery_credential_missing'};
  final time = DateTime.now().millisecondsSinceEpoch;
  final nonce = browserRandom(16);
  final wireData = {'workspace', 'chat', 'files', 'tools'}.contains(op)
      ? {
          'sealed': await encryptBrowserWorkspace(secret, data!),
          if (info['browserTrustedClient'] == 1) 'host': await _identityFor(op),
        }
      : {if (info['browserTrustedClient'] == 1) 'host': await _identityFor(op)};
  final body = utf8.encode(
    jsonEncode({
      'extension': extensionId,
      'profile': profile,
      'nonce': nonce,
      'time': time,
      'data': wireData,
    }),
  );
  // Reuse only the connection. Discovery, Vault secret, instance, signature,
  // nonce and authorization are still evaluated afresh for every request.
  final client = _serviceTransport('$root|$endpoint|$instance');
  try {
    return await (() async {
      final request = await client.postUrl(
        endpoint.replace(path: '/v1/browser/$op'),
      );
      request
        ..followRedirects = false
        ..persistentConnection = true
        ..contentLength = body.length;
      request.headers
        ..contentType = ContentType.json
        ..set(
          HttpHeaders.authorizationHeader,
          'Bearer ${browserProof(secret, [instance, op, extensionId, profile, nonce, '$time', jsonEncode(wireData)])}',
        );
      request.add(body);
      final response = await request.close();
      if (response.statusCode == 403) {
        _closeServiceHttp();
        return <String, dynamic>{'state': 'authentication_failed'};
      }
      if (response.statusCode == 429) {
        _closeServiceHttp();
        return <String, dynamic>{'state': 'busy'};
      }
      if (response.statusCode != 200) {
        _closeServiceHttp();
        return <String, dynamic>{'state': 'service_unavailable'};
      }
      final bytes = <int>[];
      await for (final chunk in response) {
        if (bytes.length + chunk.length >
            nativeHostResponseLimit(op, data, serviceWire: true)) {
          throw const FormatException('long_service_response');
        }
        bytes.addAll(chunk);
      }
      final envelope = (jsonDecode(utf8.decode(bytes)) as Map)['data'] as Map;
      final payload = envelope['payload'] as String;
      if (!ServiceIdentity.matches(
        'Bearer ${envelope['proof']}',
        browserProof(secret, [instance, nonce, payload]),
      )) {
        return <String, dynamic>{'state': 'service_unavailable'};
      }
      final result = jsonDecode(payload) as Map<String, dynamic>;
      if (result['state'] == 'ready') {
        if (op != 'workspace' &&
            op != 'chat' &&
            op != 'files' &&
            op != 'tools') {
          throw const FormatException('unexpected_workspace_result');
        }
        result['data'] = await decryptBrowserWorkspace(
          secret,
          result.remove('sealed') as String,
        );
      }
      return result;
    })().timeout(const Duration(seconds: 4));
  } on Object {
    if (identical(_serviceHttp, client)) _closeServiceHttp();
    rethrow;
  }
}
