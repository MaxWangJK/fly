// Manual, explicitly paid verification. Never called by the automated suite.
// Secrets enter once through a pipe into the OS vault, never through arguments.
import 'dart:convert';
import 'dart:io';

import 'package:uuid/uuid.dart';

import 'package:fly/core/ai/ai_credentials.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/model_registry.dart';
import 'package:fly/core/local_service/business_service.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/core/local_service/service_identity.dart';

final _referencePattern = RegExp(r'^Fly\.LiveTest\.[a-f0-9-]{36}$');

Future<void> main(List<String> args) async {
  if (args.length == 2 && args.first == '--credential-stdin') {
    if (!_referencePattern.hasMatch(args[1]) || stdin.hasTerminal) {
      stderr.writeln(
        'A non-echoing input pipe and a test credential reference are required.',
      );
      exitCode = 2;
      return;
    }
    final secret = stdin.readLineSync();
    if (secret == null || !RegExp(r'^[\x21-\x7e]{1,2048}$').hasMatch(secret)) {
      stderr.writeln('INVALID_API_KEY');
      exitCode = 2;
      return;
    }
    CredentialVault.system().write(args[1], secret);
    stdout.writeln('Temporary OS credential stored.');
    return;
  }
  if (args.length != 4 ||
      args[0] != '--allow-paid-deepseek' ||
      !_referencePattern.hasMatch(args[1])) {
    stderr.writeln(
      'Usage: --allow-paid-deepseek <OS credential reference> <service executable> <report JSON>',
    );
    exitCode = 2;
    return;
  }
  final vault = CredentialVault.system();
  final secret = vault.read(args[1]);
  vault.delete(args[1]);
  if (secret == null || secret.isEmpty) {
    stderr.writeln('MISSING_TEST_CREDENTIAL');
    exitCode = 2;
    return;
  }
  final root = await Directory.systemTemp.createTemp('fly-ai-live-');
  final canonical = await root.resolveSymbolicLinks();
  final report = <String, dynamic>{
    'date': DateTime.now().toUtc().toIso8601String(),
    'provider': 'deepseek',
    'baseUrl': officialAiBases['deepseek'],
    'realApi': true,
    'syntheticInputsOnly': true,
    'automaticRetries': 0,
    'maxGeneratedRequests': 4,
    'maxOutputTokensPerRequest': 512,
    'feeEstimate': null,
    'officialInvoiceVerified': false,
    'checks': <Map<String, dynamic>>[],
    'passed': false,
  };
  ServiceClient? client;
  final config = AiProviderConfig.fromJson({
    'id': 'deepseek',
    'baseUrl': officialAiBases['deepseek'],
  });
  try {
    report['phase'] = 'service_start';
    var active = await ServiceClient.connect(canonical, executable: args[2]);
    client = active;
    report['phase'] = 'configure_provider';
    await active.request(
      'PUT',
      '/v1/ai/providers/deepseek',
      body: {
        'id': 'deepseek',
        'baseUrl': officialAiBases['deepseek'],
        'enabled': true,
        'model': 'deepseek-flash',
        'apiKey': secret,
        'options': {'maxOutput': 64, 'timeoutSeconds': 60, 'thinking': false},
      },
    );
    final publicConfig = await active.request('GET', '/v1/ai/configuration');
    if (jsonEncode(publicConfig).contains(secret)) {
      throw const _Failed('KEY_READBACK');
    }
    report['phase'] = 'model_discovery';
    final models = await active.request(
      'POST',
      '/v1/ai/providers/deepseek/models',
      body: {},
    );
    report['modelDiscovery'] = models;
    String? conversation;
    for (var index = 0; index < 4; index++) {
      report['phase'] = 'generation_$index';
      final requestId = const Uuid().v4();
      final thinking = index == 2;
      final body = <String, dynamic>{
        'requestId': requestId,
        'provider': 'deepseek',
        'model': index == 3 ? 'deepseek-v4-pro' : 'deepseek-flash',
        'task': 'general_chat',
        'stream': index == 1 || thinking,
        if (index == 1) 'conversationId': conversation,
        'input': index == 1
            ? 'Return only the uppercase marker from the previous user message.'
            : thinking
            ? 'Calculate 7 times 13. Reply with the number only.'
            : 'Reply exactly with this marker: FLY_LIVE_OK',
        'options': {
          'maxOutput': thinking ? 512 : 64,
          'timeoutSeconds': 60,
          'thinking': thinking,
          if (thinking) 'effort': 'low',
        },
        'consent': {
          'provider': 'deepseek',
          'baseUrl': officialAiBases['deepseek'],
          'attachments': [],
          'history': index == 1,
        },
      };
      final watch = Stopwatch()..start();
      var job = await active.request('POST', '/v1/ai/requests', body: body);
      conversation = job['conversation_id'] as String;
      var partialObserved = false;
      while (['queued', 'running'].contains(job['status'])) {
        if (watch.elapsed > const Duration(seconds: 75)) {
          throw const _Failed('LOCAL_POLL_TIMEOUT');
        }
        await Future<void>.delayed(const Duration(milliseconds: 150));
        job = await active.request('GET', '/v1/ai/requests/$requestId');
        if (job['status'] == 'running' &&
            (job['content'] as String).isNotEmpty) {
          partialObserved = true;
        }
      }
      final text = (job['content'] as String).trim();
      final usage =
          jsonDecode(job['usage_json'] as String) as Map<String, dynamic>;
      final row = <String, dynamic>{
        'case': [
          'non_stream_text',
          'stream_multi_turn',
          'stream_thinking_low',
          'pro_non_stream_text',
        ][index],
        'requestId': requestId,
        'model': job['model'],
        'status': job['status'],
        'finishReason': job['finish_reason'],
        'error': job['error'],
        'durationMs': watch.elapsedMilliseconds,
        'partialObserved': partialObserved,
        'usage': usage,
        'cost': job['cost'],
        'expectedAnswerMatched': thinking
            ? text == '91'
            : text.contains('FLY_LIVE_OK'),
      };
      (report['checks'] as List).add(row);
      stdout.writeln(jsonEncode(row));
      if (job['status'] != 'succeeded') throw _Failed(_safeCode(job['error']));
      if (row['expectedAnswerMatched'] != true ||
          job['finish_reason'] != 'stop' ||
          usage['input'] is! int ||
          usage['output'] is! int) {
        throw const _Failed('RESPONSE_VERIFICATION_FAILED');
      }
      if (index == 0) {
        final repeated = await active.request(
          'POST',
          '/v1/ai/requests',
          body: body,
        );
        report['idempotentReplaySameJob'] =
            repeated['id'] == requestId &&
            repeated['created_at'] == job['created_at'];
        active.dispose();
        active = await ServiceClient.connect(
          canonical,
          executable: args[2],
          launch: false,
        );
        client = active;
        final restored = await active.request(
          'GET',
          '/v1/ai/requests/$requestId',
        );
        report['reconnectedResultRetained'] =
            restored['content'] == job['content'];
      }
    }
    final usage = await active.request('GET', '/v1/ai/usage');
    report['usageRows'] = (usage['items'] as List).length;
    if (report['usageRows'] != 4 ||
        report['idempotentReplaySameJob'] != true ||
        report['reconnectedResultRetained'] != true) {
      throw const _Failed('PERSISTENCE_VERIFICATION_FAILED');
    }
    report['passed'] = true;
  } on BusinessFailure catch (error) {
    report['error'] = _safeCode(error.code);
    report['localHttpStatus'] = error.status;
    exitCode = 1;
  } on _Failed catch (error) {
    report['error'] = error.code;
    exitCode = 1;
  } catch (_) {
    report['error'] = 'LOCAL_VERIFICATION_ERROR';
    exitCode = 1;
  } finally {
    AiCredentialManager(vault, canonical).delete(config);
    vault.delete(args[1]);
    try {
      await client?.stop();
    } catch (_) {
      /* Preserve only this test root if still active. */
    }
    client?.dispose();
    final discovery = File('$canonical/.fly-service.json');
    for (var i = 0; i < 50 && await discovery.exists(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    report['temporaryProviderCredentialRemoved'] = !AiCredentialManager(
      vault,
      canonical,
    ).exists(config);
    report['temporaryServiceStopped'] = !await discovery.exists();
    if (report['temporaryServiceStopped'] == true) {
      var absent = true;
      await for (final entity in root.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is File &&
            latin1.decode(await entity.readAsBytes()).contains(secret)) {
          absent = false;
        }
      }
      report['secretAbsentFromTestFiles'] = absent;
      vault.delete(ServiceIdentity.key(canonical));
      // This unique directory was created above, never selected from user paths.
      await root.delete(recursive: true);
    }
    report['temporaryDirectoryRemoved'] = !await root.exists();
    if (report['temporaryProviderCredentialRemoved'] != true ||
        report['temporaryServiceStopped'] != true ||
        report['secretAbsentFromTestFiles'] != true ||
        report['temporaryDirectoryRemoved'] != true) {
      report['passed'] = false;
      exitCode = 1;
    }
    await File(args[3]).writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(report)}\n',
      flush: true,
    );
    stdout.writeln(
      jsonEncode({
        'passed': report['passed'],
        'checks': (report['checks'] as List).length,
        'error': report['error'],
        'credentialsCleaned': report['temporaryProviderCredentialRemoved'],
        'testDirectoryRemoved': report['temporaryDirectoryRemoved'],
      }),
    );
  }
}

String _safeCode(Object? code) =>
    code is String && RegExp(r'^[A-Z_]{1,80}$').hasMatch(code)
    ? code
    : 'PROVIDER_ERROR';

class _Failed implements Exception {
  const _Failed(this.code);
  final String code;
}
