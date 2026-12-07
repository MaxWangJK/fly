import 'dart:convert';

import '../ai/ai_repository.dart';
import '../ai/ai_types.dart';
import '../ai/memory/memory_types.dart';
import 'chat_repository.dart';
import 'copilot_tasks.dart';

final class CopilotPreferences {
  const CopilotPreferences(this.repository);
  final AiRepository repository;
  Future<Json> read(String task) async {
    CopilotTask.optional(task);
    final row = await repository.one(
      'SELECT value FROM app_settings WHERE key=?',
      ['copilot.guide.$task'],
    );
    return row == null
        ? {'version': 0, 'text': '', 'history': <Json>[]}
        : chatJson(jsonDecode(row['value'] as String));
  }

  Future<Json> public(String task) async => {
    ...await read(task),
    'builtin': CopilotTask.optional(task)!.rules,
    'builtinRevision': CopilotTask.optional(task)!.revision,
  };
  Future<Json> save(Json body, Future<void> Function() check) =>
      repository.database.transaction(() async {
        memoryKeys(body, {
          'task',
          'text',
          'expectedVersion',
          'confirmed',
          'commandId',
        });
        final task = memoryText(body['task'], max: 40);
        if (CopilotTask.optional(task) == null ||
            body['confirmed'] != true ||
            body['expectedVersion'] is! int) {
          throw const AiFailure('CHAT_CONFIRM_REQUIRED');
        }
        final text = memoryText(body['text'], max: 2000, empty: true);
        final command = memoryText(body['commandId'], max: 40);
        if (!RegExp(r'^[a-f0-9-]{32,40}$').hasMatch(command)) {
          throw const AiFailure('CHAT_INVALID');
        }
        await check();
        final old = await read(task);
        final digest = chatHash([text, body['expectedVersion']]);
        if (old['commandId'] == command) {
          if (old['digest'] != digest) {
            throw const AiFailure('REQUEST_ID_REUSED');
          }
          return old;
        }
        if (old['version'] != body['expectedVersion']) {
          throw const AiFailure('PROMPT_VERSION_CONFLICT');
        }
        final value = {
          'version': (old['version'] as int) + 1,
          'text': text,
          'commandId': command,
          'digest': digest,
          'history': [
            {'version': old['version'], 'text': old['text']},
            ...(old['history'] as List),
          ].take(5).toList(),
        };
        await check();
        await repository.execute(
          'INSERT INTO app_settings(key,value,updated_at) VALUES(?,?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value,updated_at=excluded.updated_at',
          [
            'copilot.guide.$task',
            jsonEncode(value),
            DateTime.now().millisecondsSinceEpoch ~/ 1000,
          ],
        );
        return value;
      });
}
