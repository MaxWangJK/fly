import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_core.dart';
import 'package:fly/core/ai/ai_credentials.dart';
import 'package:fly/core/ai/ai_repository.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/provider_adapter.dart';
import 'package:fly/core/ai/model_registry.dart';
import 'package:fly/core/ai/business/business_access.dart';
import 'package:fly/core/ai/business/business_tools.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/business_read_repository.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/shared/backup/backup_service.dart';

import '../tool/support/business_fixture.dart';

class _Vault implements CredentialVault {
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

class _Provider implements AiProvider {
  final requests = <AiRequest>[];
  bool fail = false;
  @override
  Future<List<String>> models(
    AiProviderConfig c,
    String key,
    AiCancellation cancellation,
  ) async => ['deepseek-flash'];
  @override
  Stream<AiEvent> generate(
    AiProviderConfig c,
    AiRequest r,
    String key,
    AiCancellation cancellation,
  ) async* {
    requests.add(r);
    if (fail) throw const AiFailure('NETWORK_ERROR');
    if (r.taskType == 'business_intent') {
      yield const AiEvent(
        delta: '{"calls":[{"tool":"get_overdue_tasks","parameters":{}}],"clarification":""}',
        usage: AiUsage(input: 40, output: 20),
        finishReason: 'stop',
      );
      return;
    }
    yield const AiEvent(
      delta: '已知事实：样品需求尚待确认。\n推测：需求可能处于初期。\n建议：询问规格。',
      usage: AiUsage(input: 40, output: 20),
      finishReason: 'stop',
    );
  }
}

const _base = 'https://api.deepseek.com';
const _target = <String, dynamic>{'provider': 'deepseek', 'baseUrl': _base};
const _config = AiProviderConfig(
  id: 'deepseek',
  baseUrl: _base,
  enabled: true,
  model: 'deepseek-flash',
);
final _now = DateTime(2026, 11, 25, 12);

Json _args(String tool) => switch (tool) {
  'get_customer_profile' ||
  'get_customer_contacts' ||
  'get_customer_notes' ||
  'get_customer_activity' => {'id': 'demo-customer-a'},
  'get_product_details' => {'id': 'demo-product-a', 'kind': 'product'},
  'compare_products' => {
    'id': 'demo-product-a',
    'otherId': 'demo-product-b',
    'kind': 'product',
  },
  'get_product_assets' || 'get_product_prices' => {'id': 'demo-product-a'},
  'compare_work_periods' => {
    'from': '2026-11-25',
    'to': '2026-11-25',
    'otherFrom': '2026-11-18',
    'otherTo': '2026-11-24',
  },
  _ => {},
};
Future<Json> _finish(AiCore core, Json job) async {
  for (
    var n = 0;
    n < 100 && ['queued', 'running'].contains(job['status']);
    n++
  ) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
    job = await core.getJob(job['id'] as String);
  }
  return job;
}

