import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/provider_adapter.dart';
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/browser_chat_bindings.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/local_business_server.dart';

class _ProbeVault implements CredentialVault {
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

class _CountingProvider implements AiProvider {
  final delegate = OfficialAiProvider();
  int calls = 0;
  @override
  Future<List<String>> models(
    AiProviderConfig c,
    String key,
    AiCancellation cancel,
  ) => delegate.models(c, key, cancel);
  @override
  Stream<AiEvent> generate(
    AiProviderConfig c,
    AiRequest request,
    String key,
    AiCancellation cancel,
  ) async* {
    if (calls >= 3) throw const AiFailure('PROBE_LIMIT');
    calls++;
    yield* delegate.generate(c, request, key, cancel);
  }
}

/// Explicit opt-in live probe, never part of the automated test suite. Key is
/// received on stdin (not command arguments/files), held only in a scoped OS
/// vault and removed in finally. Three short synthetic jobs maximum, no retry.
Future<void> main(List<String> args) async {
  if (args.length != 1) throw ArgumentError('evidence-json');
  if (stdin.hasTerminal) stdin.echoMode = false;
  stdout.writeln(
    'Ready for test credential on stdin; maximum 3 synthetic requests, no retry.',
  );
  var key = await stdin
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .first
      .timeout(const Duration(minutes: 3));
  if (stdin.hasTerminal) stdin.echoMode = true;
  final root = await Directory.systemTemp.createTemp('fly-chat-live-');
  final vault = _ProbeVault();
  LocalBusinessServer? server;
  final provider = _CountingProvider();
  final report = <String, dynamic>{
    'date': DateTime.now().toUtc().toIso8601String(),
    'syntheticOnly': true,
    'maximumRequests': 3,
    'jobs': <Json>[],
    'officialFlyUpload': false,
  };
  const extension = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
  final profile = '1' * 32;
  final identity = {'account': '2' * 32, 'conversation': '3' * 32};
  var attempts = 0;
  try {
    server = await LocalBusinessServer.start(
      root.path,
      vault: vault,
      aiProvider: provider,
    );
    final c = await server.business.customers.createCustomer(
      name: 'Synthetic Chat Acceptance',
    );
    server.browser.enable();
    final code = server.browser.native('pair', extension, profile)['code'];
    server.browser.desktop('approve', {
      'code': code,
      'scopes': browserScopes.toList(),
    });
    await BrowserChatBindings(server.business, server.browser).handle(
      {
        'view': 'chat_bind',
        ...identity,
        'version': 0,
        'customerId': c.id,
        'command': '4' * 32,
        'confirmed': true,
      },
      extension,
      profile,
    );
    await server.ai.configureProvider({
      'id': 'deepseek',
      'baseUrl': 'https://api.deepseek.com',
      'enabled': true,
      'model': 'deepseek-flash',
      'apiKey': key,
    });
    key = '';
    await server.ai.configureBusiness({
      'provider': 'deepseek',
      'baseUrl': 'https://api.deepseek.com',
      'permissions': ['customers', 'chats', 'memory'],
    });
    Future<Json> call(String view, Json payload) => server!.chats.handle(
      {'view': view, ...identity, 'bindingVersion': 1, 'payload': payload},
      extension,
      profile,
    );
    Future<void> save(String id, String text) async {
      await call('history_save', {
        'commandId': const Uuid().v4(),
        'confirmed': true,
        'sourceType': 'manual',
        'adapterVersion': 'live-synthetic-v1',
        'range': 'One synthetic selected message',
        'messages': [
          {
            'platformMessageId': id,
            'rawText': text,
            'observedOrder': 0,
            'direction': 'unknown',
          },
        ],
      });
    }

    Future<Json> run(String mode, String question) async {
      final preview = await call('analysis_preview', {
        'provider': 'deepseek',
        'model': 'deepseek-flash',
        'mode': mode,
        'question': question,
        'language': 'English',
        'tone': 'brief',
        'useMemory': true,
      });
      if (preview['cached'] == true) {
        return {'cached': true, 'jobId': preview['jobId']};
      }
      if (attempts >= 3) throw const AiFailure('PROBE_LIMIT');
      attempts++;
      final watch = Stopwatch()..start();
      final start = await call('analysis_start', {
        'previewId': preview['previewId'],
        'requestId': const Uuid().v4(),
        'confirmed': true,
        'confirmBudget': true,
      });
      Json job = {};
      final deadline = DateTime.now().add(const Duration(seconds: 140));
      while (DateTime.now().isBefore(deadline)) {
        job = await call('analysis_job', {'jobId': start['jobId']});
        if (!{'queued', 'running'}.contains(job['status'])) break;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      final row = <String, dynamic>{
        'mode': mode,
        'jobId': start['jobId'],
        'selectedMessages': preview['selected'],
        'status': job['status'],
        'error': job['error'],
        'valid': job['valid'],
        'usage': job['usage_json'] == null
            ? null
            : jsonDecode(job['usage_json'] as String),
        'cost': job['cost'],
        'currency': job['currency'],
        'elapsedMs': watch.elapsedMilliseconds,
        'hasCitedFindings':
            job['result'] is Map &&
            (job['result']['findings'] as List).isNotEmpty,
        'hasReply':
            job['result'] is Map &&
            (job['result']['reply'] as String).isNotEmpty,
      };
      final text = jsonEncode(job['result']);
      row['mentions200mm'] = text.contains('200');
      row['mentionsUSD'] = text.contains('USD');
      row['mentionsTarget15'] = text.contains('15');
      (report['jobs'] as List).add(row);
      stdout.writeln(jsonEncode(row));
      if (job['status'] != 'succeeded' || job['valid'] != true) {
        throw const AiFailure('LIVE_JOB_NOT_VERIFIED');
      }
      return job;
    }

    await save(
      'first',
      'Customer asks for PVC panels, width 200 mm, quantity 1,000 pcs, target USD 15.00/pc. No price or order has been accepted.',
    );
    await run(
      'incremental',
      'Summarize the confirmed evidence and unknowns, preserving exact specifications, quantities and currency.',
    );
    await save(
      'second',
      'Customer clarifies: delivery is requested in 30 days. Supplier has not agreed and payment terms remain unknown.',
    );
    await run(
      'incremental',
      'Summarize the confirmed evidence and unknowns, preserving exact specifications, quantities and currency.',
    );
    final before = attempts;
    final cache = await run(
      'incremental',
      'Summarize the confirmed evidence and unknowns, preserving exact specifications, quantities and currency.',
    );
    report['unchangedCacheHit'] = cache['cached'] == true;
    report['unchangedExtraRequests'] = attempts - before;
    await run(
      'reply',
      'Draft a short professional English specification confirmation. Ask to confirm payment terms; do not agree to price or delivery.',
    );
    report['memoryCount'] = (await call('chat_memories', {}))['total'];
    report['complete'] = true;
  } on AiFailure catch (error) {
    report['error'] = error.code;
    report['complete'] = false;
  } on Object catch (error) {
    report['errorType'] = error.runtimeType.toString();
    report['complete'] = false;
  } finally {
    key = '';
    report['jobAttempts'] = attempts;
    report['providerRequests'] = provider.calls;
    await server?.close();
    vault.clear();
    report['scopedCredentialsRemoved'] = vault.keys.every(
      (k) => vault.read(k) == null,
    );
    await root.delete(recursive: true);
    report['isolatedDataRemoved'] = !await root.exists();
    await File(args[0])
        .writeAsString(const JsonEncoder.withIndent('  ').convert(report));
    stdout.writeln(jsonEncode(report));
  }
}
