import 'dart:convert';

import '../../local_service/business_read_repository.dart';
import '../ai_repository.dart';
import '../ai_types.dart';

/// Reuses the Service executor and command receipts. No second DB connection.
final class MemoryRepository {
  MemoryRepository(this.ai);
  final AiRepository ai;
  Future<Json> command(
    String operation,
    Json body,
    Future<Json> Function() run,
  ) {
    final id = body['commandId'];
    if (id is! String || !RegExp(r'^[a-f0-9-]{36}$').hasMatch(id)) {
      throw const AiFailure('INVALID_MEMORY_COMMAND');
    }
    final hash = BusinessReadRepository.fingerprint([operation, body]);
    return ai.database.transaction(() async {
      final old = await ai.one(
        'SELECT request_hash,result_json FROM service_commands WHERE command_id=?',
        [id],
      );
      if (old != null) {
        if (old['request_hash'] != hash) {
          throw const AiFailure('REQUEST_ID_REUSED');
        }
        return jsonDecode(old['result_json'] as String) as Json;
      }
      final result = await run();
      // Receipts retain only identifiers/status, never memory bodies.
      await ai.execute(
        'INSERT INTO service_commands(command_id,request_hash,operation,result_json,created_at) VALUES(?,?,?,?,?)',
        [
          id,
          hash,
          operation,
          jsonEncode(result),
          DateTime.now().millisecondsSinceEpoch ~/ 1000,
        ],
      );
      return result;
    });
  }
}
