import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';
import 'package:crypto/crypto.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/local_business_server.dart';

class _ScopedVault implements CredentialVault {
  final vault = CredentialVault.system();
  final keys = <String>{};
  @override
  String? read(String key) => vault.read(key);
  @override
  void write(String key, String value) {
    keys.add(key);
    vault.write(key, value);
  }

  @override
  void delete(String key) => vault.delete(key);
  void clear() {
    for (final key in keys) {
      vault.delete(key);
    }
  }
}

/// Native Host -> authenticated/encrypted Service -> real SQLite. Deliberately
/// does not register a Host, use Chrome, access a real account, or call a model.
Future<void> main(List<String> args) async {
  if (args.length != 2) throw ArgumentError('host-executable evidence-json');
  final root = await Directory.systemTemp.createTemp('fly-chat-native-');
  final appData = await Directory.systemTemp.createTemp(
    'fly-chat-native-appdata-',
  );
  final vault = _ScopedVault();
  LocalBusinessServer? server;
  Process? host;
  const extension = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
  final profile = '1' * 32;
  final pending = <String, Completer<Json>>{};
  final evidence = <String, dynamic>{
    'date': DateTime.now().toUtc().toIso8601String(),
    'realHost': true,
    'hostSha256': sha256.convert(await File(args[0]).readAsBytes()).toString(),
    'realLoopbackService': true,
    'realSQLite': true,
    'chromeRegistered': false,
    'realPlatformAccount': false,
    'paidCalls': 0,
  };
  try {
    server = await LocalBusinessServer.start(root.path, vault: vault);
    server.browser.enable();
    final locator = browserLocator(appData.path);
    await locator.parent.create(recursive: true);
    await locator.writeAsString(await root.resolveSymbolicLinks());
    host = await Process.start(
      File(args[0]).absolute.path,
      ['chrome-extension://$extension/'],
      environment: {'APPDATA': appData.path},
      includeParentEnvironment: true,
    );
    final bytes = <int>[];
    host.stdout.listen((chunk) {
      bytes.addAll(chunk);
      while (bytes.length >= 4) {
        final length = ByteData.sublistView(
          Uint8List.fromList(bytes.take(4).toList()),
        ).getUint32(0, Endian.host);
        if (bytes.length < length + 4) break;
        final result =
            jsonDecode(utf8.decode(bytes.sublist(4, length + 4))) as Json;
        bytes.removeRange(0, length + 4);
        pending.remove(result['id'])?.complete(result);
      }
    });
    final stderr = StringBuffer();
    host.stderr.transform(utf8.decoder).listen(stderr.write);
    Future<Json> send(String op, [Json? data]) async {
      final id = const Uuid().v4().replaceAll('-', ''),
          result = Completer<Json>();
      pending[id] = result;
      final encoded = utf8.encode(
        jsonEncode({
          'id': id,
          'protocol': 1,
          'profile': profile,
          'op': op,
          'data': ?data,
        }),
      );
      final header = ByteData(4)..setUint32(0, encoded.length, Endian.host);
      host!.stdin.add(header.buffer.asUint8List());
      host.stdin.add(encoded);
      await host.stdin.flush();
      return result.future.timeout(const Duration(seconds: 10));
    }

    evidence['featureNegotiation'] =
        (await send('ping'))['chatHistory'] == true;
    final pair = await send('pair');
    server.browser.desktop('approve', {
      'code': pair['code'],
      'scopes': browserScopes.toList(),
    });
    evidence['paired'] = (await send('status'))['state'] == 'connected';
    final customer = await server.business.customers.createCustomer(
      name: 'Synthetic native smoke',
    );
    final identity = {'account': '2' * 32, 'conversation': '3' * 32};
    final bound = await send('workspace', {
      'view': 'chat_bind',
      ...identity,
      'version': 0,
      'customerId': customer.id,
      'command': '4' * 32,
      'confirmed': true,
    });
    if (bound['state'] != 'ready') throw StateError('binding_failed');
    Future<Json> chat(String view, Json payload) => send('chat', {
      'view': view,
      ...identity,
      'bindingVersion': 1,
      'payload': payload,
    });
    final command = const Uuid().v4();
    final body = {
      'commandId': command,
      'confirmed': true,
      'sourceType': 'import',
      'adapterVersion': 'native-test-v1',
      'range': '100 synthetic messages',
      'messages': [
        for (var i = 0; i < 100; i++)
          {
            'platformMessageId': 'm$i',
            'rawText': 'Synthetic $i',
            'observedOrder': i,
          },
      ],
    };
    final saved = await chat('history_save', body);
    if (saved['state'] != 'ready') throw StateError('chat_save_failed');
    evidence['saved'] = saved['data']['saved'];
    evidence['receiptReplay'] =
        (await chat('history_save', body))['data']['sessionId'] == command;
    final status = await chat('history_status', {});
    evidence['pending'] = status['data']['pending'];
    server.browser.desktop('update', {
      'id': '$extension:$profile',
      'scopes': ['customers.read', 'chat.bindings.read'],
    });
    evidence['revocationDenied'] =
        (await chat('history_status', {}))['state'] == 'scope_required';
    await host.stdin.close();
    if (await host.exitCode.timeout(const Duration(seconds: 5)) != 0) {
      throw StateError('host_exit_failed');
    }
    host = null;
    evidence['cleanProtocolStdout'] = stderr.isEmpty;
    await File(args[1])
        .writeAsString(const JsonEncoder.withIndent('  ').convert(evidence));
    stdout.writeln(jsonEncode(evidence));
  } finally {
    host?.kill();
    await server?.close();
    vault.clear();
    await root.delete(recursive: true);
    await appData.delete(recursive: true);
  }
}
