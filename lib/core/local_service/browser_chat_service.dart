import '../chat/chat_platform.dart';

import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../ai/ai_core.dart';
import '../ai/ai_types.dart';
import '../ai/memory/memory_types.dart';
import '../chat/chat_repository.dart';
import '../chat/chat_analysis.dart';
import '../chat/chat_background.dart';
import 'browser_bridge.dart';
import 'browser_analysis_management.dart';
import 'browser_chat_bindings.dart';
import 'business_service.dart';

/// This facade is the browser's only access to chat/AI/memory. It cannot accept
/// arbitrary prompts, SQL, paths, memory subject IDs or another principal's jobs.
final class BrowserChatService {
  BrowserChatService(this.core, this.business, this.bridge)
    : store = ChatRepository(core.repository),
      analysis = ChatAnalysis(core);
  final AiCore core;
  final LocalBusinessService business;
  final BrowserBridge bridge;
  final ChatRepository store;
  final ChatAnalysis analysis;
  static const views = {
    ...BrowserAnalysisManagement.views,
    'chat_sources',
    'chat_channels',
    'history_status',
    'history_messages',
    'history_save',
    'history_delete',
    'analysis_models',
    'analysis_preview',
    'analysis_start',
    'analysis_job',
    'analysis_history',
    'analysis_cancel',
    'analysis_delete',
    'chat_memories',
    'chat_memory_update',
    'chat_customer',
    'background_get',
    'background_save',
  };

  void checkScope(Object? view, String extension, String profile) {
    for (final scope in [
      'customers.read',
      'chat.bindings.read',
      switch (view) {
        'prompt_save' => 'chat.analysis.invoke',
        'analysis_usage' ||
        'analysis_compare' ||
        'prompt_get' => 'chat.analysis.read',
        'followup_create' => 'tasks.create',
        'background_get' || 'background_save' => 'customers.notes.write',
        'history_save' => 'chat.messages.write',
        'history_delete' => 'chat.messages.write',
        'analysis_preview' ||
        'analysis_start' ||
        'analysis_cancel' => 'chat.analysis.invoke',
        'analysis_job' ||
        'analysis_history' ||
        'analysis_delete' => 'chat.analysis.read',
        'chat_memories' => 'memory.read',
        'chat_memory_update' => 'memory.confirm',
        'chat_customer' => 'customers.read',
        _ => 'chat.messages.read',
      },
    ]) {
      bridge.requireScope(extension, profile, scope);
    }
    if (view == 'history_save') {
      bridge.requireScope(extension, profile, 'chat.capture');
    }
    if (view == 'analysis_delete') {
      bridge.requireScope(extension, profile, 'chat.messages.write');
    }
    if (view == 'analysis_start' || view == 'analysis_preview') {
      bridge.requireScope(extension, profile, 'chat.analysis.read');
      bridge.requireScope(extension, profile, 'chat.messages.read');
    }
  }

