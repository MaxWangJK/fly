import '../chat/chat_platform.dart';

import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../ai/ai_core.dart';
import '../ai/ai_types.dart';
import '../ai/memory/memory_types.dart';
import '../chat/chat_repository.dart';
import 'browser_bridge.dart';
import 'browser_chat_bindings.dart';
import 'business_service.dart';

const requirementFields = {
  'product',
  'specifications',
  'material',
  'color',
  'weight',
  'quantity',
  'targetPrice',
  'quality',
  'payment',
  'delivery',
  'sample',
  'notes',
};

/// Browser-specific, explicitly reviewed commands. The desktop AI Action Center
/// keeps its original confirmation boundary; this cannot execute model actions.
final class BrowserActions {
  BrowserActions(this.core, this.business, this.bridge);
  final AiCore core;
  final LocalBusinessService business;
  final BrowserBridge bridge;
  final _plans =
      <
        String,
        ({
          Json data,
          String stamp,
          String principal,
          String grant,
          DateTime expires,
        })
      >{};
  static const views = {
    'options',
    'context',
    'duplicates',
    'preview',
    'commit',
  };
  void checkScope(Object? view, String extension, String profile) {
    if (!views.contains(view)) throw const AiFailure('ACTION_INVALID');
    bridge.requireScope(extension, profile, 'customers.read');
  }

  Json _object(Object? value) {
    if (value is! Map) throw const AiFailure('ACTION_INVALID');
    return value.cast<String, dynamic>();
  }

  String _text(Object? v, {int max = 1000, bool empty = false}) =>
      memoryText(v, max: max, empty: empty);
  String _url(Object? value) {
    final raw = _text(value, max: 1000, empty: true);
    if (raw.isEmpty) return '';
    final url = Uri.tryParse(raw);
    if (url == null ||
        !{'https', 'http'}.contains(url.scheme) ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        url.query.isNotEmpty ||
        url.fragment.isNotEmpty) {
      throw const AiFailure('ACTION_PUBLIC_URL_ONLY');
    }
    return url.toString();
  }

