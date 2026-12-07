import 'dart:convert';

import '../ai/ai_repository.dart';
import '../ai/ai_types.dart';
import '../ai/memory/memory_types.dart';
import 'chat_repository.dart';

/// User-authored context, not model memory. Stored with the existing local
/// settings/backup mechanism and never synchronized to official servers.
final class ChatBackground {
  const ChatBackground(this.repository);
  final AiRepository repository;
  String key(Json c) =>
      'copilot.background.${chatHash([c['workspace_id'], c['user_id'], c['principal'], c['customer_id'] ?? 'prospect:${c['identity']}'])}';
  Future<Json> read(Json c) async {
    final row = await repository.one(
      'SELECT value FROM app_settings WHERE key=?',
      [key(c)],
    );
    return row == null
        ? {'version': 0, 'text': ''}
        : chatJson(jsonDecode(row['value'] as String));
  }

  Future<Json> save(Json c, Json body, Future<void> Function() check) =>
      repository.database.transaction(() async {
        memoryKeys(body, {'text', 'expectedVersion', 'commandId', 'confirmed'});
        if (body['confirmed'] != true || body['expectedVersion'] is! int) {
          throw const AiFailure('CHAT_CONFIRM_REQUIRED');
        }
        final text = memoryText(body['text'], max: 2000, empty: true);
        final command = memoryText(body['commandId'], max: 40);
        if (!RegExp(r'^[a-f0-9-]{32,40}$').hasMatch(command)) {
          throw const AiFailure('CHAT_INVALID');
        }
        await check();
        final previous = await read(c);
        final digest = chatHash([text, body['expectedVersion']]);
        if (previous['commandId'] == command) {
          if (previous['digest'] != digest) {
            throw const AiFailure('REQUEST_ID_REUSED');
          }
          return previous;
        }
        if (previous['version'] != body['expectedVersion']) {
          throw const AiFailure('CHAT_BACKGROUND_CHANGED');
        }
        final value = {
          'version': (previous['version'] as int) + 1,
          'text': text,
          'commandId': command,
          'digest': digest,
        };
        await check();
        await repository.execute(
          'INSERT INTO app_settings(key,value,updated_at) VALUES(?,?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value,updated_at=excluded.updated_at',
          [
            key(c),
            jsonEncode(value),
            DateTime.now().millisecondsSinceEpoch ~/ 1000,
          ],
        );
        return value;
      });
}
