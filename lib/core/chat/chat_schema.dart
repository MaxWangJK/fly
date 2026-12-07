import 'package:drift/drift.dart';

/// Local-only additions. Deliberately absent from legacy sync allowlists.
Future<void> createChatSchema(GeneratedDatabase db) async {
  for (final sql in [
    '''CREATE TABLE IF NOT EXISTS copilot_cache_usage (principal TEXT NOT NULL,day TEXT NOT NULL,task TEXT NOT NULL,hits INTEGER NOT NULL,PRIMARY KEY(principal,day,task))''',
    '''CREATE TABLE IF NOT EXISTS chat_conversations (
      id TEXT PRIMARY KEY, workspace_id TEXT NOT NULL, user_id TEXT NOT NULL,
      principal TEXT NOT NULL, platform TEXT NOT NULL, account_scope TEXT NOT NULL,
      identity TEXT NOT NULL, customer_id TEXT REFERENCES customers(id),
      binding_version INTEGER NOT NULL, version INTEGER NOT NULL DEFAULT 1,
      blocked INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL,
      UNIQUE(workspace_id,user_id,principal,platform,account_scope,identity,customer_id))''',
    '''CREATE TABLE IF NOT EXISTS chat_messages (
      id TEXT PRIMARY KEY, conversation_id TEXT NOT NULL REFERENCES chat_conversations(id),
      identity_key TEXT NOT NULL, platform_message_id TEXT, revision INTEGER NOT NULL,
      fingerprint TEXT NOT NULL, json TEXT NOT NULL, lifecycle TEXT NOT NULL,
      captured_at TEXT NOT NULL, UNIQUE(conversation_id,identity_key))''',
    '''CREATE INDEX IF NOT EXISTS chat_messages_scope ON chat_messages(conversation_id,captured_at,id)''',
    '''CREATE TABLE IF NOT EXISTS chat_message_revisions (
      message_id TEXT NOT NULL REFERENCES chat_messages(id), version INTEGER NOT NULL,
      fingerprint TEXT NOT NULL, json TEXT NOT NULL, observed_at TEXT NOT NULL,
      PRIMARY KEY(message_id,version))''',
    '''CREATE TABLE IF NOT EXISTS chat_capture_sessions (
      id TEXT PRIMARY KEY, conversation_id TEXT NOT NULL REFERENCES chat_conversations(id),
      request_hash TEXT NOT NULL, state TEXT NOT NULL, json TEXT NOT NULL,
      created_at TEXT NOT NULL)''',
    '''CREATE TABLE IF NOT EXISTS chat_capture_checkpoints (
      conversation_id TEXT PRIMARY KEY REFERENCES chat_conversations(id),
      version INTEGER NOT NULL, json TEXT NOT NULL)''',
    '''CREATE TABLE IF NOT EXISTS chat_analysis_checkpoints (
      job_id TEXT PRIMARY KEY REFERENCES ai_jobs(id) ON DELETE CASCADE,
      conversation_id TEXT NOT NULL REFERENCES chat_conversations(id),
      cache_key TEXT NOT NULL, json TEXT NOT NULL)''',
    '''CREATE INDEX IF NOT EXISTS chat_analysis_cache ON chat_analysis_checkpoints(conversation_id,cache_key)''',
    '''CREATE TABLE IF NOT EXISTS chat_analysis_sources (
      job_id TEXT NOT NULL REFERENCES chat_analysis_checkpoints(job_id) ON DELETE CASCADE,
      message_id TEXT NOT NULL REFERENCES chat_messages(id), version INTEGER NOT NULL,
      PRIMARY KEY(job_id,message_id))''',
  ]) {
    await db.customStatement(sql);
  }
}

/// SQLite's documented create/copy/drop/rename migration. Called under the
/// existing exclusive upgrade transaction with foreign keys disabled; child
/// tables keep referencing the original table name and all IDs remain intact.
Future<void> migrateUnregisteredConversations(GeneratedDatabase db) async {
  await db.customStatement(
    'CREATE TABLE IF NOT EXISTS copilot_cache_usage (principal TEXT NOT NULL,day TEXT NOT NULL,task TEXT NOT NULL,hits INTEGER NOT NULL,PRIMARY KEY(principal,day,task))',
  );
  final columns = await db
      .customSelect('PRAGMA table_info(chat_conversations)')
      .get();
  if (columns.isEmpty ||
      columns.any(
        (r) => r.data['name'] == 'customer_id' && r.data['notnull'] == 0,
      )) {
    return;
  }
  await db.customStatement(
    '''CREATE TABLE chat_conversations_next (
    id TEXT PRIMARY KEY, workspace_id TEXT NOT NULL, user_id TEXT NOT NULL,
    principal TEXT NOT NULL, platform TEXT NOT NULL, account_scope TEXT NOT NULL,
    identity TEXT NOT NULL, customer_id TEXT REFERENCES customers(id),
    binding_version INTEGER NOT NULL, version INTEGER NOT NULL DEFAULT 1,
    blocked INTEGER NOT NULL DEFAULT 0, created_at TEXT NOT NULL,
    UNIQUE(workspace_id,user_id,principal,platform,account_scope,identity,customer_id))''',
  );
  await db.customStatement(
    'INSERT INTO chat_conversations_next SELECT * FROM chat_conversations',
  );
  await db.customStatement('DROP TABLE chat_conversations');
  await db.customStatement(
    'ALTER TABLE chat_conversations_next RENAME TO chat_conversations',
  );
}
