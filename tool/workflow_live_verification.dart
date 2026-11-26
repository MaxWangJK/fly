import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_credentials.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/business/business_tools.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/core/local_service/service_identity.dart';

import 'support/business_fixture.dart';

/// Explicit six-call opt-in. Synthetic DB only, no retries or production input.
/// Secret input is non-echoed terminal/stdin, never an argument or file.
Future<void> main(List<String> args) async {
  if (args.length != 3 || args[0] != '--allow-six-paid-deepseek-workflows') {
    stderr.writeln(
      'Requires explicit six-call flag, service executable and report path.',
    );
    exitCode = 2;
    return;
  }
  final hadTerminal = stdin.hasTerminal;
  final echo = hadTerminal ? stdin.echoMode : false;
  if (hadTerminal) stdin.echoMode = false;
  stdout.writeln('READY_FOR_SECRET_NO_ECHO');
  final secret = stdin.readLineSync()?.trim();
  if (hadTerminal) stdin.echoMode = echo;
  if (secret == null || secret.isEmpty) {
    exitCode = 2;
    return;
  }
  final temporary = await Directory.systemTemp.createTemp('fly-stage05-live-');
  final root = await temporary.resolveSymbolicLinks();
  final vault = CredentialVault.system();
  const config = AiProviderConfig(
    id: 'deepseek',
    baseUrl: 'https://api.deepseek.com',
    enabled: true,
    model: 'deepseek-flash',
  );
  final report = <String, dynamic>{
    'date': DateTime.now().toUtc().toIso8601String(),
    'syntheticOnly': true,
    'maxPaidRequests': 6,
    'automaticRetries': 0,
    'officialInvoiceVerified': false,
    'checks': <Json>[],
    'passed': false,
  };
  ServiceClient? client;
  try {
    final db = AppDatabase(NativeDatabase(File('$root/fly.db')));
    try {
      await db.ensureBuiltInData();
      await seedBusinessFixture(db, DateTime.now());
    } finally {
      await db.close();
    }
    client = await ServiceClient.connect(
      root,
      vault: vault,
      executable: args[1],
    );
    report['liveWorkflowVersion'] = (await client.request('GET', '/v1/ai/configuration'))['businessWorkflowVersion'];
    await client.request(
      'PUT',
      '/v1/ai/providers/deepseek',
      body: {...config.toJson(), 'apiKey': secret},
    );
    final target = {'provider': config.id, 'baseUrl': config.baseUrl};
    await client.request(
      'PUT',
      '/v1/ai/business/configuration',
      body: {...target, 'permissions': businessPermissions.keys.toList()},
    );
    final who =
        (await client.request('GET', '/v1/ai/memory/configuration'))['identity']
            as Json;
    await client.request(
      'POST',
      '/v1/ai/memory/mutate',
      body: {
        'commandId': const Uuid().v4(),
        'action': 'create',
        'draft': {
          'type': 'user',
          'subjectType': 'user',
          'subjectId': who['user'],
          'semanticKey': 'reply.style',
          'title': 'Synthetic preference',
          'content': 'Use brief courteous business wording. Never promise an unconfirmed price or delivery date.',
          'knowledgeType': 'preference',
        },
      },
    );
    final cases = <Json>[
      {
        'workflowType': 'customer_analysis',
        'object': {'type': 'customer', 'id': 'demo-customer-a'},
        'useMemory': true,
        'question': '分析已有需求、未知信息和下一步。仅给2项行动、每节最多2句。',
        'language': '中文',
      },
      {
        'workflowType': 'negotiation_strategy',
        'object': {'type': 'customer', 'id': 'demo-customer-a'},
        'useMemory': true,
        'question': 'Customer message: Your price is too high. Can you offer 60 days credit? No actual price or credit approval has been recorded. Give two options and a concise English external draft without accepting credit or inventing price/delivery.',
        'language': 'English',
      },
      {
        'workflowType': 'daily_plan',
        'question': '结合真实任务给今日重点和2项具体任务建议，不重复已有任务。',
        'availableMinutes': 120,
        'language': '中文',
      },
      {
        'workflowType': 'weekly_review',
        'question': '复盘本周真实记录和未知项。不要把任务完成解释为订单成交、已付款或策略成功。每节最多2句，至多2项行动。',
        'language': '中文',
      },
      {
        'workflowType': 'product_matching',
        'productQuery': 'WPC',
        'question': '请介绍本地匹配产品。需求是WPC板材，规格、认证、MOQ和交期尚不明确；不要编造参数。给一个简短英文产品介绍。',
        'language': 'English',
      },
      {
        'workflowType': 'business_translation',
        'question': 'Please confirm the quantity of 15 sample panels. Price, payment and delivery date remain unconfirmed.',
        'language': 'Spanish',
        'replyOnly': true,
      },
    ];
    var count = 0;
    Json? planJob;
    for (final scenario in cases) {
      final preview = await client.request(
        'POST',
        '/v1/ai/workflows/preview',
        body: {...target, ...scenario},
      );
      if (preview['noProducts'] == true) {
        throw const AiFailure('WORKFLOW_NO_PRODUCTS');
      }
      if (++count > 6) throw StateError('CALL_LIMIT');
      final id = const Uuid().v4();
      final command = {
        'workflowPreview': preview['workflowPreview'],
        'requestId': id,
        'confirmed': true,
        'confirmBudget': true,
      };
      await client.request('POST', '/v1/ai/workflows/start', body: command);
      Json? job;
      for (var i = 0; i < 400; i++) {
        job = await client.request('GET', '/v1/ai/requests/$id');
        if (!['queued', 'running'].contains(job['status'])) break;
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      final meta = jsonDecode(job!['options_json'] as String) as Json;
      (report['checks'] as List).add({
        'workflowType': scenario['workflowType'],
        'language': scenario['language'],
        'recordCount': preview['businessPreview']?['recordCount'] ?? 0,
        'memoryCount': preview['businessPreview']?['memoryCount'] ?? 0,
        'contextBytes': preview['businessPreview']?['bytes'],
        'status': job['status'],
        'error': job['error'],
        'finishReason': job['finish_reason'],
        'usage': jsonDecode(job['usage_json'] as String),
        'cost': job['cost'],
        'currency': job['currency'],
        'durationMs': job['duration_ms'],
        'result': meta['workflow']['result'],
        'factChecks': meta['workflow']['checks'],
        'actionCount': (meta['workflow']['actions'] as List).length,
        'semanticReview': 'pending_human_review',
      });
      if (job['status'] != 'succeeded') {
        throw AiFailure(job['error'] as String? ?? 'WORKFLOW_LIVE_FAILED');
      }
      final replay = await client.request(
        'POST',
        '/v1/ai/workflows/start',
        body: command,
      );
      if (replay['id'] != id) throw StateError('IDEMPOTENCY');
      if (scenario['workflowType'] == 'customer_analysis') {
        final cached = await client.request(
          'POST',
          '/v1/ai/workflows/preview',
          body: {...target, ...scenario},
        );
        report['cacheReusedWithoutPaidCall'] = cached['cached']?['id'] == id;
      }
      if (scenario['workflowType'] == 'daily_plan') planJob = job;
      stdout.writeln('VERIFIED_${scenario['workflowType']}');
    }
    if (planJob != null) {
      final opts = jsonDecode(planJob['options_json'] as String) as Json;
      final action = (opts['workflow']['actions'] as List)
          .cast<Json>()
          .firstOrNull;
      if (action == null) throw StateError('NO_PLAN_ACTION');
      await client.request(
        'PUT',
        '/v1/ai/workflows/configuration',
        body: {'taskWritesEnabled': true},
      );
      final approval = await client.request(
        'POST',
        '/v1/ai/workflows/actions/preview',
        body: {
          'jobId': planJob['id'],
          'actionId': action['id'],
          'expectedVersion': 1,
        },
      );
      final command = {
        'commandId': const Uuid().v4(),
        'jobId': planJob['id'],
        'actionId': action['id'],
        'expectedVersion': 1,
        'operation': 'execute',
        'approvalPreview': approval['approvalPreview'],
        'confirmed': true,
      };
      final created = await client.request(
        'POST',
        '/v1/ai/workflows/actions/mutate',
        body: command,
      );
      final duplicate = await client.request(
        'POST',
        '/v1/ai/workflows/actions/mutate',
        body: command,
      );
      report['confirmedTaskCreatedOnce'] =
          created['taskId'] != null && created['taskId'] == duplicate['taskId'];
    }
    final ledger =
        (await client.request('GET', '/v1/ai/usage'))['items'] as List;
    report['actualRequests'] = ledger.length;
    report['usage'] = {
      'input': ledger.fold<int>(
        0,
        (n, r) =>
            n + (jsonDecode(r['usage_json'] as String)['input'] as int? ?? 0),
      ),
      'output': ledger.fold<int>(
        0,
        (n, r) =>
            n + (jsonDecode(r['usage_json'] as String)['output'] as int? ?? 0),
      ),
    };
    report['protocolPassed'] =
        ledger.length == 6 && report['confirmedTaskCreatedOnce'] == true;
    report['semanticReviewComplete'] = false;
    report['businessSemanticsAllPassed'] = false;
  } on AiFailure catch (e) {
    report['error'] = e.code;
    exitCode = 1;
  } catch (_) {
    report['error'] = 'LOCAL_WORKFLOW_VERIFICATION_FAILED';
    exitCode = 1;
  } finally {
    AiCredentialManager(vault, root).delete(config);
    try {
      await client?.stop();
    } catch (_) {
      /* Retain owned root if stop failed. */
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
    await for (final entity in temporary.list(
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
      await temporary.delete(recursive: true);
    }
    report['temporaryDirectoryRemoved'] = !await temporary.exists();
    if (!clean ||
        report['credentialRemoved'] != true ||
        report['serviceStopped'] != true ||
        report['temporaryDirectoryRemoved'] != true) {
      report['passed'] = false;
      exitCode = 1;
    }
    await File(
      args[2],
    ).writeAsString('${const JsonEncoder.withIndent('  ').convert(report)}\n');
  }
}
