import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_credentials.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/model_registry.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/business_service.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/core/local_service/service_identity.dart';
import 'package:fly/core/storage/database_safety.dart';

import 'support/business_fixture.dart';

/// Explicit opt-in, isolated workspace, at most four paid business calls.
/// Real data mode makes a consistent read-only source snapshot and sends only
/// one customer and their latest follow-up. It never prints customer content.
/// A credential is read from the OS vault; never accepted on the command line.
Future<void> main(List<String> args) async {
  final real = args.isNotEmpty && args[0] == '--allow-real-customer-snapshot';
  if (args.length != (real ? 5 : 4) ||
      (!real && args[0] != '--allow-paid-deepseek') ||
      !RegExp(r'^Fly\.LiveTest\.[a-f0-9-]{36}$').hasMatch(args[1])) {
    stderr.writeln(
      'Usage: --allow-paid-deepseek <OS credential reference> <service executable> <report JSON>; or --allow-real-customer-snapshot with an additional source DB path',
    );
    exitCode = 2;
    return;
  }
  final vault = CredentialVault.system(),
      secret = CredentialVault.system().read(args[1]);
  vault.delete(args[1]);
  if (secret == null) {
    stderr.writeln('MISSING_TEST_CREDENTIAL');
    exitCode = 2;
    return;
  }
  final directory = await Directory.systemTemp.createTemp('fly-business-live-');
  final root = await directory.resolveSymbolicLinks();
  final config = AiProviderConfig(
    id: 'deepseek',
    baseUrl: officialAiBases['deepseek']!,
  );
  final target = <String, dynamic>{
    'provider': config.id,
    'baseUrl': config.baseUrl,
  };
  final report = <String, dynamic>{
    'date': DateTime.now().toUtc().toIso8601String(),
    'realProvider': true,
    'syntheticBusinessDatabase': !real,
    'maxRequests': real ? 2 : 4,
    'automaticRetries': 0,
    'maxOutputTokens': 768,
    'officialInvoiceVerified': false,
    'checks': <Json>[],
    'passed': false,
  };
  ServiceClient? client;
  String? originalHash;
  try {
    if (real) {
      final source = File(args[4]);
      originalHash = sha256.convert(await source.readAsBytes()).toString();
      report['sourceSchema'] = DatabaseSafety.inspect(source.path);
      await DatabaseSafety.snapshot(source.path, '$root/fly.db');
      report['snapshotIntegrityVerified'] = true;
      await DatabaseSafety.beforeOpen(root);
    }
    var customerId = 'demo-customer-a';
    final db = AppDatabase(NativeDatabase(File('$root/fly.db')));
    try {
      await db.ensureBuiltInData();
      if (real) {
        final rows = await db.customSelect('''SELECT c.id FROM customers c
          WHERE c.deleted_at IS NULL
          ORDER BY (SELECT MAX(f.followed_up_at) FROM customer_follow_ups f
            WHERE f.customer_id=c.id AND f.deleted_at IS NULL) DESC,
            c.created_at DESC,c.id LIMIT 1''').get();
        if (rows.isEmpty) throw const AiFailure('NO_CUSTOMER_TO_VERIFY');
        customerId = rows.single.read<String>('id');
      } else {
        await seedBusinessFixture(db, DateTime.now());
      }
    } finally {
      await db.close();
    }
    client = await ServiceClient.connect(root, executable: args[2]);
    await client.request(
      'PUT',
      '/v1/ai/providers/deepseek',
      body: {
        ...config.toJson(),
        'enabled': true,
        'model': 'deepseek-flash',
        'apiKey': secret,
        'options': {'maxOutput': 768, 'timeoutSeconds': 90, 'thinking': false},
      },
    );
    final previousUsageRows =
        ((await client.request('GET', '/v1/ai/usage'))['items'] as List).length;
    await client.request(
      'PUT',
      '/v1/ai/business/configuration',
      body: {
        ...target,
        'permissions': [
          'customers',
          'followups',
          if (!real) ...['tasks', 'records'],
        ],
      },
    );
    final cases = <Json>[
      {
        'case': 'customer_analysis',
        'question': '基于资料分析这个客户。区分已知事实、推测与建议，明确缺少的采购数据，不超过200字。',
        'template': 'customer',
        'calls': [
          {
            'tool': 'get_customer_profile',
            'parameters': {'id': customerId},
          },
          {
            'tool': 'get_customer_activity',
            'parameters': {'id': customerId, if (real) 'limit': 1},
          },
        ],
      },
      {
        'case': 'followup_advice',
        'question': '为这个客户提出具体的下一次跟进建议；不猜测数量和成交概率，不超过200字。',
        'template': 'followup',
        'calls': [
          {
            'tool': 'get_customer_profile',
            'parameters': {'id': customerId},
          },
          {
            'tool': 'get_customer_activity',
            'parameters': {'id': customerId, if (real) 'limit': 1},
          },
        ],
      },
      {
        'case': 'task_analysis',
        'question': '分析我的任务与逾期问题，基于本地统计提出优先顺序。不编造工作小时，不超过200字。',
        'template': 'tasks',
        'calls': [
          {'tool': 'get_task_statistics', 'parameters': {}},
          {'tool': 'get_overdue_tasks', 'parameters': {}},
        ],
      },
      {
        'case': 'work_summary',
        'question': '总结这些真实记录的进展、未确认事项及下一步。不将缺少工时当成零小时，不超过200字。',
        'template': 'work',
        'calls': [
          {'tool': 'get_work_records', 'parameters': {}},
        ],
      },
    ];
    for (final item in real ? cases.take(2) : cases) {
      final preview = await client.request(
        'POST',
        '/v1/ai/business/preview',
        body: {
          ...target,
          'question': item['question'],
          'template': item['template'],
          'calls': item['calls'],
        },
      );
      final id = const Uuid().v4(), watch = Stopwatch()..start();
      final body = <String, dynamic>{
        'requestId': id,
        ...target,
        'model': 'deepseek-flash',
        'task': 'customer_analysis',
        'input': item['question'],
        'businessPreview': preview['previewId'],
        'stream': true,
        'consent': {...target, 'attachments': [], 'history': false},
      }..remove('baseUrl');
      var job = await client.request('POST', '/v1/ai/requests', body: body);
      while (['queued', 'running'].contains(job['status']) &&
          watch.elapsed < const Duration(seconds: 105)) {
        await Future<void>.delayed(const Duration(milliseconds: 200));
        job = await client.request('GET', '/v1/ai/requests/$id');
      }
      final saved = await client.request('GET', '/v1/ai/business/analyses/$id');
      final usage = jsonDecode(job['usage_json'] as String) as Json;
      final text = job['content'] as String;
      final check = <String, dynamic>{
        'case': item['case'],
        'status': job['status'],
        'finishReason': job['finish_reason'],
        'durationMs': watch.elapsedMilliseconds,
        'records': preview['recordCount'],
        'contextBytes': preview['bytes'],
        'truncated': preview['truncated'],
        'usage': usage,
        'cost': job['cost'],
        'currency': job['currency'],
        'sourceCount': ((saved['business'] as Json)['sources'] as List).length,
        'sourceStillValid': saved['validForReuse'],
        'nonEmpty': text.trim().isNotEmpty,
        if (!real) 'outputText': text,
        if (real) 'outputCharacters': text.runes.length,
      }; // Public evidence must never contain real customer data or responses.
      (report['checks'] as List).add(check);
      stdout.writeln(
        '${item['case']}: ${job['status']}; ${watch.elapsedMilliseconds}ms',
      );
      if (job['status'] != 'succeeded' ||
          text.trim().isEmpty ||
          usage['input'] is! int ||
          usage['output'] is! int ||
          saved['validForReuse'] != true) {
        throw const AiFailure('LIVE_BUSINESS_VERIFICATION_FAILED');
      }
      final replay = await client.request(
        'POST',
        '/v1/ai/requests',
        body: body,
      );
      if (replay['id'] != id) throw const AiFailure('IDEMPOTENCY_FAILED');
    }
    report['usageRows'] =
        ((await client.request('GET', '/v1/ai/usage'))['items'] as List)
            .length -
        previousUsageRows;
    report['passed'] = report['usageRows'] == (real ? 2 : 4);
  } on BusinessFailure catch (e) {
    report['error'] = e.code;
    exitCode = 1;
  } on AiFailure catch (e) {
    report['error'] = e.code;
    exitCode = 1;
  } catch (_) {
    report['error'] = 'LOCAL_LIVE_VERIFICATION_FAILED';
    exitCode = 1;
  } finally {
    if (real && originalHash != null) {
      report['sourceDatabaseUnchanged'] =
          sha256.convert(await File(args[4]).readAsBytes()).toString() ==
          originalHash;
      if (report['sourceDatabaseUnchanged'] != true) {
        report['passed'] = false;
        exitCode = 1;
      }
    }
    AiCredentialManager(vault, root).delete(config);
    vault.delete(args[1]);
    try {
      await client?.stop();
    } catch (_) {
      /* Retain only this test directory if stop failed. */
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
    await for (final file in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (file is File &&
          latin1.decode(await file.readAsBytes()).contains(secret)) {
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