  Json _spec(Json value) {
    memoryKeys(value, {
      'type',
      'context',
      'customerId',
      'note',
      'communication',
      'schedule',
      'task',
      'requirement',
      'sourceIds',
      'capture',
      'existingCustomerId',
    });
    final type = value['type'];
    if (!{'customer', 'capture'}.contains(type)) {
      throw const AiFailure('ACTION_INVALID');
    }
    if (type == 'capture') {
      if (value.keys.any(
        (k) => !{'type', 'capture', 'existingCustomerId'}.contains(k),
      )) {
        throw const AiFailure('ACTION_INVALID');
      }
      final c = _object(value['capture']);
      memoryKeys(c, {
        'name',
        'companyName',
        'country',
        'website',
        'email',
        'phone',
        'categoryId',
        'statusId',
        'source',
        'introduction',
        'products',
        'notes',
        'pageTitle',
        'pageUrl',
        'selection',
      });
      final capture = <String, dynamic>{
        for (final k in [
          'name',
          'companyName',
          'country',
          'email',
          'phone',
          'source',
          'introduction',
          'products',
          'notes',
          'pageTitle',
          'selection',
        ])
          k: _text(
            c[k] ?? '',
            max: k == 'selection'
                ? 2000
                : k == 'introduction' || k == 'notes'
                ? 1500
                : 250,
            empty: k != 'name',
          ),
      };
      capture['website'] = _url(c['website'] ?? '');
      capture['pageUrl'] = _url(c['pageUrl'] ?? '');
      capture['categoryId'] = _text(c['categoryId'], max: 128);
      capture['statusId'] = _text(c['statusId'], max: 128);
      return {
        'type': type,
        'capture': capture,
        if (value['existingCustomerId'] != null)
          'existingCustomerId': _text(value['existingCustomerId'], max: 128),
      };
    }
    if (value['capture'] != null || value['existingCustomerId'] != null) {
      throw const AiFailure('ACTION_INVALID');
    }
    final ctx = _object(value['context']);
    memoryKeys(ctx, {'platform', 'account', 'conversation', 'bindingVersion'});
    final result = <String, dynamic>{
      'type': type,
      'context': ctx,
      'customerId': _text(value['customerId'], max: 128),
    };
    if (value['note'] != null) result['note'] = _text(value['note'], max: 4000);
    if (value['communication'] != null) {
      result['communication'] = _text(value['communication'], max: 4000);
    }
    if (value['schedule'] != null) {
      final s = _object(value['schedule']);
      memoryKeys(s, {'date', 'nextAction'});
      final raw = _text(s['date'], max: 40);
      final date = DateTime.tryParse(raw);
      if (date == null ||
          date.toIso8601String().substring(0, 10) != raw ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) {
        throw const AiFailure('ACTION_DATE_INVALID');
      }
      result['schedule'] = {
        'date': raw,
        'nextAction': _text(s['nextAction'] ?? '', max: 500, empty: true),
      };
    }
    if (value['task'] != null) {
      final t = _object(value['task']);
      memoryKeys(t, {'title', 'description', 'date', 'priority'});
      final date = t['date'] == null ? null : _text(t['date'], max: 40);
      if (date != null &&
          (DateTime.tryParse(date) == null ||
              DateTime.parse(date).toIso8601String().substring(0, 10) != date ||
              !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date))) {
        throw const AiFailure('ACTION_DATE_INVALID');
      }
      final priority = t['priority'] ?? 'normal';
      if (!{'normal', 'high', 'urgent'}.contains(priority)) {
        throw const AiFailure('ACTION_INVALID');
      }
      result['task'] = {
        'title': _text(t['title'], max: 200),
        'description': _text(t['description'] ?? '', max: 4000, empty: true),
        'date': date,
        'priority': priority,
      };
    }
    final ids = value['sourceIds'] ?? <String>[];
    if (ids is! List ||
        ids.length > 10 ||
        ids.any((id) => id is! String || id.length > 100) ||
        ids.toSet().length != ids.length) {
      throw const AiFailure('ACTION_INVALID');
    }
    result['sourceIds'] = ids;
    if (value['requirement'] != null) {
      final r = _object(value['requirement']);
      memoryKeys(r, requirementFields);
      if (ids.isEmpty) throw const AiFailure('ACTION_SOURCE_REQUIRED');
      result['requirement'] = {
        for (final e in r.entries) e.key: _text(e.value, max: 500, empty: true),
      };
      if ((result['requirement'] as Json).values.every(
        (v) => (v as String).trim().isEmpty,
      )) {
        throw const AiFailure('ACTION_EMPTY');
      }
    }
    if (![
      'note',
      'communication',
      'schedule',
      'task',
      'requirement',
    ].any(result.containsKey)) {
      throw const AiFailure('ACTION_EMPTY');
    }
    return result;
  }

  Future<Json> _state(Json spec, String extension, String profile) async {
    checkScope('preview', extension, profile);
    final create =
        spec['type'] == 'capture' && spec['existingCustomerId'] == null;
    for (final scope in [
      if (create) 'customers.create',
      if (spec['note'] != null ||
          spec['requirement'] != null ||
          spec['existingCustomerId'] != null)
        'customers.notes.write',
      if (spec['communication'] != null || spec['schedule'] != null)
        'customers.followup.write',
      if (spec['task'] != null) 'tasks.create',
    ]) {
      bridge.requireScope(extension, profile, scope);
    }
    final id = spec['customerId'] ?? spec['existingCustomerId'];
    if (spec['type'] == 'customer') {
      final context = spec['context'] as Json;
      final bound = await BrowserChatBindings(business, bridge).handle(
        {
          'view': 'chat_lookup',
          'platform': chatPlatform(context['platform']),
          'account': context['account'],
          'conversation': context['conversation'],
        },
        extension,
        profile,
      );
      if (bound['version'] != context['bindingVersion'] ||
          (bound['customer'] as Json?)?['id'] != id) {
        throw const AiFailure('ACTION_BINDING_CHANGED');
      }
    }
    final customer = id == null
        ? null
        : await business.customers.readCustomer(id as String);
    if (id != null && (customer == null || customer.deletedAt != null)) {
      throw const AiFailure('ACTION_CUSTOMER_MISSING');
    }
    final sources = <Json>[];
    if ((spec['sourceIds'] as List? ?? []).isNotEmpty) {
      bridge.requireScope(extension, profile, 'chat.messages.read');
      final who = await core.memory.identity(), ctx = spec['context'] as Json;
      for (final source in spec['sourceIds'] as List) {
        final m = await core.repository.one(
          '''SELECT m.id,m.revision,m.fingerprint,m.json FROM chat_messages m JOIN chat_conversations c ON c.id=m.conversation_id
          WHERE m.id=? AND m.lifecycle!='deleted' AND c.workspace_id=? AND c.user_id=? AND c.principal=? AND c.platform=? AND c.account_scope=? AND c.identity=? AND c.customer_id=?''',
          [
            source,
            who['workspace'],
            who['user'],
            '$extension:$profile',
            chatPlatform(ctx['platform']),
            ctx['account'],
            ctx['conversation'],
            id,
          ],
        );
        if (m == null) throw const AiFailure('ACTION_SOURCE_CHANGED');
        sources.add({
          for (final key in ['id', 'revision', 'fingerprint']) key: m[key],
        });
      }
    }
    final refs = spec['type'] == 'capture' ? await _options() : null;
    if (refs != null) {
      final c = spec['capture'] as Json;
      for (final pair in [
        ('categories', 'categoryId'),
        ('statuses', 'statusId'),
      ]) {
        if (!(refs[pair.$1] as List).any(
          (r) => (r as Json)['id'] == c[pair.$2],
        )) {
          throw const AiFailure('ACTION_REFERENCE_CHANGED');
        }
      }
    }
    return {
      'customer': customer == null
          ? null
          : {
              'id': customer.id,
              'name': customer.name,
              'version': customer.version,
              'updatedAt': customer.updatedAt.toIso8601String(),
            },
      'sources': sources,
      'references': refs,
    };
  }

  Future<Json> _options() async => {
    'categories': [
      for (final c in await business.customers.watchCategories().first)
        {'id': c.id, 'name': c.name},
    ],
    'statuses': [
      for (final s in await business.customers.watchStatuses().first)
        {'id': s.id, 'name': s.name},
    ],
  };
  Future<Json> handle(Json args, String extension, String profile) async {
    memoryKeys(args, {'view', 'payload'});
    final view = args['view'];
    checkScope(view, extension, profile);
    final body = _object(args['payload'] ?? <String, dynamic>{}),
        principal = '$extension:$profile',
        grant = bridge.grantRevision(extension, profile);
    void check() {
      checkScope(view, extension, profile);
      if (grant != bridge.grantRevision(extension, profile)) {
        throw const AiFailure('ACTION_PERMISSION_CHANGED');
      }
    }

    if (view == 'options') {
      memoryKeys(body, {});
      final o = await _options();
      check();
      return o;
    }
    if (view == 'duplicates') {
      memoryKeys(body, {'name', 'companyName', 'website'});
      final name = _text(body['name'] ?? '', max: 200, empty: true),
          company = _text(body['companyName'] ?? '', max: 200, empty: true),
          url = _url(body['website'] ?? '');
      if (name.isEmpty && company.isEmpty && url.isEmpty) {
        return {'items': <Json>[]};
      }
      final rows = await core.repository.rows(
        '''SELECT id,name,company_name,country FROM customers WHERE deleted_at IS NULL AND
        ((?!='' AND instr(lower(name),lower(?))>0) OR (?!='' AND instr(lower(company_name),lower(?))>0) OR (?!='' AND lower(website)=lower(?))) ORDER BY updated_at DESC LIMIT 10''',
        [name, name, company, company, url, url],
      );
      check();
      return {'items': rows, 'automaticMerge': false};
    }
    if (view == 'context') {
      memoryKeys(body, {'context', 'customerId'});
      final spec = _spec({
        'type': 'customer',
        ...body,
        'note': 'context check',
      }); // No mutation.
      final ctx = spec['context'] as Json;
      final bound = await BrowserChatBindings(business, bridge).handle(
        {
          'view': 'chat_lookup',
          'platform': chatPlatform(ctx['platform']),
          'account': ctx['account'],
          'conversation': ctx['conversation'],
        },
        extension,
        profile,
      );
      if (bound['version'] != ctx['bindingVersion'] ||
          (bound['customer'] as Json?)?['id'] != spec['customerId']) {
        throw const AiFailure('ACTION_BINDING_CHANGED');
      }
      final c = await business.customers.readCustomer(
        spec['customerId'] as String,
      );
      if (c == null || c.deletedAt != null) {
        throw const AiFailure('ACTION_CUSTOMER_MISSING');
      }
      final sources = <Json>[];
      if (bridge.hasScope(extension, profile, 'chat.messages.read')) {
        final who = await core.memory.identity();
        sources.addAll(
          await core.repository.rows(
            '''SELECT m.id,m.revision,substr(json_extract(m.json,'\$.rawText'),1,240) AS excerpt FROM chat_messages m JOIN chat_conversations c ON c.id=m.conversation_id WHERE m.lifecycle!='deleted' AND c.workspace_id=? AND c.user_id=? AND c.principal=? AND c.platform=? AND c.account_scope=? AND c.identity=? AND c.customer_id=? ORDER BY m.rowid DESC LIMIT 10''',
            [
              who['workspace'],
              who['user'],
              principal,
              chatPlatform(ctx['platform']),
              ctx['account'],
              ctx['conversation'],
              c.id,
            ],
          ),
        );
      }
      final tasks = bridge.hasScope(extension, profile, 'tasks.read')
          ? await core.repository.rows(
              "SELECT id,title,due_date,status FROM tasks WHERE deleted_at IS NULL AND status!='completed' AND instr(description,?)>0 ORDER BY created_at DESC LIMIT 20",
              ['[Fly customer: ${c.id}]'],
            )
          : <Json>[];
      check();
      return {
        'customer': {
          'id': c.id,
          'name': c.name,
          'version': c.version,
          'nextDate': c.nextFollowUpDate?.toIso8601String(),
        },
        'sources': sources,
        'tasks': tasks,
        'tasksRestricted': !bridge.hasScope(extension, profile, 'tasks.read'),
        'sourcesRestricted': !bridge.hasScope(
          extension,
          profile,
          'chat.messages.read',
        ),
        'taskScope': 'Only explicitly customer-linked tasks; unrelated tasks are never guessed',
      };
    }
    if (view == 'preview') {
      final spec = _spec(body), state = await _state(spec, extension, profile);
      check();
      _plans.removeWhere((_, p) => p.expires.isBefore(DateTime.now()));
      if (_plans.length >= 32) throw const AiFailure('ACTION_PREVIEW_LIMIT');
      final id = const Uuid().v4(),
          expires = DateTime.now().add(const Duration(minutes: 5));
      _plans[id] = (
        data: spec,
        stamp: chatHash(state),
        principal: principal,
        grant: grant,
        expires: expires,
      );
      return {
        'previewId': id,
        'expires': expires.toUtc().toIso8601String(),
        'data': spec,
        'customer': state['customer'],
        'sources': state['sources'],
        'writes': [
          if (spec['type'] == 'capture')
            spec['existingCustomerId'] == null
                ? 'Create a new customer and source note'
                : 'Add a source note to the chosen existing customer; do not overwrite fields',
          if (spec['note'] != null) 'Add customer note',
          if (spec['requirement'] != null)
            'Add confirmed requirements with original chat references',
          if (spec['communication'] != null) 'Record completed communication',
          if (spec['schedule'] != null)
            'Set next follow-up date (not a completed follow-up)',
          if (spec['task'] != null) 'Create one independent follow-up task',
        ],
      };
    }
    memoryKeys(body, {'previewId', 'commandId', 'confirmed'});
    if (body['confirmed'] != true) {
      throw const AiFailure('ACTION_CONFIRM_REQUIRED');
    }
    final command = _text(body['commandId'], max: 40);
    validateAiId(command);
    final hash = chatHash([principal, body['previewId']]);
    final previewReceipt = const Uuid().v5(
      '6ba7b811-9dad-11d1-80b4-00c04fd430c8',
      'fly-browser-preview:$principal:${body['previewId']}',
    );
    Future<void> saveReceipt(String id, Json reply) => core.repository.execute(
      'INSERT INTO service_commands(command_id,request_hash,operation,result_json,created_at) VALUES(?,?,?,?,?)',
      [
        id,
        hash,
        'browser.actions.commit',
        jsonEncode(reply),
        DateTime.now().millisecondsSinceEpoch ~/ 1000,
      ],
    );
    return business.database.transaction(() async {
      check();
      var receipt = await core.repository.one(
        'SELECT * FROM service_commands WHERE command_id=?',
        [command],
      );
      final direct = receipt != null;
      receipt ??= await core.repository.one(
        'SELECT * FROM service_commands WHERE command_id=?',
        [previewReceipt],
      );
      if (receipt != null) {
        if (receipt['operation'] != 'browser.actions.commit' ||
            receipt['request_hash'] != hash) {
          throw const AiFailure('REQUEST_ID_REUSED');
        }
        final result = jsonDecode(receipt['result_json'] as String) as Json;
        for (final scope in (result['requiredScopes'] as List).cast<String>()) {
          bridge.requireScope(extension, profile, scope);
        }
        if (result['context'] != null) {
          final ctx = result['context'] as Json;
          final bound = await BrowserChatBindings(business, bridge).handle(
            {
              'view': 'chat_lookup',
              'platform': chatPlatform(ctx['platform']),
              'account': ctx['account'],
              'conversation': ctx['conversation'],
            },
            extension,
            profile,
          );
          if (bound['version'] != ctx['bindingVersion'] ||
              (bound['customer'] as Json?)?['id'] != result['customerId']) {
            throw const AiFailure('ACTION_BINDING_CHANGED');
          }
        }
        if (!direct) await saveReceipt(command, result);
        return result;
      }
      final plan = _plans[body['previewId']];
      if (plan == null ||
          plan.principal != principal ||
          plan.grant != grant ||
          plan.expires.isBefore(DateTime.now())) {
        throw const AiFailure('ACTION_PREVIEW_EXPIRED');
      }
      final spec = plan.data, state = await _state(spec, extension, profile);
      if (chatHash(state) != plan.stamp) {
        throw const AiFailure('ACTION_SOURCE_CHANGED');
      }
      final customer = state['customer'] as Json?, data = <String, dynamic>{};
      String? target = spec['customerId'] as String?;
      String op = 'customer.quick';
      if (spec['type'] == 'capture') {
        final c = spec['capture'] as Json,
            note = 'Web source (user reviewed)\n${jsonEncode(c)}';
        target = spec['existingCustomerId'] as String?;
        if (target == null) {
          op = 'customer.capture';
          data.addAll({
            for (final k in [
              'name',
              'companyName',
              'country',
              'website',
              'email',
              'phone',
              'categoryId',
              'statusId',
              'source',
            ])
              k: c[k],
            'note': note,
          });
        } else {
          data.addAll({'expectedVersion': customer!['version'], 'note': note});
        }
      } else {
        data.addAll({
          'expectedVersion': customer!['version'],
          for (final k in ['note', 'communication', 'schedule'])
            if (spec[k] != null) k: spec[k],
        });
        if (spec['requirement'] != null) {
          data['note'] =
              'Confirmed customer requirements (user reviewed)\n${jsonEncode(spec['requirement'])}\nOriginal chat sources: ${jsonEncode(state['sources'])}${data['note'] == null ? '' : '\n${data['note']}'}';
        }
        if (spec['task'] != null) {
          final t = spec['task'] as Json;
          data['task'] = {
            'title': t['title'],
            'description': t['description'],
            'dueDate': t['date'],
            'importance': t['priority'] != 'normal',
            'urgency': t['priority'] == 'urgent',
          };
        }
      }
      check();
      final result = await business.command(
        commandId: const Uuid().v5(
          '6ba7b811-9dad-11d1-80b4-00c04fd430c8',
          'fly-browser-action:$principal:$command',
        ),
        operation: op,
        body: data,
        id: target,
      );
      final requiredScopes = [
        if (op == 'customer.capture') 'customers.create',
        if (data['note'] != null && op != 'customer.capture')
          'customers.notes.write',
        if (data['communication'] != null || data['schedule'] != null)
          'customers.followup.write',
        if (data['task'] != null) 'tasks.create',
      ];
      final reply = <String, dynamic>{
        ...result,
        'requiredScopes': requiredScopes,
        'principal': principal,
        'confirmed': true,
        'sent': 'unknown',
        if (spec['context'] != null) 'context': spec['context'],
      };
      check();
      await saveReceipt(command, reply);
      await saveReceipt(previewReceipt, reply);
      return reply;
    });
  }
}
