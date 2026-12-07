import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_repository.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/chat/chat_repository.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/core/storage/database_safety.dart';
import 'package:fly/shared/backup/backup_service.dart';

import 'business_workflow_test.dart' show TestWorkflowVault;

const chatTables = [
  'chat_analysis_sources',
  'chat_analysis_checkpoints',
  'chat_capture_checkpoints',
  'chat_capture_sessions',
  'chat_message_revisions',
  'chat_messages',
  'chat_conversations',
];

void main() {
  for (final failure in [false, true]) {
    test(
      'schema25 ->28 preserves business/bindings/grants; failure=$failure restores the pre-upgrade snapshot',
      () async {
        final root = await Directory.systemTemp.createTemp(
          'fly-chat26-migration-',
        );
        final vault = TestWorkflowVault();
        LocalBusinessServer? server;
        try {
          server = await LocalBusinessServer.start(root.path, vault: vault);
          final customer = await server.business.customers.createCustomer(
            name: 'Preserved synthetic customer',
          );
          await server.database.customStatement(
            "INSERT INTO app_settings(key,value,updated_at) VALUES('browser.chatBinding.v1.preserved','binding-sentinel',1)",
          );
          server.browser.enable();
          final code = server.browser.native(
            'pair',
            'a' * 32,
            '1' * 32,
          )['code'];
          server.browser.desktop('approve', {
            'code': code,
            'scopes': ['customers.read'],
          });
          await server.close();
          server = null;
          final old = sqlite.sqlite3.open('${root.path}/fly.db');
          old.execute('PRAGMA foreign_keys=OFF');
          for (final table in chatTables) {
            old.execute('DROP TABLE $table');
          }
          if (failure) {
            old.execute('CREATE VIEW chat_messages AS SELECT 1 AS marker');
          }
          old.execute('PRAGMA user_version=25');
          old.close();
          if (failure) {
            await expectLater(
              LocalBusinessServer.start(root.path, vault: vault),
              throwsA(anything),
            );
            expect(DatabaseSafety.inspect('${root.path}/fly.db'), 25);
          } else {
            server = await LocalBusinessServer.start(root.path, vault: vault);
            final repo = AiRepository(server.database);
            expect(
              (await repo.one('SELECT name FROM customers WHERE id=?', [
                customer.id,
              ]))!['name'],
              'Preserved synthetic customer',
            );
            expect(
              (await repo.one(
                "SELECT value FROM app_settings WHERE key='browser.chatBinding.v1.preserved'",
              ))!['value'],
              'binding-sentinel',
            );
            expect(
              server.browser.native('status', 'a' * 32, '1' * 32)['state'],
              'connected',
            );
            expect(
              (await repo.rows(
                "SELECT name FROM sqlite_master WHERE type='table' AND name LIKE 'chat_%'",
              )),
              hasLength(7),
            );
            await server.close();
            server = null;
            expect(DatabaseSafety.inspect('${root.path}/fly.db'), 28);
            expect(
              () => DatabaseSafety.inspect(
                '${root.path}/fly.db',
                maximumSchema: 25,
              ),
              throwsFormatException,
            );
          }
          final snapshots = await Directory('${root.path}/backups')
              .list()
              .toList();
          final snapshot = snapshots.singleWhere(
            (s) => s.path.contains('BeforeSchema25To28'),
          );
          expect(DatabaseSafety.inspect(snapshot.path), 25);
          await DatabaseSafety.snapshot(
            snapshot.path,
            '${root.path}/rollback.db',
          );
          expect(
            DatabaseSafety.inspect(
              '${root.path}/rollback.db',
              maximumSchema: 25,
            ),
            25,
          );
        } finally {
          await server?.close();
          await root.delete(recursive: true);
        }
      },
    );
  }
  test('real complete backup restores messages, revisions and capture checkpoint with no credential', () async {
    final root = await Directory.systemTemp.createTemp('fly-chat-backup-');
    final restored = await Directory.systemTemp.createTemp(
      'fly-chat-restored-',
    );
    final vault = TestWorkflowVault();
    var server = await LocalBusinessServer.start(root.path, vault: vault);
    try {
      final customer = await server.business.customers.createCustomer(
        name: 'Backup synthetic',
      );
      final store = ChatRepository(server.ai.repository);
      final who = await server.ai.memory.identity();
      final c = await store.conversation(
        workspace: who['workspace'] as String,
        user: who['user'] as String,
        principal: 'test',
        account: 'a',
        identity: 'b',
        customer: customer.id,
        binding: 1,
      );
      await store.save(c, {
        'commandId': const Uuid().v4(),
        'confirmed': true,
        'sourceType': 'import',
        'range': 'Synthetic export',
        'adapterVersion': 'test',
        'messages': [
          for (var i = 0; i < 100; i++)
            {
              'platformMessageId': 'm$i',
              'rawText': 'Synthetic $i',
              'observedOrder': i,
            },
        ],
      }, () async {});
      final client = await ServiceClient.connect(
        root.path,
        vault: vault,
        launch: false,
      );
      late String archive;
      try {
        archive =
            (await client.request('POST', '/internal/backup', body: {}))['path']
                as String;
      } finally {
        client.dispose();
      }
      await server.close();
      final db = AppDatabase(NativeDatabase.memory());
      await db.ensureBuiltInData();
      try {
        final backup = FlyBackupService(
          database: db,
          dataRootPath: restored.path,
        );
        await backup.commitRestore(await backup.prepareRestore(archive));
      } finally {
        await db.close();
      }
      server = await LocalBusinessServer.start(restored.path, vault: vault);
      final repo = AiRepository(server.database);
      final state = await ChatRepository(repo).status(c['id'] as String);
      expect(state['saved'], 100);
      expect(state['pending'], 100);
      expect(state['captureCursor']['saved'], 100);
      expect(
        (await repo.one(
          'SELECT COUNT(*) AS n FROM chat_message_revisions',
        ))!['n'],
        100,
      );
      expect(DatabaseSafety.supportedSchema, 28);
    } finally {
      await server.close();
      await root.delete(recursive: true);
      await restored.delete(recursive: true);
    }
  });
}
