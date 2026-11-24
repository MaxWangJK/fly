import 'package:drift/drift.dart';

/// Local command receipts are transactionally committed with business writes.
/// They are deliberately absent from all sync entity allowlists.
Future<void> createServiceMetadata(GeneratedDatabase db) async {
  await db.customStatement('''CREATE TABLE IF NOT EXISTS service_commands (
    command_id TEXT PRIMARY KEY,
    request_hash TEXT NOT NULL,
    operation TEXT NOT NULL,
    result_json TEXT NOT NULL,
    created_at INTEGER NOT NULL
  )''');
  await db.customStatement(
    'CREATE INDEX IF NOT EXISTS service_commands_created ON service_commands(created_at)',
  );
}
