import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../local_service/business_read_repository.dart';
import '../../local_service/business_service.dart';
import '../ai_types.dart';
import '../memory/memory_types.dart';
import 'business_workflow_engine.dart';
import 'workflow_types.dart';

/// Desktop-only human approval. No model tool receives this writer. All state,
/// existing task command and the small receipt share the authoritative transaction.
class BusinessActionCenter {
  BusinessActionCenter(this.engine);
  final BusinessWorkflowEngine engine;
  final _previews = <String, Json>{};
  Future<Json> configuration() async {
    final r = await engine.core.repository.one(
      "SELECT json FROM ai_settings WHERE id='workflow.v1'",
    );
    return {
      'taskWritesEnabled': false,
      'inactiveDays': 30,
      'dueWeight': 100,
      'priorityWeight': 30,
      'inactiveWeight': 10,
      ...?r == null ? null : jsonDecode(r['json'] as String) as Json,
    };
  }

  Future<Json> configure(Json body) async {
    workflowKeys(body, {
      'taskWritesEnabled',
      'inactiveDays',
      'dueWeight',
      'priorityWeight',
      'inactiveWeight',
    });
    if (body.containsKey('taskWritesEnabled') &&
        body['taskWritesEnabled'] is! bool) {
      throw const AiFailure('INVALID_WORKFLOW');
    }
    for (final key in [
      'inactiveDays',
      'dueWeight',
      'priorityWeight',
      'inactiveWeight',
    ]) {
      if (body[key] != null &&
          (body[key] is! int ||
              (body[key] as int) < (key == 'inactiveDays' ? 1 : 0) ||
              (body[key] as int) > (key == 'inactiveDays' ? 3660 : 500))) {
        throw const AiFailure('INVALID_WORKFLOW');
      }
    }
    final next = {...await configuration(), ...body};
    await engine.core.repository.execute(
      "INSERT INTO ai_settings(id,json) VALUES('workflow.v1',?) ON CONFLICT(id) DO UPDATE SET json=excluded.json",
      [jsonEncode(next)],
    );
    _previews.clear();
    return configuration();
  }

  Future<(Json, Json, Json)> _load(String jobId, String actionId) async {
    final row = await engine.core.repository.job(jobId);
    if (row == null) throw const AiFailure('NOT_FOUND');
    final options = engine.options(row), meta = options['workflow'] as Json?;
    final who = await engine.core.memory.identity();
    if (meta == null ||
        meta['workspaceId'] != who['workspace'] ||
        meta['localUserId'] != who['user']) {
      throw const AiFailure('NOT_FOUND');
    }
    final action = (meta['actions'] as List)
        .cast<Json>()
        .where((a) => a['id'] == actionId)
        .firstOrNull;
    if (action == null) throw const AiFailure('NOT_FOUND');
    return (row, options, action);
  }

  Future<void> _current(Json row, Json action) async {
    final meta = engine.options(row)['workflow'] as Json;
    if (DateTime.parse(meta['expiresAt'] as String).isBefore(DateTime.now())) {
      throw const AiFailure('WORKFLOW_ACTION_EXPIRED');
    }
    if (!await engine.valid(row, forAction: true)) {
      throw const AiFailure('WORKFLOW_ACTION_STALE');
    }
    final customerId = action['customerId'] as String?;
    if (customerId != null &&
        await engine.core.business.service.customer(customerId) == null) {
      throw const AiFailure('WORKFLOW_ACTION_STALE');
    }
  }

