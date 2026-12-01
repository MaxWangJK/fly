import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/business/business_tools.dart';
import 'package:fly/core/chat/chat_platform.dart';
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/browser_chat_bindings.dart';
import 'package:fly/core/local_service/local_business_server.dart';

import 'business_workflow_test.dart' show TestWorkflowVault;
import 'chat_history_test.dart' show ChatProvider;

void main() {
  late Directory root;
  late LocalBusinessServer server;
  late String customer;
  late ChatProvider provider;
  const ext = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
  final profile = '1' * 32, account = '2' * 32, conversation = '3' * 32;
  Json identity(String platform) => {
    'platform': platform,
    'account': account,
    'conversation': conversation,
  };
  Future<Json> binding(
    String platform, {
    String view = 'chat_lookup',
    String? target,
    int version = 0,
  }) => BrowserChatBindings(server.business, server.browser).handle(
    {
      'view': view,
      ...identity(platform),
      if (view != 'chat_lookup') ...{
        'version': version,
        'confirmed': true,
        'command': const Uuid().v4().replaceAll('-', ''),
        'customerId': ?target,
      },
    },
    ext,
    profile,
  );
  Future<Json> call(String platform, String view, [Json payload = const {}]) =>
      server.chats.handle(
        {
          'view': view,
          ...identity(platform),
          'bindingVersion': 1,
          'payload': payload,
        },
        ext,
        profile,
      );
  Future<void> save(String platform, String body) =>
      call(platform, 'history_save', {
        'commandId': const Uuid().v4(),
        'confirmed': true,
        'sourceType': 'import',
        'range': 'explicit synthetic range',
        'adapterVersion': '6d-test',
        'messages': [
          {
            'platformMessageId': 'same-platform-id',
            'rawText': body,
            'observedOrder': 0,
          },
        ],
      }).then((_) {});
  Future<Json> preview(String p, {bool memory = false}) => call(
    p,
    'analysis_preview',
    {'provider': 'deepseek', 'model': 'deepseek-flash', 'useMemory': memory},
  );
  Future<Json> finish(String p, Json plan) async {
    final result = await call(p, 'analysis_start', {
      'previewId': plan['previewId'],
      'requestId': const Uuid().v4(),
      'confirmed': true,
      'confirmBudget': true,
    });
    for (var i = 0; i < 400; i++) {
      final job = await call(p, 'analysis_job', {'jobId': result['jobId']});
      if (!{'running', 'queued'}.contains(job['status'])) return job;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    throw StateError('synthetic job timeout');
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fly-chat6d-');
    provider = ChatProvider();
    server = await LocalBusinessServer.start(
      root.path,
      vault: TestWorkflowVault(),
      aiProvider: provider,
    );
    server.browser.enable();
    final code = server.browser.native('pair', ext, profile)['code'];
    server.browser.desktop('approve', {
      'code': code,
      'scopes': browserScopes.toList(),
    });
    customer = (await server.business.customers.createCustomer(
      name: 'Synthetic shared customer',
    )).id;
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
    await server.close();
    await root.delete(recursive: true);
  });
  test('strict platform enum keeps old WhatsApp binding and separates identical account/thread hashes', () async {
    for (final platform in chatPlatforms) {
      expect((await binding(platform))['customer'], null);
      await binding(platform, view: 'chat_bind', target: customer);
      await save(platform, 'Only $platform message');
      expect((await call(platform, 'history_status'))['saved'], 1);
    }
    final legacy = await BrowserChatBindings(server.business, server.browser)
        .handle(
          {
            'view': 'chat_lookup',
            'account': account,
            'conversation': conversation,
          },
          ext,
          profile,
        );
    expect((legacy['customer'] as Json)['id'], customer);
    final rows = await server.ai.repository.rows(
      'SELECT id,platform FROM chat_conversations',
    );
    expect(rows.map((r) => r['id']).toSet().length, 4);
    expect((await call('messenger', 'chat_channels'))['items'], hasLength(4));
    await expectLater(binding('anything'), throwsA(isA<AiFailure>()));
  });
  test('independent cursors reuse only confirmed customer memory and expose authorized cross-channel sources', () async {
    for (final p in ['whatsapp', 'messenger']) {
      await binding(p, view: 'chat_bind', target: customer);
    }
    await save('whatsapp', 'Requested PVC 200 mm, not an agreed order');
    await save('messenger', 'Asked about delivery, no promise');
    final wa = await finish(
      'whatsapp',
      await preview('whatsapp', memory: true),
    );
    expect(wa['status'], 'succeeded');
    expect((await call('whatsapp', 'history_status'))['pending'], 0);
    expect((await call('messenger', 'history_status'))['pending'], 1);
    final memories = await call('whatsapp', 'chat_memories');
    final memory = (memories['items'] as List).first as Json;
    expect(
      ((await preview('messenger', memory: true))['context']
          as Json)['memories'],
      isEmpty,
    );
    await call('whatsapp', 'chat_memory_update', {
      'id': memory['id'],
      'action': 'confirm',
      'expectedVersion': memory['version'],
      'commandId': const Uuid().v4(),
      'confirmed': true,
    });
    final ms = await preview('messenger', memory: true);
    expect(((ms['context'] as Json)['memories'] as List), hasLength(1));
    expect(
      ((ms['context'] as Json)['messages'] as List).single['rawText'],
      'Asked about delivery, no promise',
    );
    final source =
        ((await call('whatsapp', 'history_messages'))['items'] as List)
            .first['id'];
    final visible = await call('messenger', 'chat_sources', {
      'ids': [source],
    });
    expect((visible['items'] as List).single['platform'], 'whatsapp');
    expect((await finish('messenger', ms))['status'], 'succeeded');
    expect((await call('messenger', 'history_status'))['pending'], 0);
    // The just-proposed memory can change the memory-dependent cache.
    // Without memory changes, the same explicit scope reuses its result.
    expect(
      (await finish('messenger', await preview('messenger')))['status'],
      'succeeded',
    );
    expect((await preview('messenger'))['cached'], true);
    final other = (await server.business.customers.createCustomer(
      name: 'Other synthetic customer',
    )).id;
    await binding('whatsapp', view: 'chat_bind', target: other, version: 1);
    expect(
      (await call('messenger', 'chat_sources', {
        'ids': [source],
      }))['items'],
      isEmpty,
    );
    expect(
      ((await call('messenger', 'chat_channels'))['items'] as List).every(
        (r) => r['platform'] != 'whatsapp',
      ),
      true,
    );
  });
  test('rebinding a source channel invalidates an otherwise current confirmed memory in another channel', () async {
    for (final p in ['whatsapp', 'messenger']) {
      await binding(p, view: 'chat_bind', target: customer);
      await save(p, 'Synthetic $p request');
    }
    expect(
      (await finish(
        'whatsapp',
        await preview('whatsapp', memory: true),
      ))['status'],
      'succeeded',
    );
    final candidate =
        ((await call('whatsapp', 'chat_memories'))['items'] as List).first
            as Json;
    await call('whatsapp', 'chat_memory_update', {
      'id': candidate['id'],
      'action': 'confirm',
      'expectedVersion': candidate['version'],
      'commandId': const Uuid().v4(),
      'confirmed': true,
    });
    expect(
      ((await preview('messenger', memory: true))['context']
          as Json)['memories'],
      hasLength(1),
    );
    final other = (await server.business.customers.createCustomer(
      name: 'Rebound customer',
    )).id;
    await binding('whatsapp', view: 'chat_bind', target: other, version: 1);
    final state = await server.ai.memory.list({
      'subjectType': 'customer',
      'subjectId': customer,
      'confirmation': 'confirmed',
      'lifecycle': 'active',
      'limit': 20,
    });
    expect(
      ((state['items'] as List).single as Json)['freshness'],
      'source_changed',
    );
    expect(
      ((await preview('messenger', memory: true))['context']
          as Json)['memories'],
      isEmpty,
    );
  });
  test('source deletion and browser revocation prevent cross-platform resurrection', () async {
    for (final p in ['whatsapp', 'messenger']) {
      await binding(p, view: 'chat_bind', target: customer);
      await save(p, 'Synthetic $p');
    }
    final source =
        ((await call('whatsapp', 'history_messages'))['items'] as List)
            .first['id'];
    await call('whatsapp', 'history_delete', {
      'confirmed': true,
      'all': true,
      'deleteDerivedMemories': true,
    });
    expect(
      (await call('messenger', 'chat_sources', {
        'ids': [source],
      }))['items'],
      isEmpty,
    );
    server.browser.desktop('update', {
      'id': '$ext:$profile',
      'scopes': ['customers.read', 'chat.bindings.read'],
    });
    await expectLater(
      call('messenger', 'chat_sources', {
        'ids': [source],
      }),
      throwsA(anything),
    );
  });
}
