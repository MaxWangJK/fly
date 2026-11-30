import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/browser_chat_bindings.dart';
import 'package:fly/core/local_service/local_business_server.dart';

import 'business_workflow_test.dart' show TestWorkflowVault;

void main() {
  late Directory root;
  late LocalBusinessServer server;
  late TestWorkflowVault vault;
  late String customer;
  const ext = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
  final profile = '1' * 32;
  final ctx = <String, dynamic>{
    'account': '2' * 32,
    'conversation': '3' * 32,
    'bindingVersion': 1,
  };
  Future<Json> call(String view, [Json body = const {}]) async => server.tools
      .handle({'view': 'actions.$view', 'payload': body}, ext, profile);
  Future<Json> preview(Json body) => call('preview', {
    'type': 'customer',
    'context': ctx,
    'customerId': customer,
    ...body,
  });
  Future<Json> commit(Json p, [String? id]) => call('commit', {
    'previewId': p['previewId'],
    'commandId': id ?? const Uuid().v4(),
    'confirmed': true,
  });
  Future<int> count(String table) async =>
      (await server.ai.repository.one('SELECT COUNT(*) AS n FROM $table'))!['n']
          as int;
  Future<Json> chat(String view, Json p) async =>
      server.chats.handle({'view': view, ...ctx, 'payload': p}, ext, profile);
  setUp(() async {
    root = await Directory.systemTemp.createTemp('fly-actions6c-');
    vault = TestWorkflowVault();
    server = await LocalBusinessServer.start(root.path, vault: vault);
    server.browser.enable();
    final code = server.browser.native('pair', ext, profile)['code'];
    server.browser.desktop('approve', {
      'code': code,
      'scopes': browserScopes.toList(),
    });
    customer = (await server.business.customers.createCustomer(
      name: 'Synthetic trade customer',
    )).id;
    await BrowserChatBindings(server.business, server.browser).handle(
      {
        'view': 'chat_bind',
        'account': ctx['account'],
        'conversation': ctx['conversation'],
        'version': 0,
        'command': '4' * 32,
        'confirmed': true,
        'customerId': customer,
      },
      ext,
      profile,
    );
  });
  tearDown(() async {
    await server.close();
    await root.delete(recursive: true);
  });
  test('scheduling does not record a completed communication or create an unrequested task', () async {
    final original = (await server.business.customers.readCustomer(customer))!;
    await server.business.customers.saveCustomer(
      original.copyWith(nextAction: 'Keep this existing instruction'),
    );
    final dateOnly = await preview({
      'schedule': {'date': '2026-12-02'},
    });
    await commit(dateOnly);
    expect(
      (await server.business.customers.readCustomer(customer))!.nextAction,
      'Keep this existing instruction',
    );
    final p = await preview({
      'schedule': {'date': '2026-12-03', 'nextAction': 'Confirm specification'},
    });
    expect(p['writes'], hasLength(1));
    expect(await count('customer_follow_ups'), 0);
    final result = await commit(p);
    expect(result['scheduledDate'], '2026-12-03T00:00:00.000');
    expect(await count('customer_follow_ups'), 0);
    expect(await count('tasks'), 0);
    expect(
      (await server.business.customers.readCustomer(customer))!.nextAction,
      'Confirm specification',
    );
  });
  test('reviewed independent writes are atomic and same preview/command are durably idempotent', () async {
    final p = await preview({
      'note': 'Samples are user confirmed',
      'communication': 'Discussed available colors',
      'schedule': {'date': '2026-12-04', 'nextAction': 'Send sample'},
      'task': {
        'title': 'Prepare color samples',
        'date': '2026-12-04',
        'priority': 'high',
      },
    });
    final id = const Uuid().v4(), r = await commit(p, id);
    expect(r['noteId'], isNotNull);
    expect(r['taskId'], isNotNull);
    expect(r['followUpId'], isNotNull);
    expect((await commit(p, id))['taskId'], r['taskId']);
    expect((await commit(p))['taskId'], r['taskId']);
    expect(await count('customer_notes'), 1);
    expect(await count('customer_follow_ups'), 1);
    expect(await count('tasks'), 1);
    final context = await call('context', {
      'context': ctx,
      'customerId': customer,
    });
    expect(context['tasks'], hasLength(1));
    await server.close();
    server = await LocalBusinessServer.start(root.path, vault: vault);
    expect((await commit(p))['taskId'], r['taskId']);
    expect(await count('tasks'), 1);
  });
  test('parent modification, revoked scope and rebinding invalidate unsaved previews', () async {
    final p = await preview({'note': 'must not be committed'});
    final c = (await server.business.customers.readCustomer(customer))!;
    await server.business.customers.saveCustomer(
      c.copyWith(companyName: 'Changed locally'),
    );
    await expectLater(commit(p), throwsA(isA<AiFailure>()));
    expect(await count('customer_notes'), 0);
    final next = await preview({'note': 'still private'});
    server.browser.desktop('update', {
      'id': '$ext:$profile',
      'scopes': browserScopes
          .where((s) => s != 'customers.notes.write')
          .toList(),
    });
    await expectLater(commit(next), throwsA(anything));
    expect(await count('customer_notes'), 0);
    server.browser.desktop('update', {
      'id': '$ext:$profile',
      'scopes': browserScopes.toList(),
    });
    final last = await preview({'note': 'wrong binding'});
    final other = (await server.business.customers.createCustomer(
      name: 'Other customer',
    )).id;
    await BrowserChatBindings(server.business, server.browser).handle(
      {
        'view': 'chat_bind',
        'account': ctx['account'],
        'conversation': ctx['conversation'],
        'version': 1,
        'command': '5' * 32,
        'confirmed': true,
        'customerId': other,
      },
      ext,
      profile,
    );
    await expectLater(commit(last), throwsA(isA<AiFailure>()));
    expect(await count('customer_notes'), 0);
  });
  test('requirements require actual original chat references and preserve versions', () async {
    await expectLater(
      preview({
        'requirement': {'product': 'PVC'},
      }),
      throwsA(isA<AiFailure>()),
    );
    await chat('history_save', {
      'commandId': const Uuid().v4(),
      'confirmed': true,
      'sourceType': 'manual',
      'range': 'explicit test',
      'adapterVersion': 'test',
      'messages': [
        {'rawText': 'Need 200 mm panels, USD 15.00', 'observedOrder': 0},
      ],
    });
    final context = await call('context', {
          'context': ctx,
          'customerId': customer,
        }),
        source = (context['sources'] as List).single as Json;
    final p = await preview({
      'sourceIds': [source['id']],
      'requirement': {
        'product': 'PVC ceiling',
        'specifications': '200 mm',
        'targetPrice': 'USD 15.00',
      },
    });
    final r = await commit(p);
    expect(r['noteId'], isNotNull);
    final notes = await server.ai.repository.rows(
      'SELECT content FROM customer_notes',
    );
    expect(notes.single['content'], contains(source['id']));
    expect(notes.single['content'], contains('200 mm'));
    final stale = await preview({
      'sourceIds': [source['id']],
      'requirement': {'quantity': '20'},
    });
    await chat('history_delete', {'all': true, 'confirmed': true});
    await expectLater(commit(stale), throwsA(isA<AiFailure>()));
    expect(await count('customer_notes'), 1);
    expect(await count('memory_items'), 0);
  });
  test('task failure rolls back note, schedule and command receipt', () async {
    final p = await preview({
      'note': 'atomic',
      'schedule': {'date': '2026-12-05'},
      'task': {'title': 'Follow-up'},
    });
    final before = (await server.business.customers.readCustomer(customer))!;
    await server.ai.repository.execute(
      "UPDATE task_lists SET deleted_at=? WHERE id='inbox'",
      [DateTime.now().millisecondsSinceEpoch ~/ 1000],
    );
    final id = const Uuid().v4();
    await expectLater(commit(p, id), throwsA(anything));
    expect(await count('customer_notes'), 0);
    expect(
      (await server.business.customers.readCustomer(customer))!.version,
      before.version,
    );
    expect(
      await server.ai.repository.one(
        'SELECT * FROM service_commands WHERE command_id=?',
        [id],
      ),
      isNull,
    );
  });
  test('capture checks duplicates, preserves existing fields and returns actual new IDs without automatic merge', () async {
    final refs = await call('options'),
        c = {
          'name': 'Harbor import',
          'companyName': 'Harbor Materials',
          'country': 'Australia',
          'website': 'https://harbor.invalid/',
          'email': 'sales@harbor.invalid',
          'phone': '+61000000000',
          'categoryId': (refs['categories'] as List).first['id'],
          'statusId': (refs['statuses'] as List).first['id'],
          'source': 'Public website',
          'selection': 'Selected public company description',
          'pageTitle': 'Harbor',
          'pageUrl': 'https://harbor.invalid/',
        };
    final p = await call('preview', {'type': 'capture', 'capture': c});
    final r = await commit(p);
    final id = r['customerId'] as String;
    expect(id, isNot(customer));
    expect(
      (await server.business.customers.readCustomer(id))!.companyName,
      'Harbor Materials',
    );
    final duplicates = await call('duplicates', {
      'name': 'Harbor',
      'website': 'https://harbor.invalid/',
    });
    expect(duplicates['items'], hasLength(1));
    expect(duplicates['automaticMerge'], false);
    final link = await call('preview', {
      'type': 'capture',
      'capture': {...c, 'name': 'New selected contact'},
      'existingCustomerId': id,
    });
    await commit(link);
    expect(
      (await server.business.customers.readCustomer(id))!.name,
      'Harbor import',
    );
    expect(await count('customers'), 2);
    expect((await commit(p))['customerId'], id);
    expect(await count('customers'), 2);
  });
  test('invalid public URLs, unsupported fields and missing confirmation cannot write', () async {
    await expectLater(
      preview({
        'schedule': {'date': '2026-02-31'},
      }),
      throwsA(isA<AiFailure>()),
    );
    await expectLater(
      preview({'sql': 'DELETE FROM customers', 'note': 'bad'}),
      throwsA(isA<AiFailure>()),
    );
    final p = await preview({'note': 'valid'});
    await expectLater(
      call('commit', {
        'previewId': p['previewId'],
        'commandId': const Uuid().v4(),
        'confirmed': false,
      }),
      throwsA(isA<AiFailure>()),
    );
    expect(await count('customer_notes'), 0);
    await expectLater(
      call('duplicates', {
        'website': 'https://site.invalid/?access_token=private',
      }),
      throwsA(isA<AiFailure>()),
    );
  });
}
