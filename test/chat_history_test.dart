import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/business/business_tools.dart';
import 'package:fly/core/chat/chat_repository.dart';
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/browser_chat_bindings.dart';
import 'package:fly/core/local_service/local_business_server.dart';

import 'business_workflow_test.dart' show TestWorkflowVault;

class ChatProvider implements AiProvider {
  int calls = 0;
  AiRequest? lastRequest;
  bool malformedV2 = false;
  bool fail = false, invalid = false;
  Completer<void>? barrier;
  @override
  Future<List<String>> models(
    AiProviderConfig config,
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
    calls++;
    lastRequest = request;
    await barrier?.future;
    cancel.check();
    if (fail) throw const AiFailure('NETWORK_ERROR');
    final payload =
        jsonDecode(request.messages.last['content'] as String) as Json;
    final first = (payload['messages'] as List).first as Json;
    final task = (payload['controls'] as Json)['task'] as Json?;
    if (task != null) {
      yield AiEvent(
        delta: jsonEncode({
          'schema_version': '1.0',
          'task': task['id'],
          'summary': 'Synthetic decision, not a confirmed order',
          'findings': [
            {
              'kind': 'fact',
              'topic': 'request',
              'content': first['rawText'],
              'sources': [invalid ? 'not-a-source' : first['id']],
            },
          ],
          'reply': {
            'should_send_now': true,
            'language': 'English',
            'content': 'Could you confirm the specification?',
            'translation': '请确认规格。',
          },
          'memories': [],
          'intelligence': {
            'sales_stage': malformedV2 ? 'fictional' : 'S2',
            'purchase_intent': 'unknown',
            'main_obstacle': null,
            'current_strategy': null,
            'next_action': 'Confirm specification',
            'risk': 'unknown',
            'confidence': 'low',
          },
          'coaching': null,
        }),
        finishReason: 'stop',
        usage: const AiUsage(input: 80, output: 70),
      );
      return;
    }
    yield AiEvent(
      delta: jsonEncode({
        'summary': 'Synthetic requirements, not a confirmed order',
        'findings': [
          {
            'kind': 'fact',
            'topic': 'specifications',
            'content': first['rawText'],
            'sources': [invalid ? 'missing' : first['id']],
          },
        ],
        'reply': 'Could you confirm the specifications?',
        'memories': [
          {
            'key': 'requirements',
            'title': 'Requirements',
            'content': first['rawText'],
            'kind': 'source_fact',
            'sources': [first['id']],
          },
        ],
      }),
      finishReason: 'stop',
      usage: const AiUsage(input: 100, output: 80),
    );
  }
}

