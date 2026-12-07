import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:fly/core/chat/chat_repository.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/storage/database_safety.dart';

import 'business_workflow_test.dart' show TestWorkflowVault;

void main() {
  for (final fail in [false, true]) {
    test(
      'real schema27 NOT NULL conversation migrates with child FKs; failure=$fail restores snapshot',
      () async {
        final root = await Directory.systemTemp.createTemp('fly-real27-');
        final vault = TestWorkflowVault();
        LocalBusinessServer? service;
        try {
          service = await LocalBusinessServer.start(root.path, vault: vault);
          final customer = await service.business.customers.createCustomer(
            name: 'Preserved',
          );
          final repo = service.ai.repository, store = ChatRepository(repo);
          final c = await store.conversation(
            workspace: 'w',
            user: 'u',
            principal: 'p',
            account: 'a',
            identity: 'i',
            customer: customer.id,
            binding: 1,
          );
          await store.save(c, {
            'commandId': 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
            'confirmed': true,
            'sourceType': 'manual',
            'range': 'test',
            'adapterVersion': 'test',
            'messages': [
              {'rawText': 'Preserved message', 'observedOrder': 0},
            ],
          }, () async {});
          await service.close();
          service = null;
          final raw = sqlite.sqlite3.open('${root.path}/fly.db');
          raw.execute('PRAGMA foreign_keys=OFF');
          final original =
              raw
                      .select(
                        "SELECT sql FROM sqlite_master WHERE name='chat_conversations'",
                      )
                      .single['sql']
                  as String;
          raw.execute(
            original
                .replaceFirst('chat_conversations', 'old_conversations')
                .replaceFirst(
                  'customer_id TEXT REFERENCES',
                  'customer_id TEXT NOT NULL REFERENCES',
                ),
          );
          raw.execute(
            'INSERT INTO old_conversations SELECT * FROM chat_conversations',
          );
          raw.execute('DROP TABLE chat_conversations');
          raw.execute(
            'ALTER TABLE old_conversations RENAME TO chat_conversations',
          );
          raw.execute('DROP TABLE copilot_cache_usage');
          if (fail) {
            raw.execute('CREATE TABLE chat_conversations_next(sentinel TEXT)');
          }
          raw.execute('PRAGMA user_version=27');
          raw.close();
          if (fail) {
            await expectLater(
              LocalBusinessServer.start(root.path, vault: vault),
              throwsA(anything),
            );
            expect(DatabaseSafety.inspect('${root.path}/fly.db'), 27);
          } else {
            service = await LocalBusinessServer.start(root.path, vault: vault);
            expect(
              (await ChatRepository(service.ai.repository)
                  .status(c['id'] as String))['saved'],
              1,
            );
            expect(
              await service.ai.repository.rows('PRAGMA foreign_key_check'),
              isEmpty,
            );
            expect(
              (await service.ai.repository.rows(
                'PRAGMA table_info(chat_conversations)',
              )).singleWhere((x) => x['name'] == 'customer_id')['notnull'],
              0,
            );
            expect(
              (await service.ai.repository.one(
                'PRAGMA user_version',
              ))!['user_version'],
              28,
            );
          }
          await service?.close();
          service = null;
          final snapshot =
              (await Directory('${root.path}/backups').list().toList())
                  .singleWhere((x) => x.path.contains('BeforeSchema27To28'));
          expect(DatabaseSafety.inspect(snapshot.path), 27);
          await DatabaseSafety.snapshot(
            snapshot.path,
            '${root.path}/restored27.db',
          );
          final restored = sqlite.sqlite3.open('${root.path}/restored27.db');
          expect(
            restored.select('SELECT COUNT(*) n FROM chat_messages').single['n'],
            1,
          );
          expect(restored.select('PRAGMA foreign_key_check'), isEmpty);
          restored.close();
        } finally {
          await service?.close();
          await root.delete(recursive: true);
        }
      },
    );
  }
}
