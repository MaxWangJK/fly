import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/business/business_tools.dart';
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/browser_chat_bindings.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/browser_contact_resolver.dart';

import 'business_workflow_test.dart' show TestWorkflowVault;
import 'chat_history_test.dart' show ChatProvider;

void main() {
  late Directory root;
  late LocalBusinessServer server;
  late TestWorkflowVault vault;
  late ChatProvider provider;
  const extension = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
  final profile = '1' * 32, account = '2' * 32;
  Future<Json> resolve(
    String phone, {
    bool create = false,
    String platform = 'whatsapp',
    String kind = 'phone',
    String? command,
  }) => BrowserChatBindings(server.business, server.browser).handle(
    {
      'view': create ? 'chat_register' : 'chat_resolve',
      'platform': platform,
      'account': account,
      'contact': {'kind': kind, 'value': phone, 'name': 'Synthetic buyer'},
      if (create) ...{
        'confirmed': true,
        'command': command ?? const Uuid().v4().replaceAll('-', ''),
      },
    },
    extension,
    profile,
  );
  Future<Json> call(Json binding, String view, [Json body = const {}]) =>
      server.chats.handle(
        {
          'view': view,
          'platform': binding['platform'],
          'account': binding['account'],
          'conversation': binding['conversation'],
          'bindingVersion': binding['version'],
          'payload': body,
        },
        extension,
        profile,
      );
  Future<Json> phrase(String view, [Json body = const {}]) => server
      .tools
      .phrases
      .handle({'view': view, 'payload': body}, extension, profile);
  Json message(String text) => {
    'commandId': const Uuid().v4(),
    'confirmed': true,
    'sourceType': 'manual',
    'adapterVersion': 'synthetic',
    'range': 'test only',
    'messages': [
      {'platformMessageId': text, 'rawText': text, 'observedOrder': 0},
    ],
  };
  Future<Json> finish(Json binding, Json preview) async {
    final start = await call(binding, 'analysis_start', {
      'previewId': preview['previewId'],
      'requestId': const Uuid().v4(),
      'confirmed': true,
      'confirmBudget': true,
    });
    for (var i = 0; i < 300; i++) {
      final job = await call(binding, 'analysis_job', {
        'jobId': start['jobId'],
      });
      if (!{'queued', 'running'}.contains(job['status'])) return job;
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    throw StateError('timeout');
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fly-copilot28-');
    vault = TestWorkflowVault();
    provider = ChatProvider();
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
  test('canonical phone matches uniquely; name is never a key; duplicate phones do not bind', () async {
    expect(publicPhone('00 61 (412) 345-678'), '+61412345678');
    expect(publicPhone('not a phone'), null);
    final a = await server.business.customers.createCustomer(
      name: 'Different name',
    );
    await server.business.customers.saveCustomer(
      a.copyWith(phone: '+61 412 345 678'),
    );
    expect((await resolve('+61412345678'))['customer']['id'], a.id);
    final unknown = await resolve('+61412345679');
    expect(unknown['customer'], null);
    expect(unknown['registered'], false);
    final b = await server.business.customers.createCustomer(name: 'Another');
    await server.business.customers.saveCustomer(
      b.copyWith(whatsapp: '+61412345678'),
    );
    final ambiguous = await resolve('+61412345678');
    expect(ambiguous['ambiguous'], true);
    expect(ambiguous['customer'], null);
  });
  test('prospect history, background, model result survive restart and explicit CRM promotion', () async {
    var b = await resolve('+61412345001');
    await call(
      b,
      'history_save',
      message('Could you confirm the panel specification?'),
    );
    await call(b, 'background_save', {
      'text': 'Met at a trade fair',
      'expectedVersion': 0,
      'commandId': const Uuid().v4(),
      'confirmed': true,
    });
    final p = await call(b, 'analysis_preview', {
      'provider': 'deepseek',
      'model': 'deepseek-flash',
      'task': 'quick_reply',
    });
    final job = await finish(b, p);
    expect(job['status'], 'succeeded');
    expect(job['valid'], true);
    final original = await server.ai.repository.job(job['id'] as String);
    final oldOptions = jsonDecode(original!['options_json'] as String) as Json;
    oldOptions['chat']['task']['version'] = '0.0.1';
    await server.ai.repository.execute(
      'UPDATE ai_jobs SET options_json=? WHERE id=?',
      [jsonEncode(oldOptions), job['id']],
    );
    expect(
      provider.lastRequest!.options['userId'],
      matches(RegExp('^[a-f0-9]{64}\$')),
    );
    final other = await resolve('+61412345002');
    await call(other, 'history_save', message('Separate contact'));
    final sources = await call(b, 'history_messages', {'offset': 0});
    expect(
      (await call(other, 'chat_sources', {
        'ids': [sources['items'][0]['id']],
      }))['items'],
      isEmpty,
    );
    await server.close();
    server = await LocalBusinessServer.start(
      root.path,
      vault: vault,
      aiProvider: provider,
    );
    b = await resolve('+61412345001');
    expect((await call(b, 'history_status'))['saved'], 1);
    expect((await call(b, 'analysis_history'))['items'], hasLength(1));
    b = await resolve('+61412345001', create: true);
    expect(b['registered'], true);
    expect((await call(b, 'history_status'))['saved'], 1);
    expect((await call(b, 'background_get'))['text'], 'Met at a trade fair');
    final historical = await call(b, 'analysis_job', {'jobId': job['id']});
    expect(historical['historical'], true);
    expect(historical['result'], isNotNull);
  });
  test('CRM registration replays are idempotent and reused commands reject a different contact', () async {
    final command = 'a' * 32;
    final first = await resolve('+61412345999', create: true, command: command);
    final replay = await resolve(
      '+61412345999',
      create: true,
      command: command,
    );
    expect(replay['customer']['id'], first['customer']['id']);
    await expectLater(
      resolve('+61412345998', create: true, command: command),
      throwsA(anything),
    );
  });
  test('typed Facebook thread is hidden mapping, never confused with person profile ID', () async {
    final b = await resolve(
      '123456789',
      platform: 'facebook',
      kind: 'facebook_thread',
    );
    expect(b['customer'], null);
    final registered = await resolve(
      '123456789',
      platform: 'facebook',
      kind: 'facebook_thread',
      create: true,
    );
    expect(registered['customer'], isNotNull);
    expect(
      (await resolve(
        '123456789',
        platform: 'facebook',
        kind: 'facebook_thread',
      ))['customer']['id'],
      registered['customer']['id'],
    );
    expect(
      (await resolve(
        '123456789',
        platform: 'facebook',
        kind: 'facebook_profile',
      ))['customer'],
      null,
    );
  });
  test('prompt revisions invalidate cache; usage counts requests vs zero-request reuse; compare historical guides', () async {
    final b = await resolve('+61412345003');
    await call(b, 'history_save', message('Please confirm the specification'));
    final args = {
      'provider': 'deepseek',
      'model': 'deepseek-flash',
      'task': 'quick_reply',
    };
    final first = await finish(b, await call(b, 'analysis_preview', args));
    expect((await call(b, 'analysis_preview', args))['cached'], true);
    final guide = await call(b, 'prompt_get', {'task': 'quick_reply'});
    expect(guide['version'], 0);
    final saved = await call(b, 'prompt_save', {
      'task': 'quick_reply',
      'text': 'Keep the reply concise.',
      'expectedVersion': 0,
      'confirmed': true,
      'commandId': const Uuid().v4(),
    });
    expect(saved['history'], hasLength(1));
    await expectLater(
      call(b, 'prompt_save', {
        'task': 'quick_reply',
        'text': 'Stale',
        'expectedVersion': 0,
        'confirmed': true,
        'commandId': const Uuid().v4(),
      }),
      throwsA(isA<AiFailure>()),
    );
    final second = await finish(b, await call(b, 'analysis_preview', args));
    expect(provider.calls, 2);
    final compared = await call(b, 'analysis_compare', {
      'left': first['id'],
      'right': second['id'],
    });
    expect(compared['left']['result']['summary'], isNotEmpty);
    final usage = await call(b, 'analysis_usage');
    expect(usage['byTask']['quick_reply']['requests'], 2);
    expect(usage['localCacheHits'][0]['hits'], 1);
    expect(usage['estimatedTokens'], false);
    expect(
      jsonEncode(provider.lastRequest!.messages),
      contains('Keep the reply concise.'),
    );
  });
  test('four follow-up presets are durable, idempotent tasks and enforce grant revocation', () async {
    final b = await resolve('+61412345004');
    for (final preset in ['3d', '1w', '2w', '1m']) {
      final payload = {
        'preset': preset,
        'confirmed': true,
        'commandId': const Uuid().v4(),
      };
      final first = await call(b, 'followup_create', payload);
      expect(await call(b, 'followup_create', payload), first);
      expect(first['due'], matches(RegExp(r'^\d{4}-\d{2}-\d{2}$')));
    }
    server.browser.desktop('revoke', {'id': '$extension:$profile'});
    await expectLater(
      call(b, 'followup_create', {
        'preset': '3d',
        'confirmed': true,
        'commandId': const Uuid().v4(),
      }),
      throwsA(anything),
    );
  });
  test('phrase hierarchy rejects cycles and deleting nonempty folders; phrases move through category IDs', () async {
    Future<Json> folder(Json data) => phrase('folders_mutate', {
      'commandId': const Uuid().v4(),
      'confirmed': true,
      ...data,
    });
    final top = await folder({
      'action': 'create',
      'name': 'Sales',
      'parentId': null,
    });
    final id = top['id'];
    final child = await folder({
      'action': 'create',
      'name': 'Follow-up',
      'parentId': id,
    });
    await expectLater(
      folder({
        'action': 'edit',
        'id': id,
        'name': 'Sales',
        'parentId': child['id'],
        'expectedVersion': 1,
      }),
      throwsA(isA<AiFailure>()),
    );
    await expectLater(
      folder({'action': 'delete', 'id': id, 'expectedVersion': 1}),
      throwsA(isA<AiFailure>()),
    );
    final created = await phrase('mutate', {
      'commandId': const Uuid().v4(),
      'action': 'create',
      'confirmed': true,
      'draft': {
        'title': 'Greeting',
        'text': 'Hello there',
        'category': child['id'],
      },
    });
    expect(
      (await phrase('list', {'category': child['id']}))['items'],
      hasLength(1),
    );
    await expectLater(
      folder({'action': 'delete', 'id': child['id'], 'expectedVersion': 1}),
      throwsA(isA<AiFailure>()),
    );
    await phrase('mutate', {
      'commandId': const Uuid().v4(),
      'action': 'delete',
      'id': created['id'],
      'expectedVersion': 1,
      'confirmed': true,
    });
    await folder({'action': 'delete', 'id': child['id'], 'expectedVersion': 1});
    expect((await phrase('folders_list'))['items'], hasLength(1));
  });
}
