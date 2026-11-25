import 'dart:convert';

import 'package:drift/drift.dart';

import '../database/app_database.dart';
import 'ai_types.dart';

/// Service-owned storage; never opens another SQLite connection.
class AiRepository {
  AiRepository(this.database);
  final AppDatabase database;
  Future<List<Json>> rows(String sql, [List<String> args = const []]) async =>
      (await database
              .customSelect(
                sql,
                variables: args.map(Variable<String>.new).toList(),
              )
              .get())
          .map((r) => r.data)
          .toList();
  Future<Json?> one(String sql, [List<String> args = const []]) async =>
      (await rows(sql, args)).firstOrNull;
  Future<void> execute(String sql, [List<Object?> args = const []]) =>
      database.customStatement(sql, args);
  Future<Json> settings() async {
    final row = await one("SELECT json FROM ai_settings WHERE id='core'");
    return row == null ? {} : jsonDecode(row['json'] as String) as Json;
  }

  Future<void> saveSettings(Json value) => execute(
    "INSERT INTO ai_settings(id,json) VALUES('core',?) ON CONFLICT(id) DO UPDATE SET json=excluded.json",
    [jsonEncode(value)],
  );
  Future<Json?> job(String id) => one('SELECT * FROM ai_jobs WHERE id=?', [id]);
  Future<List<Json>> conversations() =>
      rows('SELECT * FROM ai_conversations ORDER BY created_at DESC');
  Future<List<Json>> messages(String id) => rows(
    'SELECT * FROM ai_messages WHERE conversation_id=? ORDER BY created_at,rowid',
    [id],
  );
  Future<List<Json>> history(String id) => rows(
    "SELECT role,content,request_id FROM ai_messages WHERE conversation_id=? AND role IN ('user','assistant') ORDER BY created_at,rowid",
    [id],
  );
  Future<List<Json>> usage() => rows(
    '''SELECT id,provider,model,task,status,error,usage_json,cost,currency,price_json,duration_ms,created_at FROM ai_usage_ledger
      UNION ALL SELECT id,provider,model,task,status,error,usage_json,cost,currency,price_json,duration_ms,created_at FROM ai_jobs
      WHERE NOT EXISTS(SELECT 1 FROM ai_usage_ledger WHERE ai_usage_ledger.id=ai_jobs.id) ORDER BY created_at DESC''',
  );
  Future<void> interrupt() => database.transaction(() async {
    await execute(
      "UPDATE ai_jobs SET status='interrupted',error='PROCESS_INTERRUPTED' WHERE status IN ('queued','running')",
    );
    await execute(
      '''INSERT OR IGNORE INTO ai_usage_ledger(id,provider,model,task,status,error,usage_json,price_json,cost,currency,duration_ms,created_at)
      SELECT id,provider,model,task,status,error,usage_json,price_json,cost,currency,duration_ms,created_at FROM ai_jobs WHERE status NOT IN ('queued','running')''',
    );
  });
  Future<void> recordUsage(String id) => execute(
    '''INSERT OR REPLACE INTO ai_usage_ledger(id,provider,model,task,status,error,usage_json,price_json,cost,currency,duration_ms,created_at)
    SELECT id,provider,model,task,status,error,usage_json,price_json,cost,currency,duration_ms,created_at FROM ai_jobs WHERE id=?''',
    [id],
  );
  Future<void> createConversation(String id, String title) => execute(
    'INSERT INTO ai_conversations(id,title,created_at) VALUES(?,?,?)',
    [id, title, DateTime.now().toUtc().toIso8601String()],
  );
}
