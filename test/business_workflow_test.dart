import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_core.dart';
import 'package:fly/core/ai/ai_credentials.dart';
import 'package:fly/core/ai/ai_repository.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/business/business_tools.dart';
import 'package:fly/core/ai/workflows/business_fact_check.dart';
import 'package:fly/core/ai/workflows/workflow_types.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/credential_vault.dart';

import '../tool/support/business_fixture.dart';

class TestWorkflowVault implements CredentialVault {
  final values = <String, String>{};
  @override
  String? read(String key) => values[key];
  @override
  void write(String key, String value) {
    values[key] = value;
  }

  @override
  void delete(String key) {
    values.remove(key);
  }
}

Json sampleWorkflowOutput({
  String reply = 'Could you confirm the required specifications?',
}) => {
  'summary': '需求和付款尚需确认',
  'sections': [
    {'title': '待确认', 'kind': 'unknown', 'content': '采购数量、付款和交期未知'},
  ],
  'reply': reply,
  'actions': [
    {
      'title': '确认样品采购规格',
      'description': '询问客户的宽度和表面要求',
      'priority': 'high',
      'dueDate': null,
      'expectedOutcome': '取得明确规格',
      'completionCriteria': '记录已询问及客户反馈',
    },
  ],
  'experience': ['先核实规格可能减少无效报价，尚未验证'],
};

class TestWorkflowProvider implements AiProvider {
  final requests = <AiRequest>[];
  String? output;
  Completer<void>? barrier;
  @override
  Future<List<String>> models(
    AiProviderConfig c,
    String key,
    AiCancellation cancel,
  ) async => ['deepseek-flash'];
  @override
  Stream<AiEvent> generate(
    AiProviderConfig c,
    AiRequest request,
    String key,
    AiCancellation cancel,
  ) async* {
    requests.add(request);
    await barrier?.future;
    yield AiEvent(
      delta: output ?? jsonEncode(sampleWorkflowOutput()),
      usage: const AiUsage(input: 100, output: 150),
      finishReason: 'stop',
    );
  }
}