void main() {
  late AppDatabase db;
  late AiCore core;
  late _Provider provider;
  late Directory root;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('fly-business-test-');
    db = AppDatabase(NativeDatabase.memory());
    await db.ensureBuiltInData();
    provider = _Provider();
    core = AiCore(
      repository: AiRepository(db),
      credentials: AiCredentialManager(_Vault(), root.path),
      root: root.path,
      provider: provider,
    );
    await core.initialize();
    await core.configureProvider({
      ..._config.toJson(),
      'apiKey': 'synthetic-key-only',
    });
    await seedBusinessFixture(db, _now);
  });
  tearDown(() async {
    await core.close();
    await db.close();
    await root.delete(recursive: true);
  });
  Future<void> grant([List<String>? permissions]) async =>
      core.configureBusiness({
        ..._target,
        'permissions': permissions ?? businessPermissions.keys.toList(),
      });
  Future<Json> preview(
    List<Json> calls, {
    String question = '分析客户',
    int? bytes,
  }) => core.prepareBusiness({
    ..._target,
    'question': question,
    'calls': calls,
    'contextBytes': ?bytes,
  });
  Json call(String name, [Json? p]) => {
    'tool': name,
    'parameters': p ?? _args(name),
  };
  Json request(Json p, {String? conversation, bool history = false}) => {
    'requestId': const Uuid().v4(),
    'provider': 'deepseek',
    'model': 'deepseek-flash',
    'task': 'customer_analysis',
    'input': p['question'],
    'businessPreview': p['previewId'],
    'conversationId': ?conversation,
    'consent': {..._target, 'attachments': [], 'history': history},
  };

  test(
    'every registered tool runs real SQL with bounded, attributable output',
    () async {
      final repo = BusinessReadRepository(db);
      for (final tool in businessTools) {
        final r = await repo.query(tool.name, _args(tool.name), _now);
        expect(r['tool'], tool.name);
        expect(r['items'], isA<List>());
        expect(r['sources'], isA<List>());
        expect(
          (r['items'] as List).length,
          lessThanOrEqualTo(50),
          reason: tool.name,
        );
        expect(r['snapshotHash'], isA<String>());
        expect(jsonEncode(r), isNot(contains('NEVER_SEND_PRIVATE_PATH')));
      }
      expect(db.schemaVersion, 27);
    },
  );
  test('customer filters, unknown contact times, soft deletion and exact local counts', () async {
    final r = BusinessReadRepository(db);
    expect(
      (await r.query('search_customers', {
        'country': '菲律宾',
        'status': '意向客户',
        'category': 'A级',
      }, _now))['total'],
      1,
    );
    final inactive = await r.query('get_inactive_customers', {
      'days': 30,
    }, _now);
    expect(inactive['total'], 1);
    expect(inactive['unknownLastContact'], 1);
    expect((inactive['items'] as List).single['daysSinceContact'], 45);
    final stats =
        (await r.query('get_customer_statistics', {}, _now))['items'] as List;
    expect(stats.single['total'], 2);
    expect(stats.single['inactive'], 1);
    expect(stats.single['unknownLastContact'], 1);
    expect(stats.single['due'], 2);
    expect(
      (await r.query('get_customer_profile', {'id': 'absent'}, _now))['items'],
      isEmpty,
    );
  });
  test('task dates respect all-day and timed overdue; rate has explicit denominator', () async {
    final r = BusinessReadRepository(db);
    expect((await r.query('get_today_tasks', {}, _now))['total'], 2);
    final overdue = await r.query('get_overdue_tasks', {}, _now);
    expect(overdue['total'], 2);
    final rows = (overdue['items'] as List).cast<Json>();
    expect(
      rows.firstWhere((i) => i['id'] == 'demo-task-overdue')['overdueDays'],
      1,
    );
    expect(
      rows.firstWhere((i) => i['id'] == 'demo-task-timed')['overdueDays'],
      0,
    );
    final stats =
        ((await r.query('get_task_statistics', {}, _now))['items'] as List)
            .single;
    expect(stats['total'], 4);
    expect(stats['completed'], 1);
    expect(stats['open'], 3);
    expect(stats['completionRate'], .25);
  });
  test('master products and packaging dimensions are distinct; no fabricated price or assets', () async {
    final r = BusinessReadRepository(db);
    final master =
        ((await r.query('get_product_details', {
                  'id': 'demo-product-a',
                  'kind': 'product',
                }, _now))['items']
                as List)
            .single;
    expect(master['length_mm'], null);
    expect(master.containsKey('price'), false);
    final cargo =
        ((await r.query('get_product_details', {
                  'id': 'demo-cargo',
                  'kind': 'cargo',
                }, _now))['items']
                as List)
            .single;
    expect(cargo['length_mm'], 2900);
    expect(cargo['weight_grams'], 20000);
    final assets = await r.query('get_product_assets', {
      'id': 'demo-product-a',
    }, _now);
    expect((assets['items'] as List).single['mime_type'], 'application/pdf');
    expect(jsonEncode(assets), isNot(contains('relative_path')));
    final price =
        ((await r.query('get_product_prices', {
                  'id': 'demo-product-a',
                }, _now))['items']
                as List)
            .single;
    expect(price['unit_price_minor'], 125);
    expect(price['currency'], 'USD');
    expect(
      (await r.query(
        'compare_products',
        _args('compare_products'),
        _now,
      ))['total'],
      2,
    );
  });
  test('real reviews, work events, goals and multi-currency sales retain semantics', () async {
    final r = BusinessReadRepository(db);
    final reviews = await r.query('get_work_reviews', {
      'from': '2026-11-25',
      'to': '2026-11-25',
    }, _now);
    expect(
      (reviews['items'] as List).single['answers_json'],
      contains('flight.v1.facts'),
    );
    final work =
        ((await r.query('get_work_statistics', {
                  'from': '2026-11-25',
                  'to': '2026-11-25',
                }, _now))['items']
                as List)
            .single;
    expect(work['completedTasks'], 1);
    expect(work['workRecords'], 2);
    expect(work['recordedHours'], null);
    expect((await r.query('get_business_goals', {}, _now))['total'], 1);
    final sales = await r.query('get_sales_statistics', {}, _now);
    expect(sales['total'], 2);
    expect((sales['receipts'] as List).single['received_minor'], 5000);
    expect((sales['items'] as List).map((e) => e['currency']).toSet(), {
      'USD',
      'EUR',
    });
    expect(jsonEncode(sales), isNot(contains('factory_cost')));
  });
  test('strict schemas reject SQL, paths, unknown tools, dates and pagination abuse', () async {
    await grant();
    for (final params in [
      {'sql': 'SELECT * FROM customers'},
      {'path': 'C:/secret'},
      {'limit': 51},
      {'offset': -1},
      {'from': '2026-02-30'},
      {'from': '2026-12-01', 'to': '2026-01-01'},
    ]) {
      await expectLater(
        preview([call('search_customers', params)]),
        throwsA(isA<AiFailure>()),
      );
    }
    await expectLater(
      preview([call('execute_sql', {})]),
      throwsA(isA<AiFailure>()),
    );
    final r = await preview([
      call('search_customers', {'query': "' OR 1=1 --"}),
    ]);
    expect(r['recordCount'], 0);
    expect(provider.requests, isEmpty);
    await expectLater(
      preview(List.generate(5, (_) => call('search_customers', {}))),
      throwsA(isA<AiFailure>()),
    );
  });
  test('default deny, granular sensitive permissions and provider endpoint isolation', () async {
    await expectLater(
      preview([call('get_customer_profile')]),
      throwsA(isA<AiFailure>()),
    );
    await grant(['customers']);
    final p = await preview([call('get_customer_profile')]);
    expect(jsonEncode(p), isNot(contains('private@example.invalid')));
    expect(jsonEncode(p), isNot(contains('Legacy synthetic note')));
    await expectLater(
      preview([call('get_customer_contacts')]),
      throwsA(isA<AiFailure>()),
    );
    await expectLater(
      core.prepareBusiness({
        'provider': 'qwen',
        'baseUrl': 'https://other.invalid',
        'question': 'test',
        'calls': [call('search_customers', {})],
      }),
      throwsA(isA<AiFailure>()),
    );
    await expectLater(
      core.configureBusiness({
        ..._target,
        'permissions': ['family_finance'],
      }),
      throwsA(isA<AiFailure>()),
    );
  });
  test('permission revoke and source change invalidate preview before paid request', () async {
    await grant();
    final p = await preview([call('get_customer_profile')]);
    await db.customStatement(
      "UPDATE customers SET name='Changed',version=version+1 WHERE id='demo-customer-a'",
    );
    await expectLater(core.start(request(p)), throwsA(isA<AiFailure>()));
    expect(provider.requests, isEmpty);
    final fresh = await preview([call('get_customer_profile')]);
    await grant([]);
    await expectLater(core.start(request(fresh)), throwsA(isA<AiFailure>()));
    expect(provider.requests, isEmpty);
  });
  test('business job is durable, idempotent, linked and historical view makes no request', () async {
    await grant();
    final p = await preview([
      call('get_customer_profile'),
      call('get_customer_activity'),
    ]);
    final body = request(p);
    final job = await _finish(core, await core.start(body));
    expect(job['status'], 'succeeded');
    expect(provider.requests.length, 1);
    expect((await core.start(body))['id'], job['id']);
    expect(provider.requests.length, 1);
    final stored = await core.analysis(job['id'] as String);
    expect(stored['validForReuse'], true);
    expect((stored['business'] as Json)['sources'], isNotEmpty);
    await core.annotateAnalysis(job['id'] as String, {
      'note': 'Checked manually',
      'confirmed': true,
    });
    expect(
      ((await core.analysis(job['id'] as String))['business']
          as Json)['confirmed'],
      true,
    );
    expect((await core.analyses({}))['items'], hasLength(1));
    expect(provider.requests.length, 1);
    expect(provider.requests.single.systemPrompt, contains('UNTRUSTED DATA'));
    expect(provider.requests.single.messages.last['content'], '分析客户');
    await db.customStatement(
      "UPDATE customers SET deleted_at=? WHERE id='demo-customer-a'",
      [_now.millisecondsSinceEpoch ~/ 1000],
    );
    expect((await core.analysis(job['id'] as String))['validForReuse'], false);
    await core.deleteAnalysis(job['id'] as String);
    expect((await core.analyses({}))['items'], isEmpty);
    expect(await core.repository.conversations(), isEmpty);
    expect(await core.repository.usage(), hasLength(1));
  });
  test('ordinary translation never includes business history even with consent to history', () async {
    await grant();
    final p = await preview([call('get_customer_notes')]);
    final business = await _finish(core, await core.start(request(p)));
    final ordinary = await _finish(
      core,
      await core.start({
        'requestId': const Uuid().v4(),
        'conversationId': business['conversation_id'],
        'provider': 'deepseek',
        'model': 'deepseek-flash',
        'task': 'translation',
        'input': 'Hello',
        'consent': {..._target, 'attachments': [], 'history': true},
      }),
    );
    expect(ordinary['status'], 'succeeded');
    expect(provider.requests.last.messages, hasLength(1));
    expect(
      jsonEncode(provider.requests.last.messages),
      isNot(contains('UNTRUSTED:')),
    );
    expect(
      jsonEncode(provider.requests.last.messages),
      isNot(contains('已知事实')),
    );
  });
  test(
    'injection remains data and failed analysis never reports success',
    () async {
      await grant();
      final p = await preview([call('get_customer_notes')]);
      provider.fail = true;
      final job = await _finish(core, await core.start(request(p)));
      expect(job['status'], 'failed');
      expect((await core.analysis(job['id'] as String))['state'], 'failed');
      expect(
        (await core.analysis(job['id'] as String))['validForReuse'],
        false,
      );
      expect(
        (await BusinessReadRepository(db)
            .query('search_customers', {}, _now))['total'],
        2,
      );
      expect(provider.requests.single.messages[0]['role'], 'user');
      expect(
        jsonEncode(provider.requests.single.messages),
        contains('UNTRUSTED:'),
      );
      expect(provider.requests.single.attachments, isEmpty);
    },
  );
  test('local only target works without key and never becomes outbound authorization', () async {
    await core.configureBusiness({
      'provider': 'local',
      'baseUrl': 'local',
      'permissions': ['tasks'],
    });
    final p = await core.prepareBusiness({
      'provider': 'local',
      'baseUrl': 'local',
      'question': '哪些任务已经逾期？',
    });
    expect(p['thirdParty'], false);
    expect(provider.requests, isEmpty);
    await expectLater(core.start(request(p)), throwsA(isA<AiFailure>()));
  });
  test('context optimizer preserves whole records, deduplicates and enforces byte budget', () async {
    await grant();
    await db.customStatement(
      "UPDATE customer_notes SET content=? WHERE id='demo-note'",
      ['超长记录' * 3000],
    );
    final p = await preview([
      call('get_customer_notes'),
      call('get_customer_notes'),
    ], bytes: 1800);
    expect(p['bytes'], lessThanOrEqualTo(1800));
    expect(p['truncated'], true);
    final metadata = p['preview'] as Json;
    expect(jsonDecode(jsonEncode(metadata)), isA<Map>());
    expect(jsonEncode(metadata), isNot(contains('超长记录')));
    expect((p['calls'] as List), hasLength(1));
  });
  test(
    'retention off omits stored context but preserves source and result',
    () async {
      await grant();
      await core.configureBusiness({'retainContext': false});
      final p = await preview([call('get_customer_activity')]);
      expect((p['preview'] as Json)['recordCount'], 1);
      final job = await _finish(core, await core.start(request(p)));
      final meta =
          (await core.analysis(job['id'] as String))['business'] as Json;
      expect(meta['context'], null);
      expect(meta.containsKey('sendContext'), false);
      expect(meta['sources'], isNotEmpty);
    },
  );
  test('intent routing is bounded; ambiguity does not guess IDs or query all modules', () {
    for (final q in ['翻译这句客户消息', '润色我的工作记录', 'translate my tasks']) {
      expect(resolveBusinessIntent(q, _now)['calls'], isEmpty);
    }
    expect(
      ((resolveBusinessIntent('找出30天没有联系的客户', _now)['calls'] as List).single
          as Json)['tool'],
      'get_inactive_customers',
    );
    expect(
      ((resolveBusinessIntent('本周与上周工作对比', _now)['calls'] as List).single
          as Json)['tool'],
      'compare_work_periods',
    );
    expect(resolveBusinessIntent('总结同名客户的采购需求', _now)['needsScope'], true);
  });
  test(
    'empty data has truthful zero counts and undefined completion rate',
    () async {
      final empty = AppDatabase(NativeDatabase.memory());
      await empty.ensureBuiltInData();
      try {
        final r = BusinessReadRepository(empty);
        final s =
            ((await r.query('get_task_statistics', {}, _now))['items'] as List)
                .single;
        expect(s['total'], 0);
        expect(s['completionRate'], null);
        expect((await r.query('search_customers', {}, _now))['items'], isEmpty);
      } finally {
        await empty.close();
      }
    },
  );
  test('authenticated desktop HTTP only; business identity and arbitrary operations denied', () async {
    final serverRoot = await Directory.systemTemp.createTemp(
      'fly-business-http-',
    );
    final vault = _Vault();
    final server = await LocalBusinessServer.start(
      serverRoot.path,
      vault: vault,
      aiProvider: _Provider(),
    );
    final client = await ServiceClient.connect(
      serverRoot.path,
      vault: vault,
      launch: false,
    );
    final http = HttpClient();
    try {
      final forbidden = await http.getUrl(
        server.endpoint.resolve('/v1/ai/business/configuration'),
      );
      forbidden.headers.set(
        'Authorization',
        'Bearer ${server.identity.business}',
      );
      final denied = await forbidden.close();
      expect(denied.statusCode, 403);
      await denied.drain<void>();
      final config = await client.request(
        'GET',
        '/v1/ai/business/configuration',
      );
      expect(config['tools'], hasLength(businessTools.length));
      await client.request(
        'PUT',
        '/v1/ai/business/configuration',
        body: {
          'provider': 'local',
          'baseUrl': 'local',
          'permissions': ['tasks'],
        },
      );
      final p = await client.request(
        'POST',
        '/v1/ai/business/preview',
        body: {'provider': 'local', 'baseUrl': 'local', 'question': '今天的任务'},
      );
      expect(p['recordCount'], 0);
      await expectLater(
        client.request(
          'POST',
          '/v1/ai/business/preview',
          body: {
            'provider': 'local',
            'baseUrl': 'local',
            'question': 'test',
            'calls': [
              {'tool': 'execute_sql', 'parameters': {}},
            ],
          },
        ),
        throwsA(isA<Exception>()),
      );
    } finally {
      client.dispose();
      http.close(force: true);
      await server.close();
      await serverRoot.delete(recursive: true);
    }
  });
  test('model intent is persisted and strictly validated before any business query', () async {
    await grant(['tasks']);
    final body = <String, dynamic>{
      'requestId': const Uuid().v4(),
      'provider': 'deepseek',
      'model': 'deepseek-flash',
      'task': 'business_intent',
      'input': '哪些任务逾期？',
      'stream': false,
      'consent': {..._target, 'attachments': [], 'history': false},
    };
    final job = await _finish(core, await core.start(body));
    expect(job['status'], 'succeeded');
    final plan = await core.businessIntent(job['id'] as String);
    expect((plan['calls'] as List).single['tool'], 'get_overdue_tasks');
    expect(provider.requests.single.messages, hasLength(1));
    expect(
      provider.requests.single.systemPrompt,
      isNot(contains('demo-customer-a')),
    );
    final wire = buildGenerationBody(_config, provider.requests.single);
    expect(wire['response_format'], {'type': 'json_object'});
    expect(provider.requests.single.options['maxOutput'], 1024);
    final r = await preview(
      (plan['calls'] as List).cast<Json>(),
      question: '哪些任务逾期？',
    );
    expect(r['recordCount'], greaterThan(0));
    await grant([]);
    await expectLater(
      core.businessIntent(job['id'] as String),
      throwsA(isA<AiFailure>()),
    );
    expect(provider.requests, hasLength(1));
  });
  test('invalid or malicious JSON model plans fall back without executing', () {
    for (final text in [
      '```json\n{}\n```',
      '{"calls":[],"clarification":"","sql":"DROP TABLE customers"}',
      '{"calls":[{"tool":"get_customer_profile","parameters":{"id":"guessed"}}],"clarification":""}',
      '{"calls":[{"tool":"search_tasks","parameters":{"path":"C:/secret"}}],"clarification":""}',
      '{"calls":[{"tool":"delete_customer","parameters":{}}],"clarification":""}',
    ]) {
      expect(
        () => decodeBusinessIntent(text, '分析客户'),
        throwsA(isA<AiFailure>()),
      );
    }
    expect(
      decodeBusinessIntent(
        '{"calls":[],"clarification":"哪个客户？"}',
        '分析客户',
      )['needsScope'],
      true,
    );
    expect(capabilityForTask('business_intent'), AiCapability.structuredOutput);
  });
  test('preview cancellation prevents using the cancelled context', () async {
    await grant();
    final p = await preview([call('get_customer_profile')]);
    core.business.cancel(p['previewId'] as String);
    await expectLater(core.start(request(p)), throwsA(isA<AiFailure>()));
    expect(provider.requests, isEmpty);
  });
  test('user-excluded business records are absent from the actual outbound context', () async {
    await grant(['customers']);
    final p = await core.prepareBusiness({
      ..._target,
      'question': '分析客户',
      'calls': [call('search_customers', {})],
      'excludedSources': [
        {'module': 'customers', 'id': 'demo-customer-b'},
      ],
    });
    expect(jsonEncode(p['preview']), isNot(contains('Demo Doors')));
    expect(p['recordCount'], 1);
    await _finish(core, await core.start(request(p)));
    expect(
      jsonEncode(provider.requests.single.messages),
      isNot(contains('Demo Doors')),
    );
    expect(p.containsKey('sendContext'), false);
  });
  test('inactivity threshold includes exactly N calendar days and deleted customer prices are hidden', () async {
    final last =
        DateTime(
          _now.year,
          _now.month,
          _now.day - 30,
          18,
        ).millisecondsSinceEpoch ~/
        1000;
    await db.customStatement(
      "UPDATE customers SET last_follow_up_at=? WHERE id='demo-customer-a'",
      [last],
    );
    final r = BusinessReadRepository(db);
    expect(
      (await r.query('get_inactive_customers', {'days': 30}, _now))['total'],
      1,
    );
    expect(
      (await r.query('get_inactive_customers', {'days': 31}, _now))['total'],
      0,
    );
    await db.customStatement(
      "UPDATE customers SET deleted_at=? WHERE id='demo-customer-a'",
      [_now.millisecondsSinceEpoch ~/ 1000],
    );
    expect(
      (await r.query('get_product_prices', {
        'id': 'demo-product-a',
      }, _now))['total'],
      0,
    );
  });
  test('ordinary queries paginate and context never includes other customer or credentials', () async {
    await grant(['customers']);
    final p = await preview([call('get_customer_profile')]);
    expect(jsonEncode(p['preview']), contains('Demo Panels'));
    expect(jsonEncode(p['preview']), isNot(contains('Demo Doors')));
    expect(jsonEncode(p), isNot(contains('synthetic-key-only')));
    final r = await BusinessReadRepository(db)
        .query('search_customers', {'limit': 1}, _now);
    expect(r['truncated'], true);
    expect(r['nextOffset'], 1);
    expect(r['total'], 2);
  });
  test('business analysis, permissions, sources and review survive real full backup restore and restart', () async {
    final original = await Directory.systemTemp.createTemp(
      'fly-business-backup-',
    );
    final restored = await Directory.systemTemp.createTemp(
      'fly-business-restore-',
    );
    final vault = _Vault(), fake = _Provider();
    var server = await LocalBusinessServer.start(
      original.path,
      vault: vault,
      aiProvider: fake,
    );
    try {
      await seedBusinessFixture(server.database, _now);
      await File('${original.path}/NEVER_SEND_PRIVATE_PATH')
          .writeAsString('synthetic asset');
      await server.ai.configureProvider({
        ..._config.toJson(),
        'apiKey': 'backup-secret-must-be-absent',
      });
      await server.ai.configureBusiness({
        ..._target,
        'permissions': ['customers', 'followups', 'reviews'],
      });
      final p = await server.ai.prepareBusiness({
        ..._target,
        'question': '分析客户',
        'calls': [call('get_customer_profile'), call('get_work_reviews', {})],
      });
      final job = await _finish(server.ai, await server.ai.start(request(p)));
      expect(job['status'], 'succeeded');
      final client = await ServiceClient.connect(
        original.path,
        vault: vault,
        launch: false,
      );
      late String backupPath;
      try {
        backupPath =
            (await client.request('POST', '/internal/backup', body: {}))['path']
                as String;
      } finally {
        client.dispose();
      }
      await server.close();
      final temporary = AppDatabase(NativeDatabase.memory());
      await temporary.ensureBuiltInData();
      try {
        final backup = FlyBackupService(
          database: temporary,
          dataRootPath: restored.path,
        );
        await backup.commitRestore(await backup.prepareRestore(backupPath));
      } finally {
        await temporary.close();
      }
      server = await LocalBusinessServer.start(
        restored.path,
        vault: vault,
        aiProvider: fake,
      );
      final stored = await server.ai.analysis(job['id'] as String);
      expect((stored['business'] as Json)['context'], isNotNull);
      expect(stored['validForReuse'], true);
      expect(fake.requests, hasLength(1));
      final c = await server.ai.configuration();
      expect((c['providers'] as List).every((e) => e['hasKey'] == false), true);
      expect((await server.ai.businessConfiguration())['grants'], isNotEmpty);
      expect(
        (await server.database
                .customSelect('PRAGMA integrity_check')
                .getSingle())
            .data
            .values
            .single,
        'ok',
      );
    } finally {
      await server.close();
      await original.delete(recursive: true);
      await restored.delete(recursive: true);
    }
  });
  test('large aggregate distributions disclose truncation and sales groups support pagination', () async {
    await db.customStatement(
      "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<60) INSERT INTO customers(id,name,country,sort_order,created_at,updated_at) SELECT 'group-c-'||i,'Customer '||i,'Country'||i,i,1700000000,1700000000 FROM n",
    );
    await db.customStatement(
      "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<55) INSERT INTO task_lists(id,name,sort_order,created_at,updated_at) SELECT 'group-l-'||i,'List '||i,i,1700000000,1700000000 FROM n",
    );
    await db.customStatement(
      "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<55) INSERT INTO tasks(id,title,list_id,sort_order,created_at,updated_at) SELECT 'group-t-'||i,'Task '||i,'group-l-'||i,i,1700000000,1700000000 FROM n",
    );
    await db.customStatement(
      "WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<60) INSERT INTO orders(id,order_number,currency,sort_order,created_at,updated_at) SELECT 'group-o-'||i,'Number-'||i,'C'||i,i,1700000000,1700000000 FROM n",
    );
    final r = BusinessReadRepository(db);
    final customers = await r.query('get_customer_statistics', {}, _now);
    expect(customers['truncated'], true);
    expect(
      ((customers['items'] as List).single['country'] as List),
      hasLength(50),
    );
    final tasks = await r.query('get_task_statistics', {}, _now);
    expect(tasks['truncated'], true);
    expect(((tasks['items'] as List).single['byList'] as List), hasLength(50));
    final sales = await r.query('get_sales_statistics', {
      'limit': 10,
      'offset': 10,
    }, _now);
    expect(sales['total'], 62);
    expect(sales['returned'], 10);
    expect(sales['nextOffset'], 20);
    expect(sales['truncated'], true);
  });
  test('natural date and completion queries never silently use the wrong date field', () async {
    final month = resolveBusinessIntent('最近一个月新增了多少客户', _now);
    final params =
        ((month['calls'] as List).single as Json)['parameters'] as Json;
    expect(params['from'], '2026-10-27');
    expect(params['to'], '2026-11-25');
    expect(resolveBusinessIntent('2025年6月新增多少客户', _now)['needsScope'], true);
    expect(resolveBusinessIntent('今天实际跟进了多少客户', _now)['needsScope'], true);
    final plan = resolveBusinessIntent('今天完成了多少任务', _now);
    final args = ((plan['calls'] as List).single as Json)['parameters'] as Json;
    expect(args['dateField'], 'completed');
    expect(args['status'], 'completed');
    final r = await BusinessReadRepository(db)
        .query('get_task_statistics', args, _now);
    expect((r['items'] as List).single['total'], 1);
    final object = resolveBusinessIntent(
      '总结这个客户的采购沟通历史',
      _now,
      object: {'type': 'customer', 'id': 'demo-customer-a'},
    );
    expect((object['calls'] as List).map((e) => e['tool']), [
      'get_customer_profile',
      'get_customer_activity',
    ]);
  });
  test('deleting one business analysis removes its exclusive managed image and title, preserves cost ledger', () async {
    const qtarget = <String, dynamic>{
      'provider': 'qwen',
      'baseUrl': 'https://dashscope-intl.aliyuncs.com/compatible-mode/v1',
    };
    await core.configureProvider({
      'id': 'qwen',
      'baseUrl': qtarget['baseUrl'],
      'enabled': true,
      'model': 'qwen3-vl-plus',
      'apiKey': 'synthetic-image-key',
    });
    await core.configureBusiness({
      ...qtarget,
      'permissions': ['customers'],
    });
    final p = await core.prepareBusiness({
      ...qtarget,
      'question': '分析客户',
      'calls': [call('get_customer_profile')],
    });
    final image = await core.importAttachment({
      'name': 'image.png',
      'mime': 'image/png',
      'data': 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aXfoAAAAASUVORK5CYII=',
    });
    final job = await _finish(
      core,
      await core.start({
        'requestId': const Uuid().v4(),
        'provider': 'qwen',
        'model': 'qwen3-vl-plus',
        'task': 'customer_analysis',
        'input': '分析客户',
        'businessPreview': p['previewId'],
        'attachments': [image['id']],
        'consent': {
          ...qtarget,
          'attachments': [image['id']],
          'history': false,
        },
      }),
    );
    expect(job['status'], 'succeeded');
    final file = File('${root.path}/attachments/ai/${image['id']}');
    expect(await file.exists(), true);
    await core.deleteAnalysis(job['id'] as String);
    expect(await file.exists(), false);
    expect(await core.repository.conversations(), isEmpty);
    expect(await core.repository.usage(), hasLength(1));
  });
  test(
    '10000-customer pagination and aggregate measured against actual database',
    () async {
      await db.customStatement(
        '''WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i+1 FROM n WHERE i<10000)
      INSERT INTO customers(id,name,country,sort_order,created_at,updated_at) SELECT 'bench-'||i,'Customer '||i,'Sample',i,1700000000,1700000000 FROM n''',
      );
      final r = BusinessReadRepository(db), times = <int>[];
      for (var i = 0; i < 20; i++) {
        final watch = Stopwatch()..start();
        final page = await r.query('search_customers', {
          'country': 'Sample',
          'limit': 20,
          'offset': i * 20,
        }, _now);
        expect(page['total'], 10000);
        expect(page['returned'], 20);
        times.add(watch.elapsedMicroseconds);
      }
      times.sort();
      final watch = Stopwatch()..start();
      final stats = await r.query('get_customer_statistics', {
        'country': 'Sample',
      }, _now);
      expect((stats['items'] as List).single['total'], 10000);
      final report = {
        'syntheticCustomers': 10000,
        'pageSize': 20,
        'samples': 20,
        'p50Microseconds': times[10],
        'p95Microseconds': times[18],
        'aggregateMicroseconds': watch.elapsedMicroseconds,
      };
      await Directory('.buildlog').create(recursive: true);
      await File('.buildlog/p0-stage03-query-performance.json')
          .writeAsString(jsonEncode(report));
    },
  );
}