  Future<Json> preview(Json body) async {
    workflowKeys(body, {'jobId', 'actionId', 'expectedVersion', 'draft'});
    final jobId = workflowText(body['jobId'], max: 40),
        actionId = workflowText(body['actionId'], max: 40);
    final (row, _, action) = await _load(jobId, actionId);
    if (action['version'] != body['expectedVersion'] ||
        !{'proposed', 'failed'}.contains(action['state'])) {
      throw const AiFailure('WORKFLOW_ACTION_VERSION_CONFLICT');
    }
    await _current(row, action);
    if (body['draft'] != null && body['draft'] is! Json) {
      throw const AiFailure('INVALID_WORKFLOW');
    }
    final draft = validateActionDraft(
      body['draft'] as Json? ?? action['draft'] as Json,
    );
    final id = const Uuid().v4();
    final now = DateTime.now();
    _previews.removeWhere(
      (_, p) => DateTime.parse(p['expiresAt'] as String).isBefore(now),
    );
    while (_previews.length >= 32) {
      _previews.remove(_previews.keys.first);
    }
    final value = <String, dynamic>{
      'approvalPreview': id,
      'jobId': jobId,
      'actionId': actionId,
      'expectedVersion': action['version'],
      'draft': draft,
      'customerId': action['customerId'],
      'expiresAt': now.add(const Duration(minutes: 2)).toIso8601String(),
      'sourceAnalysis': jobId,
      'operation': 'task.create',
      'destination': 'inbox',
      'writesEnabled': (await configuration())['taskWritesEnabled'] == true,
    };
    _previews[id] = value;
    return jsonDecode(jsonEncode(value)) as Json;
  }

  Future<Json> mutate(Json body) async {
    try {
      return await _mutate(body);
    } on BusinessFailure catch (failure) {
      // Task creation was rolled back, including its receipt. Persist a small
      // failure state in a new transaction; a user must explicitly retry.
      if (body['operation'] != 'execute' || body['confirmed'] != true) rethrow;
      return engine.core.repository.database.transaction(() async {
        final (_, options, action) = await _load(
          body['jobId'] as String,
          body['actionId'] as String,
        );
        if (action['version'] != body['expectedVersion'] ||
            action['state'] == 'executed') {
          throw BusinessFailure(failure.code, status: failure.status);
        }
        action.addAll({
          'state': 'failed',
          'error': failure.code,
          'version': (action['version'] as int) + 1,
        });
        await engine.core.repository.execute(
          'UPDATE ai_jobs SET options_json=? WHERE id=?',
          [jsonEncode(options), body['jobId']],
        );
        final result = <String, dynamic>{
          'state': 'failed',
          'error': failure.code,
          'actionId': action['id'],
        };
        final hash = BusinessReadRepository.fingerprint([
          for (final k in body.keys.toList()..sort()) [k, body[k]],
        ]);
        await engine.core.repository.execute(
          'INSERT INTO service_commands(command_id,request_hash,operation,result_json,created_at) VALUES(?,?,?,?,?)',
          [
            body['commandId'],
            hash,
            'workflow.action.execute',
            jsonEncode(result),
            DateTime.now().millisecondsSinceEpoch,
          ],
        );
        return result;
      });
    }
  }

