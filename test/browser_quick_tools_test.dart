import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/browser_chat_bindings.dart';
import 'package:fly/core/local_service/local_business_server.dart';

import 'business_workflow_test.dart' show TestWorkflowVault;

class QuickTestProvider implements AiProvider {
  int calls = 0;
  bool fail = false, invalid = false;
  Completer<void>? barrier;
  final requests = <AiRequest>[];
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
    calls++;
    requests.add(request);
    await barrier?.future;
    cancel.check();
    if (fail) throw const AiFailure('NETWORK_ERROR');
    final input =
        jsonDecode(request.messages.last['content'] as String) as Json;
    yield AiEvent(
      delta: invalid
          ? 'not JSON'
          : jsonEncode({
              'text': 'Synthetic draft: ${input['input']}',
              'notes': <String>[],
            }),
      usage: const AiUsage(input: 100, output: 30),
      finishReason: 'stop',
    );
  }
}

void main() {
  late Directory root;
  late LocalBusinessServer server;
  late QuickTestProvider provider;
  late TestWorkflowVault vault;
  const extension = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
  final profile = '1' * 32;
  Future<Json> call(String view, [Json payload = const {}]) async => server
      .tools
      .handle({'view': view, 'payload': payload}, extension, profile);
  void scopes(Iterable<String> s) => server.browser.desktop('update', {
    'id': '$extension:$profile',
    'scopes': s.toList(),
  });
  Future<Json> preview([Json extra = const {}]) => call('ai.preview', {
    'task': 'translation',
    'provider': 'deepseek',
    'model': 'deepseek-flash',
    'input': 'PVC 200 mm, USD 15.00, 30% deposit.',
    'targetLanguage': 'English',
    ...extra,
  });
  Future<Json> waitJob(String id) async {
    for (var i = 0; i < 500; i++) {
      final row = await call('ai.job', {'jobId': id});
      if (!{'queued', 'running'}.contains(row['status'])) return row;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    throw StateError('quick job timeout');
  }

  Future<Json> finish(Json p) async {
    final start = await call('ai.start', {
      'requestId': const Uuid().v4(),
      'previewId': p['previewId'],
      'confirmed': true,
      'confirmBudget': true,
    });
    return waitJob(start['jobId'] as String);
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fly-quick6c-');
    provider = QuickTestProvider();
    vault = TestWorkflowVault();
    server = await LocalBusinessServer.start(
      root.path,
      vault: vault,
      aiProvider: provider,
    );
    server.browser.enable();
    final code = server.browser.native('pair', extension, profile)['code'];
    server.browser.desktop('approve', {
      'code': code,
      'scopes': browserScopes.toList(),
    });
    await server.ai.configureProvider({
      'id': 'deepseek',
      'baseUrl': 'https://api.deepseek.com',
      'model': 'deepseek-flash',
      'enabled': true,
      'apiKey': 'synthetic-only',
    });
  });
  tearDown(() async {
    if (provider.barrier != null && !provider.barrier!.isCompleted) {
      provider.barrier!.complete();
    }
    await server.close();
    await root.delete(recursive: true);
  });
  test('independent text never reads customer history, writes memory or advances analysis; cache is free', () async {
    await server.business.customers.createCustomer(
      name: 'PRIVATE_SYNTHETIC_CUSTOMER',
    );
    final p = await preview();
    expect(provider.calls, 0);
    expect((p['outgoing'] as Json).containsKey('customer'), false);
    expect((p['outgoing'] as Json).containsKey('messages'), false);
    final job = await finish(p);
    expect(job['status'], 'succeeded');
    expect(job['valid'], true);
    expect(job['result']['checks']['missingNumbersOrCurrency'], isEmpty);
    expect(
      jsonEncode(provider.requests.single.messages),
      isNot(contains('PRIVATE_SYNTHETIC_CUSTOMER')),
    );
    final row = (await server.ai.repository.job(job['id'] as String))!;
    final meta = jsonDecode(row['options_json'] as String) as Json;
    expect(meta.containsKey('quick'), true);
    expect(meta.containsKey('chat'), false);
    expect(row['task'], 'translation');
    for (final table in [
      'memory_items',
      'chat_analysis_sources',
      'chat_analysis_checkpoints',
      'chat_capture_checkpoints',
    ]) {
      expect(await server.ai.repository.rows('SELECT * FROM $table'), isEmpty);
    }
    final cached = await preview();
    expect(cached['cached'], true);
    expect(cached['requests'], 0);
    expect(provider.calls, 1);
  });
  test(
    'new quick permission is not inherited from paid chat analysis',
    () async {
      scopes([
        'chat.analysis.invoke',
        'chat.analysis.read',
        'customers.read',
        'chat.bindings.read',
      ]);
      await expectLater(preview(), throwsA(anything));
      expect(provider.calls, 0);
    },
  );
  test(
    'parallel previews and retry aliases create one Job and survive restart',
    () async {
      final plans = await Future.wait([preview(), preview()]);
      provider.barrier = Completer<void>();
      final bodies = [
        for (final p in plans)
          {
            'requestId': const Uuid().v4(),
            'previewId': p['previewId'],
            'confirmed': true,
            'confirmBudget': true,
          },
      ];
      final starts = await Future.wait([
        for (final b in bodies) call('ai.start', b),
      ]);
      expect(starts[0]['jobId'], starts[1]['jobId']);
      provider.barrier!.complete();
      expect(
        (await waitJob(starts[0]['jobId'] as String))['status'],
        'succeeded',
      );
      expect(provider.calls, 1);
      await server.close();
      server = await LocalBusinessServer.start(
        root.path,
        vault: vault,
        aiProvider: provider,
      );
      for (final b in bodies) {
        expect((await call('ai.start', b))['jobId'], starts[0]['jobId']);
      }
      expect(provider.calls, 1);
      await expectLater(
        call('ai.start', {...bodies[1], 'previewId': const Uuid().v4()}),
        throwsA(isA<AiFailure>()),
      );
    },
  );
  test('failure, invalid JSON, cancellation and unknown-budget rejection never auto retry', () async {
    provider.fail = true;
    expect((await finish(await preview()))['status'], 'failed');
    expect(provider.calls, 1);
    provider.fail = false;
    provider.invalid = true;
    expect((await finish(await preview()))['status'], 'failed');
    expect(provider.calls, 2);
    provider.invalid = false;
    provider.barrier = Completer<void>();
    final p = await preview();
    final start = await call('ai.start', {
      'requestId': const Uuid().v4(),
      'previewId': p['previewId'],
      'confirmed': true,
      'confirmBudget': true,
    });
    await call('ai.cancel', {'jobId': start['jobId']});
    provider.barrier!.complete();
    expect(
      (await waitJob(start['jobId'] as String))['status'],
      isNot('succeeded'),
    );
    await server.ai.configure({
      'limits': {'dailyBudget': 1},
    });
    final next = await preview();
    await expectLater(
      call('ai.start', {
        'requestId': const Uuid().v4(),
        'previewId': next['previewId'],
        'confirmed': true,
        'confirmBudget': false,
      }),
      throwsA(isA<AiFailure>()),
    );
  });
  test('revocation before invocation sends nothing; changed grant during model execution rejects result', () async {
    final p = await preview();
    scopes(browserScopes.where((s) => s != 'ai.quick.invoke'));
    await expectLater(finish(p), throwsA(anything));
    expect(provider.calls, 0);
    scopes(browserScopes);
    provider.barrier = Completer<void>();
    final next = await preview();
    final started = await call('ai.start', {
      'requestId': const Uuid().v4(),
      'previewId': next['previewId'],
      'confirmed': true,
      'confirmBudget': true,
    });
    while (provider.calls == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    scopes(browserScopes.where((s) => s != 'ai.quick.invoke'));
    provider.barrier!.complete();
    Json row = {};
    for (var i = 0; i < 500; i++) {
      row = (await server.ai.repository.job(started['jobId'] as String))!;
      if (!{'queued', 'running'}.contains(row['status'])) break;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(row['status'], 'failed');
  });
  test('explicit customer background is bound and source deletion erases derived Quick Job', () async {
    final customer = (await server.business.customers.createCustomer(
      name: 'Synthetic bound',
    )).id;
    final identity = {'account': '2' * 32, 'conversation': '3' * 32};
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
    Future<Json> chat(String view, Json payload) => server.chats.handle(
      {'view': view, ...identity, 'bindingVersion': 1, 'payload': payload},
      extension,
      profile,
    );
    await chat('history_save', {
      'commandId': const Uuid().v4(),
      'confirmed': true,
      'sourceType': 'manual',
      'range': 'synthetic',
      'adapterVersion': 'test',
      'messages': [
        {'rawText': 'Need 400 mm panels.', 'observedOrder': 0},
      ],
    });
    await server.ai.configureBusiness({
      'provider': 'deepseek',
      'baseUrl': 'https://api.deepseek.com',
      'permissions': ['customers', 'chats'],
    });
    final p = await preview({
      'context': {...identity, 'bindingVersion': 1},
    });
    expect(p['outgoing']['messages'], hasLength(1));
    final result = await finish(p);
    expect(result['status'], 'succeeded');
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
    await chat('history_delete', {'all': true, 'confirmed': true});
    final erased = (await server.ai.repository.job(result['id'] as String))!;
    expect(erased['status'], 'deleted');
    expect(erased['content'], '');
    expect(erased['options_json'], '{}');
  });
  test('own results are not readable from another browser principal and delete preserves usage', () async {
    final result = await finish(await preview());
    final other = '5' * 32;
    final code = server.browser.native('pair', extension, other)['code'];
    server.browser.desktop('approve', {
      'code': code,
      'scopes': browserScopes.toList(),
    });
    await expectLater(
      server.tools.handle(
        {
          'view': 'ai.job',
          'payload': {'jobId': result['id']},
        },
        extension,
        other,
      ),
      throwsA(isA<AiFailure>()),
    );
    await call('ai.delete', {'jobId': result['id'], 'confirmed': true});
    expect(
      await server.ai.repository.one(
        'SELECT id FROM ai_usage_ledger WHERE id=?',
        [result['id'] as String],
      ),
      isNotNull,
    );
  });
  test('phrases work offline, render only explicit variables, persist and enforce version/idempotency', () async {
    final before = provider.calls;
    final items = await call('phrases.list');
    expect(items['total'], greaterThan(0));
    final builtin = await call('phrases.get', {'id': 'builtin-intro'});
    final missing = await call('phrases.render', {
      'id': builtin['id'],
      'expectedVersion': 1,
      'variables': {},
    });
    expect(missing['text'], null);
    expect(missing['missingVariables'], isNotEmpty);
    final command = const Uuid().v4();
    final body = {
      'commandId': command,
      'action': 'create',
      'confirmed': true,
      'draft': {
        'title': 'Payment plan',
        'text': '{{customerName}}: {{selectedBusinessInfo}}',
        'category': 'payment',
        'favorite': true,
      },
    };
    final created = await call('phrases.mutate', body);
    expect(await call('phrases.mutate', body), created);
    final rendered = await call('phrases.render', {
      'id': created['id'],
      'expectedVersion': 1,
      'variables': {
        'customerName': 'Harbor',
        'selectedBusinessInfo': 'USD 15.00, 30% deposit',
      },
    });
    expect(rendered['text'], 'Harbor: USD 15.00, 30% deposit');
    expect(rendered['sent'], 'unknown');
    await expectLater(
      call('phrases.mutate', {
        'commandId': const Uuid().v4(),
        'action': 'delete',
        'id': created['id'],
        'expectedVersion': 0,
        'confirmed': true,
      }),
      throwsA(isA<AiFailure>()),
    );
    await expectLater(
      call('phrases.mutate', {
        'commandId': const Uuid().v4(),
        'action': 'create',
        'confirmed': true,
        'draft': {
          'title': 'Bad',
          'text': r'${executeCode()}',
          'category': 'payment',
        },
      }),
      throwsA(isA<AiFailure>()),
    );
    await server.close();
    server = await LocalBusinessServer.start(
      root.path,
      vault: vault,
      aiProvider: provider,
    );
    expect(
      (await call('phrases.get', {'id': created['id']}))['title'],
      'Payment plan',
    );
    expect(provider.calls, before);
  });
}
