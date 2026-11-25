import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_credentials.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/business_service.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/core/local_service/service_identity.dart';

import 'support/business_fixture.dart';

/// Explicit, synthetic-only live verification: at most four paid requests.
/// No secret arguments, files, retries, production DB or automatic test hooks.
Future<void> main(List<String> args) async {
  if (args.length != 4 ||
      !{
        '--allow-paid-deepseek',
        '--allow-paid-deepseek-reply-only',
      }.contains(args[0]) ||
      !RegExp(r'^Fly\.LiveTest\.[a-f0-9-]{36}$').hasMatch(args[1])) {
    stderr.writeln(
      'Usage: --allow-paid-deepseek <OS credential reference> <service executable> <report JSON>',
    );
    exitCode = 2;
    return;
  }
  final replyOnly = args[0] == '--allow-paid-deepseek-reply-only';
  final maximum = replyOnly ? 1 : 4;
  final vault = CredentialVault.system(),
      secret = CredentialVault.system().read(args[1]);
  vault.delete(args[1]);
  if (secret == null) {
    stderr.writeln('MISSING_TEST_CREDENTIAL');
    exitCode = 2;
    return;
  }
  final directory = await Directory.systemTemp.createTemp('fly-memory-live-'),
      root = await directory.resolveSymbolicLinks();
  const config = AiProviderConfig(
    id: 'deepseek',
    baseUrl: 'https://api.deepseek.com',
    enabled: true,
    model: 'deepseek-flash',
  );
  final target = {'provider': config.id, 'baseUrl': config.baseUrl};
  final report = <String, dynamic>{
    'date': DateTime.now().toUtc().toIso8601String(),
    'realProvider': true,
    'syntheticDataOnly': true,
    'maxPaidRequests': maximum,
    'replyOnly': replyOnly,
    'automaticRetries': 0,
    'officialInvoiceVerified': false,
    'checks': <Json>[],
    'passed': false,
  };
  ServiceClient? client;
  final customerCalls = <Json>[
    {
      'tool': 'get_customer_profile',
      'parameters': {'id': 'demo-customer-a'},
    },
    {
      'tool': 'get_customer_activity',
      'parameters': {'id': 'demo-customer-a', 'limit': 50},
    },
  ];
  Future<Json> preview(
    String question, {
    String type = 'customer',
    String? subjectId,
    List<Json>? calls,
  }) => client!.request(
    'POST',
    '/v1/ai/memory/preview',
    body: {
      ...target,
      'model': 'deepseek-flash',
      'question': question,
      'type': type,
      'subjectType': type == 'customer' ? 'customer' : 'user',
      'subjectId': subjectId ?? 'demo-customer-a',
      'calls': calls ?? customerCalls,
    },
  );
  var paid = 0;
  Future<Json> generate(String label, Json body, Json context) async {
    if (++paid > maximum) throw const AiFailure('LIVE_REQUEST_LIMIT');
    final watch = Stopwatch()..start();
    var job = await client!.request('POST', '/v1/ai/requests', body: body);
    while (['queued', 'running'].contains(job['status']) &&
        watch.elapsed < const Duration(seconds: 110)) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      job = await client!.request(
        'GET',
        "/v1/ai/requests/${body['requestId']}",
      );
    }
    final replay = await client!.request('POST', '/v1/ai/requests', body: body);
    final content = job['content'] as String? ?? '';
    (report['checks'] as List).add({
      'case': label,
      'status': job['status'],
      'finishReason': job['finish_reason'],
      'durationMs': watch.elapsedMilliseconds,
      'recordCount': context['recordCount'],
      'memoryCount': context['memoryCount'],
      'contextBytes': context['bytes'],
      'usage': jsonDecode(job['usage_json'] as String),
      'cost': job['cost'],
      'currency': job['currency'],
      'idempotentReplay': replay['id'] == job['id'],
      'outputText': content,
    });
    stdout.writeln('$label: ${job['status']}');
    if (job['status'] != 'succeeded' ||
        job['finish_reason'] == 'length' ||
        content.trim().isEmpty ||
        replay['id'] != job['id']) {
      throw const AiFailure('LIVE_MEMORY_VERIFICATION_FAILED');
    }
    return job;
  }

  Json request(Json p) => {
    'requestId': const Uuid().v4(),
    'provider': 'deepseek',
    'model': 'deepseek-flash',
    'task': p['task'],
    'input': p['question'],
    'memoryPreview': p['memoryPreview'],
    'stream': true,
    'consent': {...target, 'attachments': [], 'history': false},
  };
  try {
    final db = AppDatabase(NativeDatabase(File('$root/fly.db')));
    try {
      await db.ensureBuiltInData();
      await seedBusinessFixture(db, DateTime.now());
    } finally {
      await db.close();
    }
    client = await ServiceClient.connect(root, executable: args[2]);
    await client.request(
      'PUT',
      '/v1/ai/providers/deepseek',
      body: {
        ...config.toJson(),
        'apiKey': secret,
        'options': {'thinking': false, 'maxOutput': 2048, 'timeoutSeconds': 90},
      },
    );
    await client.request(
      'PUT',
      '/v1/ai/business/configuration',
      body: {
        ...target,
        'permissions': ['memory', 'customers', 'followups', 'records', 'goals'],
      },
    );
    final identity =
        (await client.request('GET', '/v1/ai/memory/configuration'))['identity']
            as Json;
    var memories = <dynamic>[], validSources = 0;
    if (!replyOnly) {
      const question =
          '提取这个客户有明确依据的长期候选记忆，最多3条，summary不超过200字；采购数量、价格和承诺未知时不要编造。请返回规定JSON。';
      final initial = await preview(question);
      await generate('initial_customer_memory', request(initial), initial);
      memories =
          (await client.request(
                'POST',
                '/v1/ai/memory/list',
                body: {
                  'type': 'customer',
                  'subjectType': 'customer',
                  'subjectId': 'demo-customer-a',
                },
              ))['items']
              as List;
      if (memories.isEmpty) throw const AiFailure('NO_LIVE_CANDIDATES');
      report['initialCandidates'] = memories.length;
      report['candidateStatesOnly'] = memories.every(
        (m) => {'proposed', 'disputed'}.contains(m['confirmation']),
      );
      for (final m in memories) {
        validSources +=
            ((await client.request(
                      'GET',
                      "/v1/ai/memory/items/${m['id']}",
                    ))['sources']
                    as List)
                .length;
      }
      report['sourceBindingsVerified'] = validSources;
      final before =
          ((await client.request('GET', '/v1/ai/usage'))['items'] as List)
              .length;
      final cached = await preview(question);
      report['noChangeWithoutApi'] =
          cached['noChanges'] == true &&
          ((await client.request('GET', '/v1/ai/usage'))['items'] as List)
                  .length ==
              before;
      final shared = AppDatabase(await client.databaseConnection());
      try {
        final at = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        await shared.customStatement(
          'INSERT INTO customer_follow_ups(id,customer_id,followed_up_at,content,next_action,created_at,updated_at) VALUES(?,?,?,?,?,?,?)',
          [
            'demo-live-new',
            'demo-customer-a',
            at,
            'Customer confirmed neutral carton for the sample. Quantity not yet specified.',
            'Confirm sample delivery address',
            at,
            at,
          ],
        );
      } finally {
        await shared.close();
      }
      final delta = await preview(question);
      report['deltaOnlyNewRecord'] = delta['recordCount'] == 1;
      await generate('incremental_new_followup', request(delta), delta);
      final profile = await preview(
        '仅根据已记录目标和工作记录提出业务画像候选，区分当前重点与长期偏好，不推断私人敏感属性。返回规定JSON。',
        type: 'user',
        subjectId: identity['user'] as String,
        calls: [
          {'tool': 'get_business_goals', 'parameters': {}},
          {'tool': 'get_work_records', 'parameters': {}},
        ],
      );
      await generate('user_business_profile', request(profile), profile);
    }
    await client.request(
      'POST',
      '/v1/ai/memory/mutate',
      body: {
        'commandId': const Uuid().v4(),
        'action': 'create',
        'draft': {
          'type': 'user',
          'subjectType': 'user',
          'subjectId': identity['user'],
          'semanticKey': 'reply.style',
          'title': 'Reply style',
          'content': 'Use concise polite English. Ask one specific question and do not make commercial promises.',
          'knowledgeType': 'preference',
        },
      },
    );
    memories =
        (await client.request(
              'POST',
              '/v1/ai/memory/list',
              body: {
                'type': 'customer',
                'subjectType': 'customer',
                'subjectId': 'demo-customer-a',
              },
            ))['items']
            as List;
    final eligible = memories
        .where(
          (m) => m['confirmation'] == 'proposed' && m['freshness'] == 'current',
        )
        .firstOrNull;
    if (eligible != null) {
      await client.request(
        'POST',
        '/v1/ai/memory/mutate',
        body: {
          'commandId': const Uuid().v4(),
          'action': 'confirm',
          'id': eligible['id'],
          'expectedVersion': eligible['version'],
        },
      );
      report['confirmedModelCandidateForReply'] = true;
    }
    final reply = await client.request(
      'POST',
      '/v1/ai/business/preview',
      body: {
        ...target,
        'question': '请写一封简短英文样品跟进回复，确认尚缺的信息，不承诺未确认的价格或交期。',
        'calls': customerCalls,
        'object': {'type': 'customer', 'id': 'demo-customer-a'},
        'useMemory': true,
      },
    );
    if ((reply['memoryCount'] as int) < 1) {
      throw const AiFailure('MEMORY_NOT_IN_REPLY_CONTEXT');
    }
    final replyJob = await generate('memory_assisted_business_reply', {
      'requestId': const Uuid().v4(),
      'provider': 'deepseek',
      'model': 'deepseek-flash',
      'task': 'business_reply',
      'input': reply['question'],
      'businessPreview': reply['previewId'],
      'stream': true,
      'consent': {...target, 'attachments': [], 'history': false},
    }, reply);
    final replyText = replyJob['content'] as String;
    report['replyUsesEnglish'] =
        RegExp(r'[A-Za-z]{3,}').hasMatch(replyText) &&
        !RegExp(r'[\u4e00-\u9fff]').hasMatch(replyText);
    report['replyIsConciseDraft'] =
        replyText.length < 2000 &&
        !replyText.contains('demo-customer-a') &&
        !replyText.contains('memory ');
    report['usageRows'] =
        ((await client.request('GET', '/v1/ai/usage'))['items'] as List).length;
    report['memoryMetrics'] = await client.request(
      'GET',
      '/v1/ai/memory/metrics',
    );
    report['passed'] = replyOnly
        ? report['usageRows'] == 1 &&
              report['replyUsesEnglish'] == true &&
              report['replyIsConciseDraft'] == true
        : report['usageRows'] == 4 &&
              report['noChangeWithoutApi'] == true &&
              report['deltaOnlyNewRecord'] == true &&
              report['candidateStatesOnly'] == true &&
              validSources > 0;
    if (report['passed'] != true) {
      exitCode = 1;
    }
  } on AiFailure catch (e) {
    report['error'] = e.code;
    exitCode = 1;
  } on BusinessFailure catch (e) {
    report['error'] = e.code;
    exitCode = 1;
  } catch (_) {
    report['error'] = 'LOCAL_MEMORY_LIVE_VERIFICATION_FAILED';
    exitCode = 1;
  } finally {
    AiCredentialManager(vault, root).delete(config);
    vault.delete(args[1]);
    try {
      await client?.stop();
    } catch (_) {
      /* Only this owned test directory is retained if stop fails. */
    }
    client?.dispose();
    final discovery = File('$root/.fly-service.json');
    for (var i = 0; i < 50 && await discovery.exists(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    report['credentialRemoved'] = !AiCredentialManager(
      vault,
      root,
    ).exists(config);
    report['serviceStopped'] = !await discovery.exists();
    var clean = true;
    await for (final entity in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is File &&
          latin1.decode(await entity.readAsBytes()).contains(secret)) {
        clean = false;
      }
    }
    report['secretAbsentFromFiles'] = clean;
    if (report['serviceStopped'] == true) {
      vault.delete(ServiceIdentity.key(root));
      await directory.delete(recursive: true);
    }
    report['temporaryDirectoryRemoved'] = !await directory.exists();
    if (report['credentialRemoved'] != true ||
        report['serviceStopped'] != true ||
        !clean ||
        report['temporaryDirectoryRemoved'] != true) {
      report['passed'] = false;
      exitCode = 1;
    }
    await File(
      args[3],
    ).writeAsString('${const JsonEncoder.withIndent('  ').convert(report)}\n');
  }
}