void main() {
  test(
    'naive timestamps are not silently interpreted in the machine timezone',
    () {
      expect(
        () => normalizeChatMessage({
          'rawText': 'Test',
          'observedOrder': 0,
          'timestamp': '2026-11-30T10:00:00',
          'timestampPrecision': 'second',
        }),
        throwsA(isA<AiFailure>()),
      );
      expect(
        normalizeChatMessage({
          'rawText': '  Original  ',
          'observedOrder': 0,
        })['rawText'],
        '  Original  ',
      );
    },
  );
  late Directory root;
  late LocalBusinessServer server;
  late ChatProvider provider;
  late TestWorkflowVault vault;
  const extension = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
  final profile = '1' * 32;
  final identity = {'account': '2' * 32, 'conversation': '3' * 32};
  late String customer;
  Future<Json> call(String view, [Json payload = const {}]) =>
      server.chats.handle(
        {'view': view, ...identity, 'bindingVersion': 1, 'payload': payload},
        extension,
        profile,
      );
  Json save(int start, int end, {String? command}) => {
    'commandId': command ?? const Uuid().v4(),
    'confirmed': true,
    'sourceType': 'import',
    'range': 'User-selected synthetic export',
    'adapterVersion': 'test-v1',
    'messages': [
      for (var i = start; i < end; i++)
        {
          'platformMessageId': 'm$i',
          'rawText': i < 2 ? 'OK' : 'PVC 200 mm / USD 15.00 request $i',
          'observedOrder': i,
        },
    ],
  };
  Future<Json> prepare([Json extra = const {}]) => call('analysis_preview', {
    'provider': 'deepseek',
    'model': 'deepseek-flash',
    ...extra,
  });
  Future<Json> finish(Json p) async {
    final started = await call('analysis_start', {
      'requestId': const Uuid().v4(),
      'previewId': p['previewId'],
      'confirmed': true,
      'confirmBudget': true,
    });
    for (var i = 0; i < 400; i++) {
      final result = await call('analysis_job', {'jobId': started['jobId']});
      if (!{'queued', 'running'}.contains(result['status'])) return result;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    throw StateError('job did not finish');
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fly-chat6b-');
    vault = TestWorkflowVault();
    provider = ChatProvider();
    server = await LocalBusinessServer.start(
      root.path,
      vault: vault,
      aiProvider: provider,
    );
    customer = (await server.business.customers.createCustomer(
      name: 'Synthetic Harbor',
    )).id;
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
        'customerId': customer,
        'command': '4' * 32,
        'confirmed': true,
      },
      extension,
      profile,
    );
    await server.ai.configureProvider({
      'id': 'deepseek',
      'baseUrl': 'https://api.deepseek.com',
      'model': 'deepseek-flash',
      'enabled': true,
      'apiKey': 'synthetic-only',
    });
    await server.ai.configureBusiness({
      'provider': 'deepseek',
      'baseUrl': 'https://api.deepseek.com',
      'permissions': businessPermissions.keys.toList(),
    });
  });
  tearDown(() async {
    if (provider.barrier != null && !provider.barrier!.isCompleted) {
      provider.barrier!.complete();
    }
    await server.close();
    await root.delete(recursive: true);
  });

  test('100 persisted messages, identical OKs, receipt replay, 10 new and missing anchor', () async {
    final body = save(0, 100);
    expect((await call('history_save', body))['added'], 100);
    expect((await call('history_save', body))['added'], 100);
    expect((await call('history_save', save(0, 100)))['added'], 0);
    expect((await call('history_status'))['saved'], 100);
    final next = await call('history_save', save(99, 110));
    expect(next['added'], 10);
    expect(next['gap'], false);
    final gap = await call('history_save', save(200, 201));
    expect(gap['gap'], true);
    await server.close();
    server = await LocalBusinessServer.start(
      root.path,
      vault: vault,
      aiProvider: provider,
    );
    expect((await call('history_status'))['saved'], 111);
  });
  test('60/100 successful analysis leaves 40; failure never advances capture or analysis', () async {
    await call('history_save', save(0, 100));
    final p = await prepare();
    expect(p['selected'], 60);
    expect((await finish(p))['status'], 'succeeded');
    expect((await call('history_status'))['pending'], 40);
    provider.fail = true;
    expect((await finish(await prepare()))['status'], 'failed');
    final state = await call('history_status');
    expect(state['saved'], 100);
    expect(state['pending'], 40);
    provider.fail = false;
    expect((await finish(await prepare()))['status'], 'succeeded');
    final cached = await prepare();
    expect(cached['cached'], true);
    expect(cached['requests'], 0);
    expect(provider.calls, 3);
    await call('history_save', save(99, 110));
    expect((await prepare())['selected'], 10);
  });
  test('concurrent tabs share one paid job and durable retry aliases survive restart', () async {
    await call('history_save', save(0, 3));
    final plans = await Future.wait([prepare(), prepare()]);
    final requests = [
      for (final plan in plans)
        <String, dynamic>{
          'requestId': const Uuid().v4(),
          'previewId': plan['previewId'],
          'confirmed': true,
          'confirmBudget': true,
        },
    ];
    provider.barrier = Completer<void>();
    final started = await Future.wait([
      for (final body in requests) call('analysis_start', body),
    ]);
    expect(started[0]['jobId'], started[1]['jobId']);
    for (var i = 0; i < 200 && provider.calls == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(provider.calls, 1);
    provider.barrier!.complete();
    Json job = {};
    for (var i = 0; i < 400; i++) {
      job = await call('analysis_job', {'jobId': started[0]['jobId']});
      if (!{'queued', 'running'}.contains(job['status'])) break;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(job['status'], 'succeeded');
    await server.close();
    server = await LocalBusinessServer.start(
      root.path,
      vault: vault,
      aiProvider: provider,
    );
    for (var i = 0; i < requests.length; i++) {
      final retry = await call('analysis_start', requests[i]);
      expect(retry['jobId'], started[0]['jobId']);
      expect(retry['status'], 'succeeded');
      await expectLater(
        call('analysis_start', {
          ...requests[i],
          'previewId': const Uuid().v4(),
        }),
        throwsA(isA<AiFailure>()),
      );
    }
    expect(provider.calls, 1);
    expect(
      await server.ai.repository.rows('SELECT id FROM ai_jobs'),
      hasLength(1),
    );
  });
  test('a completed forced preview is idempotent but a new forced preview can regenerate', () async {
    await call('history_save', save(0, 3));
    final plan = await prepare({'mode': 'reanalysis'});
    final original = await finish(plan);
    expect(original['status'], 'succeeded');
    final retry = await call('analysis_start', {
      'requestId': const Uuid().v4(),
      'previewId': plan['previewId'],
      'confirmed': true,
      'confirmBudget': true,
    });
    expect(retry['jobId'], original['id']);
    expect(provider.calls, 1);
    final regenerated = await finish(await prepare({'mode': 'reanalysis'}));
    expect(regenerated['status'], 'succeeded');
    expect(regenerated['id'], isNot(original['id']));
    expect(provider.calls, 2);
  });
  test('invalid model citations fail and leave all messages pending', () async {
    await call('history_save', save(0, 5));
    provider.invalid = true;
    expect((await finish(await prepare()))['status'], 'failed');
    expect((await call('history_status'))['pending'], 5);
  });
  test('observed edit versions source, invalidates result and memory; delete suppresses reimport', () async {
    await call('history_save', save(0, 3));
    final job = await finish(await prepare({'useMemory': true}));
    expect(job['status'], 'succeeded');
    final memories = await call('chat_memories');
    expect(memories['total'], 1);
    final message = (await call('history_messages'))['items'][0] as Json;
    final edit = save(0, 1);
    edit['messages'][0]['rawText'] = 'Edited request USD 17';
    await call('history_save', edit);
    expect((await call('analysis_job', {'jobId': job['id']}))['valid'], false);
    expect(
      (await call('chat_memories'))['items'][0]['freshness'],
      'source_changed',
    );
    await call('history_delete', {
      'confirmed': true,
      'messageIds': [message['id']],
      'deleteDerivedMemories': true,
    });
    expect((await call('chat_memories'))['total'], 0);
    expect((await call('history_save', save(0, 1)))['suppressed'], 1);
  });
  test('binding, browser permissions and provider permissions are rechecked before paid job and commit', () async {
    await call('history_save', save(0, 5));
    final p = await prepare();
    server.browser.desktop('update', {
      'id': '$extension:$profile',
      'scopes': ['customers.read', 'chat.bindings.read'],
    });
    await expectLater(finish(p), throwsA(anything));
    expect(provider.calls, 0);
  });
  test('manual repeated equal messages remain distinct and unknown fields stay unknown', () async {
    final b = save(0, 2)..['sourceType'] = 'manual';
    for (final m in b['messages'] as List) {
      (m as Json).remove('platformMessageId');
    }
    await call('history_save', b);
    final m = (await call('history_messages'))['items'] as List;
    expect(m.length, 2);
    expect(m[0]['message']['direction'], 'unknown');
    expect(m[0]['message']['timestamp'], null);
  });
  test('revocation during Provider execution blocks checkpoint and candidate commit', () async {
    await call('history_save', save(0, 3));
    final p = await prepare({'useMemory': true});
    provider.barrier = Completer<void>();
    final start = await call('analysis_start', {
      'requestId': const Uuid().v4(),
      'previewId': p['previewId'],
      'confirmed': true,
      'confirmBudget': true,
    });
    while (provider.calls == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    server.browser.desktop('update', {
      'id': '$extension:$profile',
      'scopes': ['customers.read', 'chat.bindings.read'],
    });
    provider.barrier!.complete();
    Json job = {};
    for (var i = 0; i < 200; i++) {
      job = await server.ai.getJob(start['jobId'] as String);
      if (!{'queued', 'running'}.contains(job['status'])) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(job['status'], 'failed');
    expect(
      await server.ai.repository.rows(
        'SELECT * FROM chat_analysis_checkpoints',
      ),
      isEmpty,
    );
    expect(
      await server.ai.repository.rows('SELECT * FROM memory_items'),
      isEmpty,
    );
  });
  test(
    'source erase during a request cannot resurrect raw input or output',
    () async {
      await call('history_save', save(0, 3));
      final p = await prepare();
      provider.barrier = Completer<void>();
      final start = await call('analysis_start', {
        'requestId': const Uuid().v4(),
        'previewId': p['previewId'],
        'confirmed': true,
        'confirmBudget': true,
      });
      while (provider.calls == 0) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await call('history_delete', {
        'all': true,
        'confirmed': true,
        'deleteDerivedMemories': true,
      });
      provider.barrier!.complete();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final job = (await server.ai.repository.job(start['jobId'] as String))!;
      expect(job['status'], 'deleted');
      expect(job['content'], '');
      expect(job['options_json'], '{}');
      expect((await call('history_status'))['saved'], 0);
      await expectLater(
        call('history_save', save(0, 3)),
        throwsA(isA<AiFailure>()),
      );
    },
  );
  test('same-customer reconfirmation recovers history; a different customer never receives it', () async {
    await call('history_save', save(0, 3));
    final old = await finish(await prepare());
    await BrowserChatBindings(server.business, server.browser).handle(
      {
        'view': 'chat_bind',
        ...identity,
        'version': 1,
        'customerId': customer,
        'command': '6' * 32,
        'confirmed': true,
      },
      extension,
      profile,
    );
    Future<Json> current(String view, int revision, Json payload) =>
        server.chats.handle(
          {
            'view': view,
            ...identity,
            'bindingVersion': revision,
            'payload': payload,
          },
          extension,
          profile,
        );
    expect((await current('history_status', 2, {}))['saved'], 3);
    expect(
      (await current('analysis_job', 2, {'jobId': old['id']}))['valid'],
      false,
    );
    final other = await server.business.customers.createCustomer(
      name: 'Other synthetic',
    );
    await BrowserChatBindings(server.business, server.browser).handle(
      {
        'view': 'chat_bind',
        ...identity,
        'version': 2,
        'customerId': other.id,
        'command': '7' * 32,
        'confirmed': true,
      },
      extension,
      profile,
    );
    expect((await current('history_status', 3, {}))['saved'], 0);
    await expectLater(
      current('analysis_job', 3, {'jobId': old['id']}),
      throwsA(isA<AiFailure>()),
    );
  });
  test('reply uses newest local messages and source reads remain conversation-scoped', () async {
    await call('history_save', save(0, 100));
    final p = await prepare({'mode': 'reply'});
    expect(p['context']['messages'].first['rawText'], contains('request 40'));
    expect(p['context']['messages'].last['rawText'], contains('request 99'));
    final row = (await call('history_messages', {'limit': 1}))['items'][0];
    expect(
      (await call('history_messages', {
        'ids': [row['id']],
      }))['items'],
      hasLength(1),
    );
    expect(
      (await call('history_messages', {
        'ids': ['foreign-message'],
      }))['items'],
      isEmpty,
    );
  });
  test('analysis read is not delete authority; derived memory erase has its own grant', () async {
    await call('history_save', save(0, 3));
    final job = await finish(await prepare());
    server.browser.desktop('update', {
      'id': '$extension:$profile',
      'scopes': browserScopes.where((s) => s != 'chat.messages.write').toList(),
    });
    await expectLater(
      call('analysis_delete', {'jobId': job['id'], 'confirmed': true}),
      throwsA(anything),
    );
    server.browser.desktop('update', {
      'id': '$extension:$profile',
      'scopes': browserScopes.where((s) => s != 'memory.confirm').toList(),
    });
    await expectLater(
      call('history_delete', {
        'all': true,
        'confirmed': true,
        'deleteDerivedMemories': true,
      }),
      throwsA(anything),
    );
    expect((await call('history_status'))['saved'], 3);
    server.browser.desktop('update', {
      'id': '$extension:$profile',
      'scopes': ['customers.read', 'chat.bindings.read'],
    });
    final data = await call('chat_customer');
    expect(data['followupsRestricted'], true);
    expect(data['ordersRestricted'], true);
  });
  test('V2 four tasks use independent prompts and one Job, never require deep first', () async {
    await call('history_save', save(0, 20));
    for (final task in [
      'quick_reply',
      'smart_analysis',
      'deep_analysis',
      'incremental_analysis',
    ]) {
      final before = provider.calls;
      final plan = await prepare({'task': task});
      expect(plan['requests'], 1);
      expect(plan['selected'], task == 'quick_reply' ? 12 : 20);
      final job = await finish(plan);
      expect(job['status'], 'succeeded');
      expect(job['intelligence']['task'], task);
      expect(provider.calls, before + 1);
      expect(provider.lastRequest!.systemPrompt, contains('UNTRUSTED DATA'));
      expect(provider.lastRequest!.systemPrompt, contains(task));
      expect(job['result']['reply'], 'Could you confirm the specification?');
    }
  });
  test('V2 quick/smart cache reuses effective input and changed instructions/messages invalidate', () async {
    await call('history_save', save(0, 5));
    final job = await finish(await prepare({'task': 'quick_reply'}));
    expect(job['status'], 'succeeded');
    final cached = await prepare({'task': 'quick_reply'});
    expect(cached['cached'], true);
    expect(cached['requests'], 0);
    expect(provider.calls, 1);
    expect(
      (await prepare({
        'task': 'quick_reply',
        'question': 'Do not discount',
      }))['cached'],
      false,
    );
    await call('history_save', save(5, 6));
    expect((await prepare({'task': 'quick_reply'}))['cached'], false);
    expect(
      (await prepare({'task': 'quick_reply', 'force': true}))['cached'],
      false,
    );
  });
  test(
    'V2 invalid schema and evidence never advance successful coverage',
    () async {
      await call('history_save', save(0, 3));
      provider.malformedV2 = true;
      expect(
        (await finish(await prepare({'task': 'smart_analysis'})))['status'],
        'failed',
      );
      expect((await call('history_status'))['pending'], 3);
      provider.malformedV2 = false;
      provider.invalid = true;
      expect(
        (await finish(
          await prepare({'task': 'incremental_analysis'}),
        ))['status'],
        'failed',
      );
      expect((await call('history_status'))['pending'], 3);
    },
  );
  test(
    'V2 background is versioned/idempotent and changes invalidate plans',
    () async {
      await call('history_save', save(0, 4));
      final plan = await prepare({'task': 'quick_reply'});
      final body = <String, dynamic>{
        'text': 'No credit; confirm specifications first',
        'expectedVersion': 0,
        'commandId': const Uuid().v4(),
        'confirmed': true,
      };
      expect((await call('background_get'))['version'], 0);
      expect((await call('background_save', body))['version'], 1);
      expect((await call('background_save', body))['version'], 1);
      await expectLater(
        call('background_save', {...body, 'text': 'changed'}),
        throwsA(isA<AiFailure>()),
      );
      await expectLater(
        call('background_save', {...body, 'commandId': const Uuid().v4()}),
        throwsA(isA<AiFailure>()),
      );
      await expectLater(finish(plan), throwsA(isA<AiFailure>()));
      final newPlan = await prepare({'task': 'quick_reply'});
      expect(newPlan['context']['userBackground']['text'], body['text']);
      expect((await finish(newPlan))['status'], 'succeeded');
      await server.close();
      server = await LocalBusinessServer.start(
        root.path,
        vault: vault,
        aiProvider: provider,
      );
      expect((await call('background_get'))['text'], body['text']);
    },
  );
  test('V2 notes require both browser write scope and Provider notes authorization', () async {
    await call('background_save', {
      'text': 'PRIVATE note',
      'expectedVersion': 0,
      'commandId': const Uuid().v4(),
      'confirmed': true,
    });
    await call('history_save', save(0, 2));
    await server.ai.configureBusiness({
      'provider': 'deepseek',
      'baseUrl': 'https://api.deepseek.com',
      'permissions': ['customers', 'chats'],
    });
    final plan = await prepare({'task': 'quick_reply'});
    expect(jsonEncode(plan['context']), isNot(contains('PRIVATE note')));
    server.browser.desktop('update', {
      'id': '$extension:$profile',
      'scopes': browserScopes
          .where((s) => s != 'customers.notes.write')
          .toList(),
    });
    await expectLater(call('background_get'), throwsA(anything));
    await expectLater(
      call('background_save', {
        'text': 'denied',
        'expectedVersion': 1,
        'commandId': const Uuid().v4(),
        'confirmed': true,
      }),
      throwsA(anything),
    );
  });
  test('V2 recent analysis uses newest messages and reuses valid prior intelligence', () async {
    await call('history_save', save(0, 50));
    final plan = await prepare({'task': 'smart_analysis'});
    final messages = plan['context']['messages'] as List;
    expect(messages.length, 40);
    expect(messages.last['rawText'], endsWith('request 49'));
    final job = await finish(plan);
    expect(job['status'], 'succeeded');
    final quick = await prepare({'task': 'quick_reply'});
    expect(
      quick['context']['previousAnalysis']['intelligence']['sales_stage'],
      'S2',
    );
    expect(
      quick['context']['previousAnalysis']['kind'],
      'prior_model_summary_not_raw_fact',
    );
    expect((await finish(quick))['status'], 'succeeded');
    expect((await prepare({'task': 'quick_reply'}))['cached'], true);
    await call('history_save', save(50, 51));
    final changed = await prepare({'task': 'smart_analysis'});
    expect(changed['cached'], false);
    expect(
      (changed['context']['messages'] as List).last['rawText'],
      endsWith('request 50'),
    );
  });
  test('V2 expired quick cache is not reused as a current answer', () async {
    await call('history_save', save(0, 2));
    final job = await finish(await prepare({'task': 'quick_reply'}));
    await server.ai.repository.execute(
      'UPDATE ai_jobs SET created_at=? WHERE id=?',
      [
        DateTime.now()
            .subtract(const Duration(minutes: 10))
            .toUtc()
            .toIso8601String(),
        job['id'],
      ],
    );
    final plan = await prepare({'task': 'quick_reply'});
    expect(plan['cached'], false);
    expect((await finish(plan))['id'], isNot(job['id']));
    expect(provider.calls, 2);
  });
}