  Future<Json> _mutate(Json body) async {
    workflowKeys(body, {
      'commandId',
      'jobId',
      'actionId',
      'expectedVersion',
      'operation',
      'approvalPreview',
      'confirmed',
      'feedback',
      'experience',
    });
    final commandId = workflowText(body['commandId'], max: 40);
    // Existing service's UUID constraint, checked here before a receipt can be saved.
    if (!RegExp(r'^[a-fA-F0-9]{8}(?:-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}$')
        .hasMatch(commandId)) {
      throw const AiFailure('INVALID_WORKFLOW');
    }
    final jobId = workflowText(body['jobId'], max: 40),
        actionId = workflowText(body['actionId'], max: 40);
    final operation = body['operation'];
    if (!{
      'execute',
      'reject',
      'cancel',
      'feedback',
      'experience',
    }.contains(operation)) {
      throw const AiFailure('INVALID_WORKFLOW');
    }
    if (body['confirmed'] != true) {
      throw const AiFailure('WORKFLOW_CONFIRMATION_REQUIRED');
    }
    final repo = engine.core.repository;
    final requestHash = BusinessReadRepository.fingerprint([
      for (final k in body.keys.toList()..sort()) [k, body[k]],
    ]);
    return repo.database.transaction(() async {
      final old = await repo.one(
        'SELECT request_hash,result_json FROM service_commands WHERE command_id=?',
        [commandId],
      );
      if (old != null) {
        if (old['request_hash'] != requestHash) {
          throw const AiFailure('REQUEST_ID_REUSED');
        }
        return jsonDecode(old['result_json'] as String) as Json;
      }
      final (row, options, action) = await _load(jobId, actionId);
      Json result;
      // Distinct double-click request IDs still return the same actual task.
      if (operation == 'execute' && action['state'] == 'executed') {
        result = {
          'state': 'executed',
          'taskId': action['taskId'],
          'actionId': actionId,
        };
      } else {
        if (action['version'] != body['expectedVersion']) {
          throw const AiFailure('WORKFLOW_ACTION_VERSION_CONFLICT');
        }
        final state = action['state'];
        if (operation == 'execute') {
          if (!{'proposed', 'failed'}.contains(state)) {
            throw const AiFailure('WORKFLOW_ACTION_VERSION_CONFLICT');
          }
          if ((await configuration())['taskWritesEnabled'] != true) {
            throw const AiFailure('WORKFLOW_WRITE_PERMISSION_REQUIRED');
          }
          final approval = _previews[body['approvalPreview']];
          if (approval == null ||
              approval['jobId'] != jobId ||
              approval['actionId'] != actionId ||
              approval['expectedVersion'] != action['version'] ||
              DateTime.parse(approval['expiresAt'] as String)
                  .isBefore(DateTime.now())) {
            throw const AiFailure('WORKFLOW_APPROVAL_EXPIRED');
          }
          await _current(row, action);
          final draft = validateActionDraft(approval['draft'] as Json);
          action['state'] = 'approved';
          action['confirmedAt'] = DateTime.now().toUtc().toIso8601String();
          final description =
              '${draft['description']}\n预期成果：${draft['expectedOutcome']}\n完成标准：${draft['completionCriteria']}'
              '\nFly AI 来源分析：$jobId；行动：$actionId${action['customerId'] == null ? '' : '；客户：${action['customerId']}'}';
          final task = await engine.core.business.service.command(
            commandId: const Uuid().v4(),
            operation: 'task.create',
            body: {
              'title': draft['title'],
              'description': description,
              'listId': 'inbox',
              'dueDate': draft['dueDate'],
              'importance': draft['priority'] == 'high',
              'urgency': false,
            },
          );
          action.addAll({
            'state': 'executed',
            'taskId': task['id'],
            'draft': draft,
            'result': 'task.created',
            'error': null,
          });
          // Only our own transaction can explain these source changes. Keep the
          // immutable analysis sources, and a separate action-only baseline;
          // never present the old analysis as an updated reusable result.
          final business = options['business'] as Json?;
          if (business != null) {
            final hashes = <dynamic>[];
            for (final call in (business['calls'] as List).cast<Json>()) {
              final snapshot = await engine.core.business.service
                  .readForAi(
                    call['tool'] as String,
                    call['parameters'] as Json,
                    DateTime.now(),
                  )
                  .timeout(const Duration(seconds: 3));
              hashes.add(snapshot['snapshotHash']);
            }
            (options['workflow'] as Json)['localExecutionBaseline'] = hashes;
          }
          result = {
            'state': 'executed',
            'taskId': task['id'],
            'actionId': actionId,
          };
        } else if (operation == 'reject' || operation == 'cancel') {
          if (!{'proposed', 'failed'}.contains(state)) {
            throw const AiFailure('WORKFLOW_ACTION_VERSION_CONFLICT');
          }
          action['state'] = operation == 'reject' ? 'rejected' : 'cancelled';
          result = {'state': action['state'], 'actionId': actionId};
        } else {
          if (state != 'executed') {
            throw const AiFailure('WORKFLOW_ACTION_VERSION_CONFLICT');
          }
          final task = await engine.core.business.service.task(
            action['taskId'] as String,
          );
          if (task == null) throw const AiFailure('WORKFLOW_ACTION_STALE');
          if (operation == 'feedback') {
            final feedback = workflowText(body['feedback'], max: 4000);
            action['feedback'] = feedback;
            action['feedbackAt'] = DateTime.now().toUtc().toIso8601String();
            result = {
              'state': state,
              'actionId': actionId,
              'feedbackSaved': true,
            };
          } else {
            if (action['memoryId'] != null) {
              return {'memoryId': action['memoryId'], 'actionId': actionId};
            }
            final text = workflowText(body['experience'], max: 4000);
            final who = await engine.core.memory.identity();
            final original = options['business'] as Json?;
            await engine.core.memory.requireEnabled();
            final taskEvidence = await engine.core.business.service.readForAi(
              'search_tasks',
              {'id': task['id']},
              DateTime.now(),
            );
            final refs = <Json>[
              for (final source in taskEvidence['sources'] as List)
                {
                  'call': {
                    'tool': 'search_tasks',
                    'parameters': {'id': task['id']},
                  },
                  'source': source,
                  'permissions': ['tasks'],
                },
            ];
            if (action['customerId'] != null) {
              final evidence = await engine.core.business.service.readForAi(
                'get_customer_profile',
                {'id': action['customerId']},
                DateTime.now(),
              );
              if ((evidence['sources'] as List).isEmpty) {
                throw const AiFailure('WORKFLOW_ACTION_STALE');
              }
              refs.addAll([
                for (final source in evidence['sources'] as List)
                  {
                    'call': {
                      'tool': 'get_customer_profile',
                      'parameters': {'id': action['customerId']},
                    },
                    'source': source,
                    'permissions': ['customers'],
                  },
              ]);
            }
            final memory = await engine.core.memory.insert(
              memoryDraft({
                'type': 'experience',
                'subjectType': 'user',
                'subjectId': who['user'],
                'semanticKey': 'action.$actionId',
                'title': '业务行动经验（待验证）',
                'content': text,
                'knowledgeType': 'suggestion',
                'validUntil': null,
                'permissions': <String>{
                  'memory',
                  'tasks',
                  'notes',
                  ...?(original?['permissions'] as List?)?.cast<String>(),
                }.toList(),
              }),
              confirmation: 'proposed',
              refs: refs,
              origin: {
                'manual': false,
                'userSubmitted': true,
                'workflowJob': jobId,
                'actionId': actionId,
                'taskId': task['id'],
                'userFeedback': action['feedback'],
                'memoryRefs':
                    (options['memory'] as Json?)?['usedMemoryIds'] ?? [],
                'notVerifiedOutcome': true,
              },
            );
            action['memoryId'] = memory['id'];
            result = {
              'state': state,
              'actionId': actionId,
              'memoryId': memory['id'],
            };
          }
        }
        action['version'] = (action['version'] as int) + 1;
        final meta = options['workflow'] as Json;
        meta['version'] = (meta['version'] as int) + 1;
        await repo.execute('UPDATE ai_jobs SET options_json=? WHERE id=?', [
          jsonEncode(options),
          jobId,
        ]);
      }
      await repo.execute(
        'INSERT INTO service_commands(command_id,request_hash,operation,result_json,created_at) VALUES(?,?,?,?,?)',
        [
          commandId,
          requestHash,
          'workflow.action.$operation',
          jsonEncode(result),
          DateTime.now().millisecondsSinceEpoch,
        ],
      );
      return result;
    });
  }

  Future<Json> detail(String jobId) async {
    final row = await engine.core.repository.job(jobId);
    if (row == null || engine.options(row)['workflow'] == null) {
      throw const AiFailure('NOT_FOUND');
    }
    final meta = engine.options(row)['workflow'] as Json;
    final tasks = <String, dynamic>{};
    for (final action in (meta['actions'] as List).cast<Json>()) {
      if (action['taskId'] != null) {
        tasks[action['id'] as String] = await engine.core.business.service.task(
          action['taskId'] as String,
        );
      }
    }
    return {
      'job': engine.core.publicJob(row),
      'validForUse': await engine.valid(row, forAction: true),
      'linkedTasks': tasks,
      'writes': await configuration(),
    };
  }
}