  Future<Json> handle(Json args, String extension, String profile) async {
    memoryKeys(args, {
      'view',
      'platform',
      'account',
      'conversation',
      'bindingVersion',
      'payload',
    });
    final platform = chatPlatform(args['platform']);
    final view = args['view'];
    if (!views.contains(view)) throw const AiFailure('CHAT_INVALID');
    checkScope(view, extension, profile);
    final identities = {
      'platform': platform,
      'account': args['account'],
      'conversation': args['conversation'],
    };
    Future<Json> binding() => BrowserChatBindings(
      business,
      bridge,
    ).handle({'view': 'chat_lookup', ...identities}, extension, profile);
    final bound = await binding();
    if (bound['missingCustomer'] == true) {
      throw const AiFailure('CHAT_CUSTOMER_DELETED');
    }
    final customer = (bound['customer'] ?? bound['contact']) as Json?;
    final crmId = (bound['customer'] as Json?)?['id'] as String?;
    if (customer == null || args['bindingVersion'] != bound['version']) {
      throw const AiFailure('CHAT_BINDING_REQUIRED');
    }
    final grant = bridge.grantRevision(extension, profile);
    Future<void> check() async {
      checkScope(view, extension, profile);
      if (grant != bridge.grantRevision(extension, profile)) {
        throw const AiFailure('CHAT_AUTHORIZATION_CHANGED');
      }
      final live = await binding();
      if (live['version'] != bound['version'] ||
          ((live['customer'] ?? live['contact']) as Json?)?['id'] !=
              customer['id']) {
        throw const AiFailure('CHAT_BINDING_CHANGED');
      }
    }

    final who = await core.memory.identity();
    final c = await store.conversation(
      platform: platform,
      workspace: who['workspace'] as String,
      user: who['user'] as String,
      principal: '$extension:$profile',
      account: args['account'] as String,
      identity: args['conversation'] as String,
      customer: crmId,
      binding: bound['version'] as int,
    );
    final body = chatJson(args['payload'] ?? <String, dynamic>{});
    if (view == 'analysis_compare') {
      for (final field in ['left', 'right']) {
        final job = body[field] is String
            ? await core.repository.job(body[field] as String)
            : null;
        final meta = job == null
            ? null
            : (jsonDecode(job['options_json'] as String) as Json)['chat']
                  as Json?;
        if ((meta?['context'] as Json?)?['useMemory'] == true) {
          bridge.requireScope(extension, profile, 'memory.read');
        }
      }
    }
    if (BrowserAnalysisManagement.views.contains(view)) {
      final result = await BrowserAnalysisManagement(
        core,
        business,
      ).handle(view as String, body, c, customer, check);
      await check();
      return result;
    }
    if (crmId == null &&
        {
          'chat_memories',
          'chat_memory_update',
          'chat_customer',
          'chat_channels',
        }.contains(view)) {
      await check();
      if (view == 'chat_channels') return {'items': <Json>[]};
      if (view == 'chat_memories') return {'items': <Json>[], 'total': 0};
      if (view == 'chat_customer') {
        return {
          'customer': customer,
          'followupsRestricted': true,
          'ordersRestricted': true,
          'followups': <Json>[],
          'orders': <Json>[],
        };
      }
      throw const AiFailure('CHAT_CRM_REQUIRED');
    }
    Json result;
    switch (view) {
      case 'chat_sources':
        memoryKeys(body, {'ids'});
        final ids = body['ids'];
        if (ids is! List ||
            ids.isEmpty ||
            ids.length > 3 ||
            ids.any((id) => id is! String || id.length > 128)) {
          throw const AiFailure('CHAT_INVALID');
        }
        final sources = <Json>[];
        for (final id in ids) {
          final row = await core.repository.one(
            "SELECT m.id,m.revision,m.json,c.platform,c.account_scope,c.identity FROM chat_messages m JOIN chat_conversations c ON c.id=m.conversation_id WHERE m.id=? AND m.lifecycle!='deleted' AND c.blocked=0 AND c.workspace_id=? AND c.user_id=? AND c.principal=? AND ${crmId == null ? 'c.id=?' : 'c.customer_id=?'}",
            [
              id,
              who['workspace'],
              who['user'],
              '$extension:$profile',
              crmId ?? c['id'] as String,
            ],
          );
          if (row == null) continue;
          final sourceBinding = await BrowserChatBindings(business, bridge)
              .handle(
                {
                  'view': 'chat_lookup',
                  'platform': row['platform'],
                  'account': row['account_scope'],
                  'conversation': row['identity'],
                },
                extension,
                profile,
              );
          if (((sourceBinding['customer'] ?? sourceBinding['contact'])
                  as Json?)?['id'] !=
              customer['id']) {
            continue;
          }
          sources.add({
            'id': row['id'],
            'revision': row['revision'],
            'platform': row['platform'],
            'message': jsonDecode(row['json'] as String),
          });
        }
        await check();
        result = {'items': sources};
      case 'chat_channels':
        memoryKeys(body, {});
        final rows = await core.repository.rows(
          'SELECT DISTINCT platform,account_scope,identity FROM chat_conversations WHERE workspace_id=? AND user_id=? AND principal=? AND customer_id=? LIMIT 50',
          [
            who['workspace'],
            who['user'],
            '$extension:$profile',
            customer['id'],
          ],
        );
        final channels = <Json>[];
        for (final row in rows) {
          final boundChannel = await BrowserChatBindings(business, bridge)
              .handle(
                {
                  'view': 'chat_lookup',
                  'platform': row['platform'],
                  'account': row['account_scope'],
                  'conversation': row['identity'],
                },
                extension,
                profile,
              );
          if ((boundChannel['customer'] as Json?)?['id'] == customer['id']) {
            channels.add({
              'platform': row['platform'],
              'bindingVersion': boundChannel['version'],
            });
          }
          if (channels.length == 20) break;
        }
        await check();
        result = {'items': channels};
      case 'background_get':
        memoryKeys(body, {});
        result = await ChatBackground(core.repository).read(c);
      case 'background_save':
        result = await ChatBackground(core.repository).save(c, body, check);
      case 'history_status':
        memoryKeys(body, {});
        result = {
          'conversationId': c['id'],
          ...await store.status(c['id'] as String),
        };
      case 'history_messages':
        memoryKeys(body, {'offset', 'limit', 'ids'});
        final offset = body['offset'] ?? 0, limit = body['limit'] ?? 20;
        if (offset is! int ||
            offset < 0 ||
            offset > 100000 ||
            limit is! int ||
            limit < 1 ||
            limit > 30) {
          throw const AiFailure('CHAT_INVALID');
        }
        final ids = body['ids'];
        if (ids != null &&
            (ids is! List ||
                ids.isEmpty ||
                ids.length > 3 ||
                ids.any((id) => id is! String || id.length > 128))) {
          throw const AiFailure('CHAT_INVALID');
        }
        final messages = ids == null
            ? await store.messages(
                c['id'] as String,
                limit: limit,
                offset: offset,
              )
            : await core.repository.rows(
                "SELECT * FROM chat_messages WHERE conversation_id=? AND lifecycle!='deleted' AND id IN (${List.filled((ids as List).length, '?').join(',')})",
                [c['id'] as String, ...ids.cast<String>()],
              );
        result = {
          'items': [
            for (final row in messages)
              {
                'id': row['id'],
                'revision': row['revision'],
                'message': jsonDecode(row['json'] as String),
              },
          ],
          'offset': offset,
        };
      case 'history_save':
        result = await store.save(c, body, check);
      case 'analysis_models':
        memoryKeys(body, {});
        final config = await core.configuration();
        result = {
          'providers': [
            for (final p in (config['providers'] as List).cast<Json>())
              {
                'id': p['id'],
                'baseUrl': p['baseUrl'],
                'enabled': p['enabled'],
                'hasKey': p['hasKey'],
              },
          ],
          'models': config['models'],
          'copilotTasks': [
            'quick_reply',
            'smart_analysis',
            'deep_analysis',
            'incremental_analysis',
          ],
        };
      case 'analysis_preview':
        if (body['useMemory'] == true) {
          bridge.requireScope(extension, profile, 'memory.read');
        }
        result = await analysis.prepare(c, body, check);
      case 'analysis_start':
        result = await analysis.start(c, body, check);
      case 'analysis_job':
      case 'analysis_cancel':
      case 'analysis_delete':
        memoryKeys(body, {'jobId', if (view == 'analysis_delete') 'confirmed'});
        final id = memoryText(body['jobId'], max: 40);
        final job = await ownedJob(id, c);
        if (view == 'analysis_cancel') core.cancel(id);
        if (view == 'analysis_delete') {
          if (body['confirmed'] != true ||
              {'queued', 'running'}.contains(job['status'])) {
            throw const AiFailure('CHAT_CONFIRM_REQUIRED');
          }
          await _deleteAnalysis(id);
          result = {'deleted': true};
        } else {
          result = await publicJob(job, c, extension, profile);
        }
      case 'analysis_history':
        memoryKeys(body, {});
        final jobs = await core.repository.rows(
          "SELECT * FROM ai_jobs WHERE json_extract(options_json,'\$.chat.conversationId')=? ORDER BY created_at DESC LIMIT 30",
          [c['id'] as String],
        );
        result = {
          'items': [
            for (final job in jobs)
              {
                for (final key in [
                  'id',
                  'status',
                  'created_at',
                  'error',
                  'cost',
                  'currency',
                  'usage_json',
                  'provider',
                  'model',
                ])
                  key: job[key],
              },
          ],
        };
      case 'chat_memories':
        memoryKeys(body, {'offset'});
        if (body['offset'] != null &&
            (body['offset'] is! int || (body['offset'] as int) < 0)) {
          throw const AiFailure('CHAT_INVALID');
        }
        await core.memory.requireEnabled();
        result = await core.memory.list({
          'subjectType': 'customer',
          'subjectId': customer['id'],
          'limit': 3,
          'offset': body['offset'] ?? 0,
        });
        for (final item in (result['items'] as List).cast<Json>()) {
          item['sources'] = await core.memory.sources(item['id'] as String);
        }
      case 'chat_memory_update':
        memoryKeys(body, {
          'id',
          'action',
          'expectedVersion',
          'commandId',
          'confirmed',
          'draft',
          'replaces',
          'reason',
        });
        if (body['confirmed'] != true ||
            !{
              'confirm',
              'edit',
              'reject',
              'stale',
              'resolve',
              'archive',
              'delete',
            }.contains(body['action'])) {
          throw const AiFailure('CHAT_CONFIRM_REQUIRED');
        }
        final item = await core.memory.item(memoryText(body['id'], max: 128));
        if (item['subject_type'] != 'customer' ||
            item['subject_id'] != customer['id']) {
          throw const AiFailure('CHAT_NOT_FOUND');
        }
        if (body['draft'] != null &&
            ((body['draft'] as Map)['subjectId'] != customer['id'] ||
                (body['draft'] as Map)['subjectType'] != 'customer')) {
          throw const AiFailure('CHAT_INVALID');
        }
        result = await core.memory.mutate(body);
      case 'chat_customer':
        memoryKeys(body, {});
        final readFollowups = bridge.hasScope(
          extension,
          profile,
          'customers.followups.read',
        );
        final readOrders = bridge.hasScope(extension, profile, 'orders.read');
        final activities = readFollowups
            ? await business.readForAi('get_customer_activity', {
                'id': customer['id'],
                'limit': 5,
                'offset': 0,
              }, DateTime.now())
            : null;
        final orders = readOrders
            ? await business.readForAi('search_orders', {
                'customerId': customer['id'],
                'limit': 5,
                'offset': 0,
              }, DateTime.now())
            : null;
        result = {
          'customer': customer,
          'followupsRestricted': !readFollowups,
          'ordersRestricted': !readOrders,
          'followups': [
            for (final item
                in (activities?['items'] as List? ?? const []).cast<Json>())
              {
                for (final field in [
                  'id',
                  'followed_up_at',
                  'content',
                  'next_action',
                  'next_follow_up_date',
                ])
                  field:
                      item[field] is String &&
                          (item[field] as String).length > 2000
                      ? '${(item[field] as String).substring(0, 2000)}…'
                      : item[field],
              },
          ],
          'orders': [
            for (final item
                in (orders?['items'] as List? ?? const []).cast<Json>())
              {
                for (final field in [
                  'id',
                  'order_number',
                  'status',
                  'delivery_date',
                ])
                  field: item[field],
              },
          ],
        };
      case 'history_delete':
        if (body['deleteDerivedMemories'] == true) {
          bridge.requireScope(extension, profile, 'memory.confirm');
        }
        result = await remove(c, body, check);
      default:
        throw const AiFailure('CHAT_INVALID');
    }
    await check();
    return result;
  }