void main() {
  test('M4 real-call regression: historical orders cannot silently become a first order; comparisons follow calendar cycles', () {
    expect(
      checkBusinessHistory({
        'results': [
          {
            'tool': 'search_orders',
            'items': [
              {'status': '已完成'},
            ],
          },
        ],
      }, 'We can discuss standard terms for a first order.').single['code'],
      'RELATIONSHIP_HISTORY',
    );
    expect(
      checkBusinessHistory({
        'results': [
          {
            'tool': 'search_orders',
            'items': [
              {'status': '已取消'},
            ],
          },
        ],
      }, 'a first order'),
      isEmpty,
    );
    expect(
      workflowComparisonPeriod('weekly_review', '2026-11-23', '2026-11-26'),
      {'from': '2026-11-16', 'to': '2026-11-19'},
    );
    expect(
      workflowComparisonPeriod('monthly_review', '2026-03-01', '2026-03-31'),
      {'from': '2026-02-01', 'to': '2026-02-28'},
    );
    expect(
      workflowComparisonPeriod('monthly_review', '2026-03-01', '2026-03-15'),
      {'from': '2026-02-01', 'to': '2026-02-15'},
    );
  });
  late Directory root;
  late AppDatabase db;
  late AiCore core;
  late TestWorkflowProvider provider;
  const target = {
    'provider': 'deepseek',
    'baseUrl': 'https://api.deepseek.com',
  };
  setUp(() async {
    root = await Directory.systemTemp.createTemp('fly-stage05-workflow-');
    db = AppDatabase(NativeDatabase.memory());
    await db.ensureBuiltInData();
    await seedBusinessFixture(db, DateTime.now());
    provider = TestWorkflowProvider();
    core = AiCore(
      repository: AiRepository(db),
      credentials: AiCredentialManager(TestWorkflowVault(), root.path),
      root: root.path,
      provider: provider,
    );
    await core.initialize();
    await core.configureProvider(
      {
        ...target,
        'id': 'deepseek',
        'enabled': true,
        'model': 'deepseek-flash',
        'apiKey': 'synthetic-only',
      }..remove('provider'),
    );
    await core.configureBusiness({
      ...target,
      'permissions': businessPermissions.keys.toList(),
    });
  });
  tearDown(() async {
    provider.barrier?.complete();
    provider.barrier = null;
    await core.close();
    await db.close();
    await root.delete(recursive: true);
  });
  Future<Json> prepare([Json extra = const {}]) => core.workflows.prepare({
    ...target,
    'workflowType': 'customer_analysis',
    'question': '分析需求与下一步',
    'object': {'type': 'customer', 'id': 'demo-customer-a'},
    ...extra,
  });
  Future<Json> finish(Json p, {String? requestId}) async {
    final start = await core.workflows.start({
      'workflowPreview': p['workflowPreview'],
      'requestId': requestId ?? const Uuid().v4(),
      'confirmed': true,
      'confirmBudget': true,
    });
    for (var i = 0; i < 300; i++) {
      final job = await core.getJob(start['id'] as String);
      if (!['queued', 'running'].contains(job['status'])) return job;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    throw StateError('job did not finish');
  }

  test('M4 append-only customer analysis reuses unchanged history, saves bytes and invalidates deleted prior analysis', () async {
    final oldText = List.filled(150, '既有规格沟通未定。').join();
    await db.customStatement(
      "UPDATE customer_follow_ups SET content=? WHERE id='demo-followup'",
      [oldText],
    );
    final previous = await finish(await prepare());
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await db.customStatement(
      "INSERT INTO customer_follow_ups(id,customer_id,followed_up_at,content,next_action,created_at,updated_at) VALUES('new-followup','demo-customer-a',?,'New sample colour is requested.','Confirm colour',?,?)",
      [now, now, now],
    );
    final p = await prepare();
    expect(p['incremental']['newFollowups'], 1);
    expect(
      p['incremental']['afterBytes'],
      lessThan(p['incremental']['beforeBytes'] as int),
    );
    expect(
      jsonEncode(p['businessPreview']['preview']),
      isNot(contains(oldText)),
    );
    expect(
      jsonEncode(p['businessPreview']['preview']),
      contains('New sample colour'),
    );
    final next = await finish(p);
    expect(next['status'], 'succeeded');
    expect((await prepare())['cached']['id'], next['id']);
    await core.deleteAnalysis(previous['id'] as String);
    expect(await core.workflows.valid(next), false);
    await db.customStatement(
      "UPDATE customer_follow_ups SET content='Edited original source',version=version+1 WHERE id='demo-followup'",
    );
    expect((await prepare())['incremental'], isNull);
    expect(provider.requests, hasLength(2));
  });

  test(
    'M4 time-dependent plans recheck current time even without row edits',
    () async {
      final now = DateTime.now();
      await db.customStatement(
        "UPDATE tasks SET due_date=? WHERE id='demo-task-timed'",
        [now.add(const Duration(minutes: 30)).millisecondsSinceEpoch ~/ 1000],
      );
      final p = await core.workflows.prepare({
        ...target,
        'workflowType': 'daily_plan',
        'question': '规划今日工作',
      });
      final row = await finish(p);
      expect(await core.workflows.valid(row, asOf: now), true);
      expect(
        await core.workflows.valid(
          row,
          asOf: now.add(const Duration(minutes: 31)),
        ),
        false,
      );
    },
  );

  test('M4 dashboard opens only today plans and concurrent equivalent workflows do not charge twice', () async {
    final body = {
      ...target,
      'workflowType': 'daily_plan',
      'question': '规划今日工作',
    };
    final a = await core.workflows.prepare(body),
        b = await core.workflows.prepare(body);
    provider.barrier = Completer<void>();
    final id = const Uuid().v4();
    await core.workflows.start({
      'workflowPreview': a['workflowPreview'],
      'requestId': id,
      'confirmed': true,
      'confirmBudget': true,
    });
    await expectLater(
      core.workflows.start({
        'workflowPreview': b['workflowPreview'],
        'requestId': const Uuid().v4(),
        'confirmed': true,
        'confirmBudget': true,
      }),
      throwsA(
        isA<AiFailure>().having(
          (e) => e.code,
          'code',
          'WORKFLOW_ALREADY_RUNNING',
        ),
      ),
    );
    final waiting = await core.workflows.prepare(body);
    expect(waiting['active']['id'], id);
    expect(waiting['modelRequests'], 0);
    provider.barrier!.complete();
    provider.barrier = null;
    final row = await finish(a, requestId: id);
    final reused = await finish(b);
    expect(reused['id'], id);
    expect((await core.workflows.dashboard())['plans'], hasLength(1));
    final old = core.workflows.options(row);
    old['workflow']['controls']['from'] = '2020-01-01';
    old['workflow']['controls']['to'] = '2020-01-01';
    await core.repository.execute(
      'UPDATE ai_jobs SET options_json=? WHERE id=?',
      [jsonEncode(old), id],
    );
    expect((await core.workflows.dashboard())['plans'], isEmpty);
    expect(provider.requests, hasLength(1));
  });

  test('M4 customer scope is enforced even when memory is disabled', () async {
    await expectLater(
      prepare({
        'calls': [
          {
            'tool': 'get_customer_profile',
            'parameters': {'id': 'demo-customer-b'},
          },
        ],
      }),
      throwsA(isA<AiFailure>()),
    );
    expect(provider.requests, isEmpty);
  });

  test('M4 manual reply edits persist separately with versions and no extra provider call', () async {
    final row = await finish(await prepare({'workflowType': 'business_reply'}));
    final original = core.workflows.options(row)['workflow']['result']['reply'];
    final edit = {
      'commandId': const Uuid().v4(),
      'jobId': row['id'],
      'expectedVersion': 1,
      'action': 'reply',
      'text': 'Please confirm your preferred sample colour.',
      'confirmed': true,
    };
    await core.workflows.annotate(edit);
    await core.workflows.annotate(edit);
    var saved = (await core.repository.job(row['id'] as String))!;
    expect(
      core.workflows.options(saved)['workflow']['replyDraft']['text'],
      edit['text'],
    );
    expect(
      core.workflows.options(saved)['workflow']['result']['reply'],
      original,
    );
    await core.workflows.annotate({
      ...edit,
      'commandId': const Uuid().v4(),
      'expectedVersion': 2,
      'text': 'Thank you. Could you confirm the sample colour?',
    });
    saved = (await core.repository.job(row['id'] as String))!;
    expect(
      core.workflows.options(saved)['workflow']['replyDraftRevisions'],
      hasLength(1),
    );
    expect(saved['content'], row['content']);
    expect(provider.requests, hasLength(1));
  });

  test('M1 customer workflow persists one structured job, pending actions and reuses a valid result', () async {
    final p = await prepare();
    expect(provider.requests, isEmpty);
    expect(p['modelRequests'], 1);
    final job = await finish(p);
    expect(job['status'], 'succeeded');
    final meta =
        (jsonDecode(job['options_json'] as String) as Json)['workflow'];
    expect(meta['result']['reply'], contains('specifications'));
    expect(meta['actions'].single['state'], 'proposed');
    expect(meta['actions'].single['customerId'], 'demo-customer-a');
    expect((await core.business.service.query('tasks'))['items'], hasLength(4));
    final cached = await prepare();
    expect(cached['cached']['id'], job['id']);
    expect(cached['modelRequests'], 0);
    expect(provider.requests, hasLength(1));
    expect((await core.repository.usage()).single['cost'], isNull);
  });
  test(
    'M1 invalid JSON and forged action keys fail without writing tasks',
    () async {
      provider.output = jsonEncode(
        sampleWorkflowOutput()
          ..['actions'] = [
            {
              ...(sampleWorkflowOutput()['actions'] as List).single as Json,
              'customerId': 'demo-customer-b',
            },
          ],
      );
      final job = await finish(await prepare());
      expect(job['status'], 'failed');
      expect(job['error'], 'INVALID_WORKFLOW_OUTPUT');
      expect(
        (jsonDecode(job['options_json'] as String)
            as Json)['workflow']['actions'],
        isEmpty,
      );
      expect(
        (await core.business.service.query('tasks'))['items'],
        hasLength(4),
      );
    },
  );
  test(
    'M1 stale data and revoked grants invalidate preview and cached analysis',
    () async {
      final p = await prepare();
      await db.customStatement(
        "UPDATE customers SET company_name='changed',version=version+1 WHERE id='demo-customer-a'",
      );
      await expectLater(finish(p), throwsA(isA<AiFailure>()));
      expect(provider.requests, isEmpty);
      final job = await finish(await prepare());
      await core.configureBusiness({
        ...target,
        'permissions': ['customers'],
      });
      expect(await core.workflows.valid(job), false);
      await expectLater(prepare(), throwsA(isA<AiFailure>()));
    },
  );
  test('M1 reply-only schema and facts/language checks flag concrete risks without claiming correctness', () {
    expect(
      () => validateWorkflowOutput('{"summary":"x"}', replyOnly: false),
      throwsA(isA<AiFailure>()),
    );
    expect(
      checkBusinessFacts(
        '十五美元，100厘米',
        'USD 15, 1m',
        'English',
        translation: true,
      ).where((i) => i['code'] == 'NUMBERS_CHANGED'),
      isEmpty,
    );
    expect(
      checkBusinessFacts(
        'USD 15',
        'USD 50',
        'English',
        translation: true,
      ).first['code'],
      'NUMBERS_CHANGED',
    );
    expect(
      checkBusinessFacts(
        '付款未知',
        'Payment received. We will deliver tomorrow. 中文内部分析',
        'English',
      ).map((i) => i['code']),
      containsAll(['COMMERCIAL_COMMITMENT', 'TARGET_LANGUAGE']),
    );
    expect(
      checkBusinessFacts(
        '回复',
        'Hello, please confirm your requirements for our products.',
        'Spanish',
      ).map((i) => i['code']),
      contains('TARGET_LANGUAGE'),
    );
  });
  test(
    'M1 same request id replays one job; a different preview cannot reuse it',
    () async {
      final p = await prepare(), id = const Uuid().v4();
      final first = await finish(p, requestId: id);
      final again = await finish(p, requestId: id);
      expect(again['id'], first['id']);
      expect(provider.requests, hasLength(1));
      await expectLater(
        finish(await prepare(), requestId: id),
        throwsA(isA<AiFailure>()),
      );
    },
  );

  test(
    'M2 dashboard is a bounded local query and does not invoke providers',
    () async {
      final board = await core.workflows.dashboard();
      expect(board['modelRequests'], 0);
      expect(board['today']['total'], greaterThanOrEqualTo(1));
      expect(board['overdue']['total'], greaterThanOrEqualTo(1));
      expect(board['customers'].first['reasons'], contains('约定跟进已到期'));
      expect(provider.requests, isEmpty);
    },
  );

  test('M2 explicit write permission and approval create exactly one edited real task across retries and core restart', () async {
    final row = await finish(await prepare());
    final workflow = core.workflows.options(row)['workflow'] as Json;
    final action = (workflow['actions'] as List).single as Json;
    final base = <String, dynamic>{
      'jobId': row['id'],
      'actionId': action['id'],
      'expectedVersion': 1,
    };
    final preview = await core.workflows.actions.preview({
      ...base,
      'draft': {...action['draft'] as Json, 'title': '人工修改的规格确认任务'},
    });
    expect(preview['writesEnabled'], false);
    await expectLater(
      core.workflows.actions.mutate({
        ...base,
        'operation': 'execute',
        'commandId': const Uuid().v4(),
        'approvalPreview': preview['approvalPreview'],
        'confirmed': true,
      }),
      throwsA(isA<AiFailure>()),
    );
    await core.workflows.actions.configure({'taskWritesEnabled': true});
    final approved = await core.workflows.actions.preview({
      ...base,
      'draft': {...action['draft'] as Json, 'title': '人工修改的规格确认任务'},
    });
    final command = {
      ...base,
      'operation': 'execute',
      'commandId': const Uuid().v4(),
      'approvalPreview': approved['approvalPreview'],
      'confirmed': true,
    };
    final result = await core.workflows.actions.mutate(command);
    final again = await core.workflows.actions.mutate(command);
    expect(again['taskId'], result['taskId']);
    expect(
      (await core.business.service.task(result['taskId'] as String))!['title'],
      '人工修改的规格确认任务',
    );
    expect((await core.business.service.query('tasks'))['items'], hasLength(5));
    final credentials = core.credentials;
    await core.close();
    core = AiCore(
      repository: AiRepository(db),
      credentials: credentials,
      root: root.path,
      provider: provider,
    );
    await core.initialize();
    final replay = await core.workflows.actions.mutate({
      ...command,
      'commandId': const Uuid().v4(),
    });
    expect(replay['taskId'], result['taskId']);
    expect((await core.business.service.query('tasks'))['items'], hasLength(5));
    final detail = await core.workflows.actions.detail(row['id'] as String);
    expect(detail['linkedTasks'][action['id']]['title'], '人工修改的规格确认任务');
    expect(provider.requests, hasLength(1));
  });

  test('M2 rejects model self-approval, deleted customer, source changes and user rejection', () async {
    final row = await finish(await prepare());
    final action =
        ((core.workflows.options(row)['workflow'] as Json)['actions'] as List)
                .single
            as Json;
    final base = {
      'jobId': row['id'],
      'actionId': action['id'],
      'expectedVersion': 1,
    };
    await expectLater(
      core.workflows.actions.mutate({
        ...base,
        'operation': 'execute',
        'commandId': const Uuid().v4(),
        'confirmed': false,
      }),
      throwsA(isA<AiFailure>()),
    );
    await expectLater(
      core.workflows.actions.preview({
        ...base,
        'draft': {...action['draft'] as Json, 'customerId': 'demo-customer-b'},
      }),
      throwsA(isA<AiFailure>()),
    );
    await core.workflows.actions.configure({'taskWritesEnabled': true});
    final approval = await core.workflows.actions.preview(base);
    await db.customStatement(
      "UPDATE customers SET deleted_at=1,version=version+1 WHERE id='demo-customer-a'",
    );
    await expectLater(
      core.workflows.actions.mutate({
        ...base,
        'operation': 'execute',
        'commandId': const Uuid().v4(),
        'confirmed': true,
        'approvalPreview': approval['approvalPreview'],
      }),
      throwsA(isA<AiFailure>()),
    );
    await core.workflows.actions.mutate({
      ...base,
      'operation': 'reject',
      'commandId': const Uuid().v4(),
      'confirmed': true,
    });
    expect((await core.business.service.query('tasks'))['items'], hasLength(4));
  });

  test('M2 local validation, expiry and permissions are checked again after human approval preview', () async {
    final row = await finish(await prepare());
    final action =
        ((core.workflows.options(row)['workflow'] as Json)['actions'] as List)
                .single
            as Json;
    final base = {
      'jobId': row['id'],
      'actionId': action['id'],
      'expectedVersion': 1,
    };
    await core.workflows.actions.configure({'taskWritesEnabled': true});
    final p = await core.workflows.actions.preview(base);
    await core.configureBusiness({
      ...target,
      'permissions': ['customers'],
    });
    await expectLater(
      core.workflows.actions.mutate({
        ...base,
        'operation': 'execute',
        'commandId': const Uuid().v4(),
        'approvalPreview': p['approvalPreview'],
        'confirmed': true,
      }),
      throwsA(isA<AiFailure>()),
    );
    expect((await core.business.service.query('tasks'))['items'], hasLength(4));
    final opts = core.workflows.options(row);
    opts['workflow']['expiresAt'] = '2020-01-01T00:00:00Z';
    await core.repository.execute(
      'UPDATE ai_jobs SET options_json=? WHERE id=?',
      [jsonEncode(opts), row['id']],
    );
    await expectLater(
      core.workflows.actions.preview(base),
      throwsA(isA<AiFailure>()),
    );
  });

  test(
    'M3 review periods use calendar boundaries and explicit inclusive dates',
    () {
      expect(workflowPeriod('lastMonth', DateTime(2026, 3, 1)), {
        'from': '2026-02-01',
        'to': '2026-02-28',
      });
      expect(workflowPeriod('lastMonth', DateTime(2024, 3, 1)), {
        'from': '2024-02-01',
        'to': '2024-02-29',
      });
      expect(workflowPeriod('lastWeek', DateTime(2026, 11, 2)), {
        'from': '2026-10-26',
        'to': '2026-11-01',
      });
      expect(workflowPeriod('30days', DateTime(2026, 11, 26)), {
        'from': '2026-10-28',
        'to': '2026-11-26',
      });
    },
  );

  test('M3 real task execution feedback becomes proposed source-bound experience, never automatic success', () async {
    final row = await finish(await prepare());
    final action =
        (core.workflows.options(row)['workflow']['actions'] as List).single
            as Json;
    await core.workflows.actions.configure({'taskWritesEnabled': true});
    final base = {'jobId': row['id'], 'actionId': action['id']};
    final p = await core.workflows.actions.preview({
      ...base,
      'expectedVersion': 1,
    });
    final task = await core.workflows.actions.mutate({
      ...base,
      'expectedVersion': 1,
      'commandId': const Uuid().v4(),
      'operation': 'execute',
      'approvalPreview': p['approvalPreview'],
      'confirmed': true,
    });
    await core.business.service.tasks.setCompleted(
      task['taskId'] as String,
      completed: true,
    );
    await core.workflows.actions.mutate({
      ...base,
      'expectedVersion': 2,
      'commandId': const Uuid().v4(),
      'operation': 'feedback',
      'feedback': '已发出问题，客户还未回复；效果未验证',
      'confirmed': true,
    });
    final candidate = await core.workflows.actions.mutate({
      ...base,
      'expectedVersion': 3,
      'commandId': const Uuid().v4(),
      'operation': 'experience',
      'experience': '先核实规格可能减少往返；仍需更多实际客户反馈验证',
      'confirmed': true,
    });
    final memory = await core.memory.item(candidate['memoryId'] as String);
    expect(memory['confirmation'], 'proposed');
    expect(memory['knowledge_type'], 'suggestion');
    expect(memory['origin']['notVerifiedOutcome'], true);
    expect(await core.memory.sources(memory['id'] as String), hasLength(2));
    expect(
      await core.memory.safeGlobalSources(memory, expressionOnly: false),
      false,
    );
    expect(provider.requests, hasLength(1));
  });

  test('M3 AI review annotations preserve original review cards and proposal experience requires valid sources', () async {
    final before = await core.repository.rows(
      'SELECT * FROM daily_reviews ORDER BY day_key',
    );
    final row = await finish(
      await prepare({'workflowType': 'weekly_review', 'object': null}),
    );
    final command = {
      'commandId': const Uuid().v4(),
      'jobId': row['id'],
      'expectedVersion': 1,
      'action': 'review',
      'text': '本周已完成样品资料整理，销售结果仍未知',
      'confirmed': true,
    };
    await core.workflows.annotate(command);
    expect((await core.workflows.annotate(command))['saved'], true);
    expect(
      await core.repository.rows(
        'SELECT * FROM daily_reviews ORDER BY day_key',
      ),
      before,
    );
    final experience = await core.workflows.annotate({
      'commandId': const Uuid().v4(),
      'jobId': row['id'],
      'expectedVersion': 2,
      'action': 'experience',
      'text': '本周的改进建议仍待后续验证',
      'confirmed': true,
    });
    expect(
      (await core.memory.item(
        experience['memoryId'] as String,
      ))['confirmation'],
      'proposed',
    );
    expect(provider.requests, hasLength(1));
  });

  test('M4 glossary CRUD reuses enterprise memory, is idempotent and only selected terms leave the device', () async {
    final body = {
      'commandId': const Uuid().v4(),
      'action': 'create',
      'confirmed': true,
      'term': {
        'zh': '样品',
        'en': 'Sample',
        'other': 'Muestra',
        'language': 'Spanish',
        'product': '人工产品说明',
        'industry': 'Panels',
        'notes': '只作人工术语',
        'mandatory': true,
      },
    };
    final added = await core.glossary.mutate(body);
    expect((await core.glossary.mutate(body))['id'], added['id']);
    expect((await core.glossary.list({}))['items'], hasLength(1));
    final without = await core.workflows.prepare({
      ...target,
      'workflowType': 'business_translation',
      'question': '请确认样品',
      'language': 'English',
    });
    expect(without['preferencesPreview'], isNull);
    await core.configureBusiness({
      ...target,
      'permissions': ['memory'],
    });
    final withTerm = await core.workflows.prepare({
      ...target,
      'workflowType': 'business_translation',
      'question': '请确认样品',
      'language': 'English',
      'useMemory': true,
    });
    expect(
      withTerm['preferencesPreview']['memories'].single['id'],
      added['id'],
    );
    provider.output = jsonEncode({
      'summary': '',
      'sections': [],
      'reply': 'Please confirm the Sample.',
      'actions': [],
      'experience': [],
    });
    final job = await finish(withTerm);
    expect(job['status'], 'succeeded');
    expect(jsonEncode(provider.requests.single.messages), contains('Sample'));
    expect(
      jsonEncode(provider.requests.single.messages),
      isNot(contains('Demo Doors')),
    );
    await core.glossary.mutate({
      'commandId': const Uuid().v4(),
      'action': 'edit',
      'id': added['id'],
      'expectedVersion': 1,
      'confirmed': true,
      'term': {...body['term'] as Json, 'en': 'Sample Panel'},
    });
    expect(await core.workflows.valid(job), false);
    await core.glossary.mutate({
      'commandId': const Uuid().v4(),
      'action': 'delete',
      'id': added['id'],
      'expectedVersion': 2,
      'confirmed': true,
    });
    expect((await core.glossary.list({}))['items'], isEmpty);
    expect(
      checkGlossaryTerms('样品', 'product', 'English', [
        {
          'content': jsonEncode({
            ...body['term'] as Json,
            'format': 'fly.term.v1',
          }),
        },
      ]).single['code'],
      'GLOSSARY_TERM',
    );
  });

  test('M4 no matching product blocks paid generation and reports no fabricated result', () async {
    final p = await core.workflows.prepare({
      ...target,
      'workflowType': 'product_matching',
      'question': '匹配采购需求',
      'productQuery': 'does-not-exist',
    });
    expect(p['noProducts'], true);
    expect(p['modelRequests'], 0);
    await expectLater(finish(p), throwsA(isA<AiFailure>()));
    expect(provider.requests, isEmpty);
  });

  test('M4 reply-only forbids internal analysis and Spanish output remains separate from commercial warnings', () async {
    expect(
      () => validateWorkflowOutput(
        jsonEncode(sampleWorkflowOutput()),
        replyOnly: true,
      ),
      throwsA(isA<AiFailure>()),
    );
    provider.output = jsonEncode({
      'summary': '',
      'sections': [],
      'reply': 'Hola, ¿podría confirmar las especificaciones de la muestra?',
      'actions': [],
      'experience': [],
    });
    final p = await core.workflows.prepare({
      ...target,
      'workflowType': 'business_translation',
      'question': '您好，可以确认样品规格吗？',
      'language': 'Spanish',
      'replyOnly': true,
    });
    final row = await finish(p);
    expect(row['status'], 'succeeded');
    expect(core.workflows.options(row)['workflow']['checks'], isEmpty);
    expect(provider.requests.single.systemPrompt, contains('Reply-only mode'));
    expect(
      provider.requests.single.messages.last['content'],
      contains('Spanish'),
    );
    await core.configureProvider({
      'id': 'deepseek',
      'baseUrl': target['baseUrl'],
      'enabled': false,
    });
    expect(
      (await core.business.service.query('customers'))['items'],
      isNotEmpty,
    );
    expect((await core.business.service.query('tasks'))['items'], hasLength(4));
  });

  test('M2 accepting plan tasks rebases only its own changes', () async {
    final output = sampleWorkflowOutput();
    final first = (output['actions'] as List).single as Json;
    output['actions'] = [
      first,
      {...first, 'title': '整理供应规格表'},
    ];
    provider.output = jsonEncode(output);
    final row = await finish(
      await prepare({'workflowType': 'task_breakdown', 'object': null}),
    );
    await core.workflows.actions.configure({'taskWritesEnabled': true});
    final actions = (core.workflows.options(row)['workflow']['actions'] as List)
        .cast<Json>();
    Future<void> execute(Json action) async {
      final base = {
        'jobId': row['id'],
        'actionId': action['id'],
        'expectedVersion': 1,
      };
      final p = await core.workflows.actions.preview(base);
      await core.workflows.actions.mutate({
        ...base,
        'commandId': const Uuid().v4(),
        'operation': 'execute',
        'approvalPreview': p['approvalPreview'],
        'confirmed': true,
      });
    }

    await execute(actions.first);
    final after = (await core.repository.job(row['id'] as String))!;
    expect(await core.workflows.valid(after), false);
    expect(await core.workflows.valid(after, forAction: true), true);
    await execute(actions.last);
    expect((await core.business.service.query('tasks'))['items'], hasLength(6));
    await db.customStatement(
      "UPDATE tasks SET title='unrelated edit',version=version+1 WHERE id='demo-task-today'",
    );
    expect(
      await core.workflows.valid(
        (await core.repository.job(row['id'] as String))!,
        forAction: true,
      ),
      false,
    );
  });

  test('M2 task failure rolls back creation and retains a safe idempotent failure receipt', () async {
    final row = await finish(await prepare());
    final action =
        (core.workflows.options(row)['workflow']['actions'] as List).single
            as Json;
    await core.workflows.actions.configure({'taskWritesEnabled': true});
    final base = {
      'jobId': row['id'],
      'actionId': action['id'],
      'expectedVersion': 1,
    };
    final p = await core.workflows.actions.preview(base);
    await db.customStatement(
      "UPDATE task_lists SET deleted_at=1 WHERE id='inbox'",
    );
    final command = {
      ...base,
      'commandId': const Uuid().v4(),
      'operation': 'execute',
      'approvalPreview': p['approvalPreview'],
      'confirmed': true,
    };
    final result = await core.workflows.actions.mutate(command);
    expect(result['state'], 'failed');
    expect(result['error'], 'list_not_found');
    expect((await core.workflows.actions.mutate(command))['state'], 'failed');
    expect((await core.business.service.query('tasks'))['items'], hasLength(4));
    final saved = core.workflows
        .options(
          (await core.repository.job(row['id'] as String))!,
        )['workflow']['actions']
        .single;
    expect(saved['state'], 'failed');
    expect(saved['taskId'], isNull);
  });
}
