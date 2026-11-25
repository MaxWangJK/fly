import 'package:drift/drift.dart';

Future<void> createAiSchema(GeneratedDatabase db) async {
  for (final sql in [
    'CREATE TABLE IF NOT EXISTS ai_settings (id TEXT PRIMARY KEY, json TEXT NOT NULL)',
    '''CREATE TABLE IF NOT EXISTS ai_conversations (
      id TEXT PRIMARY KEY, title TEXT NOT NULL, created_at TEXT NOT NULL)''',
    '''CREATE TABLE IF NOT EXISTS ai_jobs (
      id TEXT PRIMARY KEY, request_hash TEXT NOT NULL, conversation_id TEXT NOT NULL
      REFERENCES ai_conversations(id) ON DELETE CASCADE,
      provider TEXT NOT NULL, model TEXT NOT NULL, task TEXT NOT NULL,
      status TEXT NOT NULL, content TEXT NOT NULL DEFAULT '', error TEXT,
      usage_json TEXT NOT NULL DEFAULT '{}', price_json TEXT NOT NULL DEFAULT '{}',
      cost REAL, currency TEXT, duration_ms INTEGER, created_at TEXT NOT NULL,
      prompt_version TEXT NOT NULL, options_json TEXT NOT NULL, finish_reason TEXT)''',
    '''CREATE TABLE IF NOT EXISTS ai_messages (
      id TEXT PRIMARY KEY, conversation_id TEXT NOT NULL REFERENCES ai_conversations(id) ON DELETE CASCADE,
      role TEXT NOT NULL, content TEXT NOT NULL, request_id TEXT NOT NULL REFERENCES ai_jobs(id) ON DELETE CASCADE,
      attachments_json TEXT NOT NULL DEFAULT '[]', created_at TEXT NOT NULL)''',
    '''CREATE TABLE IF NOT EXISTS ai_attachments (
      id TEXT PRIMARY KEY, name TEXT NOT NULL, mime TEXT NOT NULL, relative_path TEXT NOT NULL,
      size INTEGER NOT NULL, created_at TEXT NOT NULL)''',
    'CREATE INDEX IF NOT EXISTS ai_messages_conversation ON ai_messages(conversation_id, created_at)',
    'CREATE INDEX IF NOT EXISTS ai_jobs_created ON ai_jobs(created_at)',
    '''CREATE TABLE IF NOT EXISTS ai_usage_ledger (
      id TEXT PRIMARY KEY, provider TEXT NOT NULL, model TEXT NOT NULL, task TEXT NOT NULL,
      status TEXT NOT NULL, error TEXT, usage_json TEXT NOT NULL, price_json TEXT NOT NULL,
      cost REAL, currency TEXT, duration_ms INTEGER, created_at TEXT NOT NULL)''',
    'CREATE INDEX IF NOT EXISTS ai_usage_ledger_created ON ai_usage_ledger(created_at)',
  ]) {
    await db.customStatement(sql);
  }
}