  Future<Json> ownedJob(String id, Json c) async {
    final row = await core.repository.job(id);
    final meta = row == null
        ? null
        : (jsonDecode(row['options_json'] as String) as Json)['chat'] as Json?;
    if (meta?['conversationId'] != c['id'] ||
        meta?['principal'] != c['principal']) {
      throw const AiFailure('CHAT_NOT_FOUND');
    }
    return row!;
  }

  Future<Json> publicJob(
    Json job,
    Json c,
    String extension,
    String profile,
  ) async {
    final meta =
        (jsonDecode(job['options_json'] as String) as Json)['chat'] as Json;
    Json? parsed;
    var valid = false;
    if ((meta['context'] as Json)['useMemory'] == true) {
      bridge.requireScope(extension, profile, 'memory.read');
    }
    if (job['status'] == 'succeeded') {
      try {
        await analysis.authorize(meta, () async {});
        parsed = analysis.parse(job['content'] as String, meta);
        valid = true;
      } catch (_) {
        try {
          await analysis.authorize(meta, () async {}, historical: true);
          parsed = analysis.parse(job['content'] as String, meta);
        } catch (_) {}
      }
    }
    return {
      for (final k in [
        'id',
        'status',
        'error',
        'usage_json',
        'cost',
        'currency',
        'duration_ms',
        'created_at',
      ])
        k: job[k],
      'valid': valid,
      'historical': !valid && parsed != null,
      'invalidReason': valid ? null : 'Sources, permissions, binding or context changed; failed jobs may have incurred cost',
      'result': parsed,
      if (parsed != null && meta['task'] != null)
        'intelligence': jsonDecode(job['content'] as String),
      'task': meta['task'],
      'sources': meta['sources'],
      'customerId': c['customer_id'],
      'conversationId': c['id'],
    };
  }

