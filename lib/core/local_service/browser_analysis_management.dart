import 'dart:convert';

import '../ai/ai_core.dart';
import '../ai/ai_types.dart';
import '../ai/memory/memory_types.dart';
import '../chat/chat_analysis.dart';
import '../chat/chat_repository.dart';
import '../chat/copilot_preferences.dart';
import 'business_service.dart';

final class BrowserAnalysisManagement {
  const BrowserAnalysisManagement(this.core, this.business);
  final AiCore core;
  final LocalBusinessService business;
  static const views = {
    'analysis_usage',
    'analysis_compare',
    'prompt_get',
    'prompt_save',
    'followup_create',
  };
  Future<Json> handle(
    String view,
    Json body,
    Json c,
    Json contact,
    Future<void> Function() check,
  ) async {
    if (view == 'prompt_get') {
      memoryKeys(body, {'task'});
      return CopilotPreferences(core.repository)
          .public(memoryText(body['task'], max: 40));
    }
    if (view == 'prompt_save') {
      return CopilotPreferences(core.repository).save(body, check);
    }
    if (view == 'followup_create') {
      memoryKeys(body, {'preset', 'confirmed', 'commandId'});
      if (body['confirmed'] != true ||
          !{'3d', '1w', '2w', '1m'}.contains(body['preset'])) {
        throw const AiFailure('CHAT_CONFIRM_REQUIRED');
      }
      final command = memoryText(body['commandId'], max: 40);
      if (!RegExp(r'^[a-f0-9-]{32,40}$').hasMatch(command)) {
        throw const AiFailure('CHAT_INVALID');
      }
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final nextMonth = DateTime(today.year, today.month + 2, 0);
      final due = switch (body['preset']) {
        '3d' => today.add(const Duration(days: 3)),
        '1w' => today.add(const Duration(days: 7)),
        '2w' => today.add(const Duration(days: 14)),
        _ => DateTime(
          nextMonth.year,
          nextMonth.month,
          today.day.clamp(1, nextMonth.day),
        ),
      };
      return core.repository.database.transaction(() async {
        await check();
        final hash = chatHash([c['id'], body['preset']]);
        final old = await core.repository.one(
          'SELECT operation,request_hash,result_json FROM service_commands WHERE command_id=?',
          [command],
        );
        if (old != null) {
          if (old['operation'] != 'copilot.followup' ||
              old['request_hash'] != hash) {
            throw const AiFailure('REQUEST_ID_REUSED');
          }
          return chatJson(jsonDecode(old['result_json'] as String));
        }
        final task = await business.tasks.createTask(
          title: '跟进 ${contact['name']}',
          description: 'Fly Copilot · ${c['platform']}\n跟进目的：确认进展并准备下一步沟通。',
          dueDate: due,
        );
        final result = {
          'taskId': task.id,
          'due': due.toIso8601String().substring(0, 10),
          'confirmed': true,
        };
        await core.repository.execute(
          'INSERT INTO service_commands(command_id,request_hash,operation,result_json,created_at) VALUES(?,?,?,?,?)',
          [
            command,
            hash,
            'copilot.followup',
            jsonEncode(result),
            now.millisecondsSinceEpoch ~/ 1000,
          ],
        );
        return result;
      });
    }
    if (view == 'analysis_compare') {
      memoryKeys(body, {'left', 'right', 'section', 'offset'});
      final section = body['section'] ?? 'overview',
          offset = body['offset'] ?? 0;
      if (!{
            'overview',
            'findings',
            'memories',
            'intelligence',
            'reply',
          }.contains(section) ||
          offset is! int ||
          offset < 0 ||
          offset > 30) {
        throw const AiFailure('CHAT_INVALID');
      }
      final values = <Json>[];
      for (final key in ['left', 'right']) {
        final job = await core.repository.job(memoryText(body[key], max: 40));
        if (job == null || job['status'] != 'succeeded') {
          throw const AiFailure('CHAT_NOT_FOUND');
        }
        final meta =
            (jsonDecode(job['options_json'] as String) as Json)['chat']
                as Json?;
        if (meta == null ||
            meta['conversationId'] != c['id'] ||
            meta['principal'] != c['principal']) {
          throw const AiFailure('CHAT_NOT_FOUND');
        }
        await ChatAnalysis(core).authorize(meta, check, historical: true);
        final parsed = ChatAnalysis(core).parse(job['content'] as String, meta);
        values.add({
          'id': job['id'],
          'createdAt': job['created_at'],
          'model': job['model'],
          'task': meta['task'],
          'result': parsed,
          'structured': meta['task'] == null
              ? null
              : jsonDecode(job['content'] as String),
        });
      }
      final left = values[0]['result'] as Json,
          right = values[1]['result'] as Json;
      final a = (left['findings'] as List).cast<Json>(),
          b = (right['findings'] as List).cast<Json>();
      final aKeys = a.map(jsonEncode).toSet(),
          bKeys = b.map(jsonEncode).toSet();
      final added = b.where((f) => !aKeys.contains(jsonEncode(f))).toList(),
          removed = a.where((f) => !bKeys.contains(jsonEncode(f))).toList();
      Object? part(Json value) {
        final result = value['result'] as Json,
            raw = value['structured'] as Json?;
        return switch (section) {
          'findings' ||
          'memories' => (result[section] as List).skip(offset).take(1).toList(),
          'intelligence' => {
            'intelligence': raw?['intelligence'],
            'coaching': raw?['coaching'],
          },
          'reply' => raw?['reply'] ?? result['reply'],
          _ => {'summary': result['summary'], 'reply': result['reply']},
        };
      }

      final details = [for (final value in values) part(value)];
      for (final value in values) {
        value.remove('structured');
        value['result'] = {
          'summary': section == 'overview'
              ? (value['result'] as Json)['summary']
              : '',
          'reply': section == 'overview'
              ? (value['result'] as Json)['reply']
              : '',
        };
      }
      await check();
      return {
        'left': values[0],
        'right': values[1],
        'section': section,
        'offset': offset,
        'details': details,
        'summaryChanged': left['summary'] != right['summary'],
        'replyChanged': left['reply'] != right['reply'],
        'addedCount': added.length,
        'removedCount': removed.length,
        'added': section == 'findings'
            ? added.skip(offset).take(1).toList()
            : <Json>[],
        'removed': section == 'findings'
            ? removed.skip(offset).take(1).toList()
            : <Json>[],
        'more':
            (section == 'findings'
                    ? [a.length, b.length, added.length, removed.length]
                    : section == 'memories'
                    ? [
                        (left['memories'] as List).length,
                        (right['memories'] as List).length,
                      ]
                    : [0])
                .any((n) => n > offset + 1),
      };
    }
    if (view != 'analysis_usage') throw const AiFailure('CHAT_INVALID');
    memoryKeys(body, {});
    final now = DateTime.now(),
        month = DateTime(DateTime.now().year, DateTime.now().month);
    final jobs = await core.repository.rows(
      "SELECT j.* FROM ai_jobs j JOIN chat_conversations c ON c.id=json_extract(j.options_json,'\$.chat.conversationId') WHERE c.principal=? AND c.workspace_id=? AND c.user_id=? AND j.created_at>=? ORDER BY j.created_at DESC LIMIT 10001",
      [
        c['principal'] as String,
        c['workspace_id'] as String,
        c['user_id'] as String,
        month.toUtc().toIso8601String(),
      ],
    );
    final receipts = await core.repository.rows(
      "SELECT value FROM app_settings WHERE key LIKE 'copilot.usage.%' AND json_extract(value,'\$.principal')=? AND json_extract(value,'\$.workspace_id')=? AND json_extract(value,'\$.user_id')=? AND json_extract(value,'\$.created_at')>=? LIMIT 10001",
      [
        c['principal'] as String,
        c['workspace_id'] as String,
        c['user_id'] as String,
        month.toUtc().toIso8601String(),
      ],
    );
    final all = [
      ...jobs,
      ...receipts.map((r) => jsonDecode(r['value'] as String) as Json),
    ];
    final groups = <String, Json>{};
    for (final job in all.take(10000)) {
      final meta =
          (jsonDecode(job['options_json'] as String? ?? '{}') as Json)['chat']
              as Json?;
      final task =
          (meta?['task'] as Json?)?['id'] as String? ??
          job['taskId'] as String? ??
          'legacy';
      final row = groups.putIfAbsent(
        task,
        () => {
          'requests': 0,
          'succeeded': 0,
          'failed': 0,
          'todayRequests': 0,
          'knownInputTokens': null,
          'knownOutputTokens': null,
          'knownReasoningTokens': null,
          'knownCacheHitTokens': null,
          'usageMissing': 0,
          'knownCost': null,
          'currencies': <String>[],
          'costByCurrency': <String, num>{},
          'costMissing': 0,
          'durationMs': 0,
          'durationSamples': 0,
        },
      );
      row['requests'] = (row['requests'] as int) + 1;
      if (job['status'] == 'succeeded') {
        row['succeeded'] = (row['succeeded'] as int) + 1;
      }
      if (job['status'] == 'failed') row['failed'] = (row['failed'] as int) + 1;
      final time = DateTime.tryParse(job['created_at'] as String)?.toLocal();
      if (time != null &&
          time.year == now.year &&
          time.month == now.month &&
          time.day == now.day) {
        row['todayRequests'] = (row['todayRequests'] as int) + 1;
      }
      final usage = job['usage_json'] == null
          ? null
          : jsonDecode(job['usage_json'] as String) as Json;
      for (final pair in [
        ['knownInputTokens', 'input'],
        ['knownOutputTokens', 'output'],
        ['knownReasoningTokens', 'reasoning'],
        ['knownCacheHitTokens', 'cached'],
      ]) {
        final value = usage?[pair[1]];
        if (value is num) row[pair[0]] = (row[pair[0]] as num? ?? 0) + value;
      }
      if (usage == null || usage['input'] == null || usage['output'] == null) {
        row['usageMissing'] = (row['usageMissing'] as int) + 1;
      }
      if (job['cost'] is num && job['currency'] is String) {
        final currency = job['currency'] as String;
        final costs = row['costByCurrency'] as Map<String, num>;
        costs[currency] = (costs[currency] ?? 0) + (job['cost'] as num);
        row['currencies'] = costs.keys.toList();
        row['knownCost'] = costs.length == 1 ? costs.values.single : null;
      } else {
        row['costMissing'] = (row['costMissing'] as int) + 1;
      }
      if (job['duration_ms'] is int) {
        row['durationMs'] =
            (row['durationMs'] as int) + (job['duration_ms'] as int);
        row['durationSamples'] = (row['durationSamples'] as int) + 1;
      }
    }
    final hits = await core.repository.rows(
      'SELECT task,SUM(hits) AS hits FROM copilot_cache_usage WHERE principal=? AND day>=? GROUP BY task',
      [c['principal'] as String, month.toIso8601String().substring(0, 10)],
    );
    await check();
    return {
      'month': month.toIso8601String().substring(0, 7),
      'byTask': groups,
      'localCacheHits': hits,
      'partial': all.length > 10000,
      'coverage': 'Saved jobs plus non-content deletion receipts since Copilot 0.7; earlier erased jobs cannot be attributed',
      'estimatedTokens': false,
    };
  }
}
