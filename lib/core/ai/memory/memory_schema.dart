import 'package:drift/drift.dart';

/// Local-only, additive schema. Never included in the legacy sync allowlists.
Future<void> createMemorySchema(GeneratedDatabase db) async {
  for (final sql in [
    '''CREATE TABLE IF NOT EXISTS memory_items (
      id TEXT PRIMARY KEY, workspace_id TEXT NOT NULL, user_id TEXT NOT NULL,
      type TEXT NOT NULL, subject_type TEXT NOT NULL, subject_id TEXT NOT NULL,
      semantic_key TEXT NOT NULL, title TEXT NOT NULL, content TEXT NOT NULL,
      knowledge_type TEXT NOT NULL, confirmation TEXT NOT NULL,
      lifecycle TEXT NOT NULL, locked INTEGER NOT NULL DEFAULT 0,
      pinned INTEGER NOT NULL DEFAULT 0, version INTEGER NOT NULL,
      valid_until TEXT, permissions_json TEXT NOT NULL, origin_json TEXT NOT NULL,
      created_at TEXT NOT NULL, updated_at TEXT NOT NULL)''',
    '''CREATE INDEX IF NOT EXISTS memory_scope ON memory_items
      (workspace_id,user_id,subject_type,subject_id,lifecycle,updated_at)''',
    '''CREATE INDEX IF NOT EXISTS memory_semantic ON memory_items
      (workspace_id,user_id,subject_type,subject_id,type,semantic_key)''',
    '''CREATE TABLE IF NOT EXISTS memory_sources (
      memory_id TEXT NOT NULL REFERENCES memory_items(id) ON DELETE CASCADE,
      source_key TEXT NOT NULL, json TEXT NOT NULL,
      PRIMARY KEY(memory_id,source_key))''',
    '''CREATE TABLE IF NOT EXISTS memory_revisions (
      memory_id TEXT NOT NULL REFERENCES memory_items(id) ON DELETE CASCADE,
      version INTEGER NOT NULL, snapshot_json TEXT NOT NULL,
      reason TEXT NOT NULL, actor TEXT NOT NULL, created_at TEXT NOT NULL,
      PRIMARY KEY(memory_id,version))''',
    '''CREATE TABLE IF NOT EXISTS memory_update_states (
      id TEXT PRIMARY KEY, workspace_id TEXT NOT NULL, user_id TEXT NOT NULL,
      subject_type TEXT NOT NULL, subject_id TEXT NOT NULL,
      version INTEGER NOT NULL, json TEXT NOT NULL)''',
    '''CREATE INDEX IF NOT EXISTS memory_updates_scope ON memory_update_states
      (workspace_id,user_id,subject_type,subject_id)''',
    '''CREATE TABLE IF NOT EXISTS memory_suppressions (
      hash TEXT PRIMARY KEY, workspace_id TEXT NOT NULL, user_id TEXT NOT NULL,
      created_at TEXT NOT NULL)''',
  ]) {
    await db.customStatement(sql);
  }
}