  Future<void> _deleteAnalysis(String job) async {
    core.cancel(job);
    final row = await core.repository.job(job);
    final meta = row == null
        ? null
        : (jsonDecode(row['options_json'] as String) as Json)['chat'] as Json?;
    if (row != null && meta != null) {
      final conversation = await core.repository.one(
        'SELECT workspace_id,user_id FROM chat_conversations WHERE id=?',
        [meta['conversationId'] as String],
      );
      if (conversation != null) {
        final receipt = {
          ...conversation,
          'principal': meta['principal'],
          'taskId': (meta['task'] as Json?)?['id'] ?? 'legacy',
          for (final field in [
            'status',
            'created_at',
            'usage_json',
            'cost',
            'currency',
            'duration_ms',
          ])
            field: row[field],
        };
        await core.repository.execute(
          'INSERT OR IGNORE INTO app_settings(key,value,updated_at) VALUES(?,?,?)',
          [
            'copilot.usage.$job',
            jsonEncode(receipt),
            DateTime.now().millisecondsSinceEpoch ~/ 1000,
          ],
        );
      }
    }
    await core.repository.execute(
      'DELETE FROM chat_analysis_checkpoints WHERE job_id=?',
      [job],
    );
    await core.repository.execute(
      "UPDATE ai_jobs SET content='',options_json='{}',status='deleted' WHERE id=?",
      [job],
    );
    await core.repository.execute(
      "UPDATE ai_messages SET content='' WHERE request_id=?",
      [job],
    );
  }

  Future<Json> remove(
    Json c,
    Json body,
    Future<void> Function() check,
  ) => core.repository.database.transaction(() async {
    memoryKeys(body, {
      'confirmed',
      'messageIds',
      'all',
      'deleteDerivedMemories',
    });
    if (body['confirmed'] != true) {
      throw const AiFailure('CHAT_CONFIRM_REQUIRED');
    }
    final ids = body['messageIds'];
    if (body['all'] != true &&
        (ids is! List ||
            ids.isEmpty ||
            ids.length > 100 ||
            ids.any((id) => id is! String))) {
      throw const AiFailure('CHAT_INVALID');
    }
    final rows = await core.repository.rows(
      "SELECT id FROM chat_messages WHERE conversation_id=? AND lifecycle!='deleted'",
      [c['id'] as String],
    );
    final selected = rows
        .where((r) => body['all'] == true || (ids as List).contains(r['id']))
        .toList();
    await check();
    for (final row in selected) {
      final id = row['id'] as String;
      // Invalidate dependent jobs before erasing sources. No hidden reimport.
      final jobs = await core.repository.rows(
        'SELECT job_id FROM chat_analysis_sources WHERE message_id=?',
        [id],
      );
      // Also include active or failed jobs, which have not advanced any cursor.
      final active = await core.repository.rows(
        "SELECT id AS job_id FROM ai_jobs WHERE json_extract(options_json,'\$.chat.conversationId')=? OR json_extract(options_json,'\$.quick.conversationId')=?",
        [c['id'] as String, c['id'] as String],
      );
      for (final job in {
        ...jobs.map((j) => j['job_id'] as String),
        ...active.map((j) => j['job_id'] as String),
      }) {
        await _deleteAnalysis(job);
      }
      final refs = await core.repository.rows(
        "SELECT memory_id FROM memory_sources WHERE json_extract(json,'\$.source.module')='chat' AND json_extract(json,'\$.source.id')=?",
        [id],
      );
      for (final ref in refs) {
        if (body['deleteDerivedMemories'] == true) {
          await core.memory.mutate({
            'id': ref['memory_id'],
            'action': 'delete',
            'expectedVersion': (await core.memory.item(
              ref['memory_id'] as String,
            ))['version'],
            'commandId': const Uuid().v4(),
            'confirmed': true,
            'permanent': true,
          });
        } else {
          await core.repository.execute(
            "UPDATE memory_items SET lifecycle='stale',version=version+1 WHERE id=?",
            [ref['memory_id']],
          );
        }
      }
      await core.repository.execute(
        "UPDATE chat_messages SET json='{}',lifecycle='deleted',revision=revision+1 WHERE id=?",
        [id],
      );
      await core.repository.execute(
        "UPDATE chat_message_revisions SET json='{}' WHERE message_id=?",
        [id],
      );
    }
    await core.repository.execute(
      'UPDATE chat_conversations SET blocked=?,version=version+1 WHERE id=?',
      [body['all'] == true ? 1 : 0, c['id']],
    );
    await core.repository.execute(
      "UPDATE chat_capture_sessions SET json='{}',state='cancelled' WHERE conversation_id=?",
      [c['id']],
    );
    await core.repository.execute(
      'DELETE FROM chat_capture_checkpoints WHERE conversation_id=?',
      [c['id']],
    );
    await check();
    return {
      'deleted': selected.length,
      'localOnly': true,
      'backupsMayContainHistory': true,
    };
  });
}
