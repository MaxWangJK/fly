import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:fly/core/ai/ai_repository.dart';
import 'package:fly/core/ai/business/business_access.dart';
import 'package:fly/core/ai/memory/memory_service.dart';
import 'package:fly/core/ai/memory/memory_types.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/business_service.dart';
import 'package:fly/core/storage/data_root_service.dart';
import 'package:fly/shared/backup/backup_service.dart';
import 'package:uuid/uuid.dart';

void main() {
  test('full backup actually restores memory bodies, sources, revisions, profile and incremental state after restart', () async {
    final root = await Directory.systemTemp.createTemp('fly-memory-restore-');
    var db = AppDatabase(NativeDatabase(File('${root.path}/fly.db')));
    try {
      await db.ensureBuiltInData();
      final repo = AiRepository(db),
          business = BusinessAccess(AiRepository(db));
      await business.initialize();
      final memory = MemoryService(repo, business),
          who = await memory.identity();
      final customer = (await LocalBusinessService(db).customers
          .createCustomer(name: 'Isolated sample', country: 'FR'));
      final result = await business.service.readForAi('get_customer_profile', {
        'id': customer.id,
      }, DateTime.now());
      final source = (result['sources'] as List).single;
      final refs = [
        {
          'call': {
            'tool': 'get_customer_profile',
            'parameters': {'id': customer.id},
          },
          'source': source,
          'permissions': ['customers', 'memory'],
        },
      ];
      final customerMemory = await memory.insert(
        {
          'type': 'customer',
          'subjectType': 'customer',
          'subjectId': customer.id,
          'semanticKey': 'market',
          'title': 'Market',
          'content': 'Market recorded as FR',
          'knowledgeType': 'source_fact',
          'validUntil': null,
          'permissions': ['customers', 'memory'],
        },
        confirmation: 'proposed',
        origin: {'manual': false, 'extractionSchema': memorySchemaVersion},
        refs: refs,
      );
      await memory.mutate({
        'commandId': const Uuid().v4(),
        'action': 'confirm',
        'id': customerMemory['id'],
        'expectedVersion': 1,
      });
      await memory.mutate({
        'commandId': const Uuid().v4(),
        'action': 'create',
        'draft': {
          'type': 'user',
          'subjectType': 'user',
          'subjectId': who['user'],
          'semanticKey': 'reply.style',
          'title': 'Style',
          'content': 'Concise',
          'knowledgeType': 'preference',
        },
      });
      await repo.execute(
        'INSERT INTO memory_update_states(id,workspace_id,user_id,subject_type,subject_id,version,json) VALUES(?,?,?,?,?,1,?)',
        [
          'fixture-state',
          who['workspace'],
          who['user'],
          'customer',
          customer.id,
          jsonEncode({
            'processed': {'source': source['fingerprint']},
            'schema': memorySchemaVersion,
          }),
        ],
      );
      final backup = FlyBackupService(database: db, dataRootPath: root.path);
      final archive = await backup.createBackup();
      await memory.mutate({
        'commandId': const Uuid().v4(),
        'action': 'delete',
        'id': customerMemory['id'],
        'expectedVersion': 2,
        'confirmed': true,
        'permanent': true,
      });
      final prepared = await backup.prepareRestore(archive.path);
      await db.close();
      await backup.commitRestore(prepared);
      db = AppDatabase(NativeDatabase(File('${root.path}/fly.db')));
      await db.ensureBuiltInData();
      final restored = MemoryService(
        AiRepository(db),
        BusinessAccess(AiRepository(db)),
      );
      final detail = await restored.detail(customerMemory['id'] as String);
      expect(detail['content'], 'Market recorded as FR');
      expect(detail['confirmation'], 'confirmed');
      expect(detail['freshness'], 'current');
      expect(detail['sources'], hasLength(1));
      expect(detail['revisions'], isNotEmpty);
      expect((await restored.list({'type': 'user'}))['total'], 1);
      expect(
        (await restored.ai.one(
          "SELECT json FROM memory_update_states WHERE id='fixture-state'",
        ))!['json'],
        contains(source['fingerprint']),
      );
      expect(
        (await LocalBusinessService(db).customer(customer.id))!['name'],
        'Isolated sample',
      );
      // Actual consistent snapshot reopen verifies stable workspace and object IDs.
      final snapshot = await FlyBackupService(
        database: db,
        dataRootPath: root.path,
      ).createDatabaseBackup();
      final reopened = AppDatabase(NativeDatabase(File(snapshot.path)));
      try {
        await reopened.ensureBuiltInData();
        final copy = MemoryService(
          AiRepository(reopened),
          BusinessAccess(AiRepository(reopened)),
        );
        expect((await copy.identity())['workspace'], who['workspace']);
        expect(
          (await copy.detail(customerMemory['id'] as String))['sources'],
          hasLength(1),
        );
      } finally {
        await reopened.close();
      }
    } finally {
      await db.close();
      await root.delete(recursive: true);
    }
  });
  test('actual directory migration preserves profile, revision history and original data', () async {
    final workspace = await Directory.systemTemp.createTemp(
      'fly-memory-directory-',
    );
    final source = '${workspace.path}/原数据', target = '${workspace.path}/迁移 数据';
    final roots = FlyDataRootService(
      supportDirectory: Directory('${workspace.path}/support'),
      freeBytes: (_) async => 1 << 40,
    );
    AppDatabase? db;
    try {
      await roots.ensureStructure(source);
      await roots.saveDataRoot(source);
      db = AppDatabase(NativeDatabase(File('$source/fly.db')));
      await db.ensureBuiltInData();
      var business = BusinessAccess(AiRepository(db));
      await business.initialize();
      var memory = MemoryService(AiRepository(db), business);
      final who = await memory.identity();
      final row = await memory.mutate({
        'commandId': const Uuid().v4(),
        'action': 'create',
        'draft': {
          'type': 'user',
          'subjectType': 'user',
          'subjectId': who['user'],
          'semanticKey': 'market',
          'title': '业务市场',
          'content': 'FR',
          'knowledgeType': 'user_fact',
        },
      });
      await memory.mutate({
        'commandId': const Uuid().v4(),
        'action': 'lock',
        'id': row['id'],
        'expectedVersion': 1,
      });
      await db.close();
      db = null;
      await roots.migrateDataRoot(source, target);
      db = AppDatabase(NativeDatabase(File('$target/fly.db')));
      await db.ensureBuiltInData();
      business = BusinessAccess(AiRepository(db));
      memory = MemoryService(AiRepository(db), business);
      final detail = await memory.detail(row['id'] as String);
      expect(detail['content'], 'FR');
      expect(detail['locked'], 1);
      expect(detail['revisions'], isNotEmpty);
      expect(await memory.identity(), who);
      expect(await roots.loadDataRoot(), p.normalize(target));
      expect(await File('$source/fly.db').exists(), isTrue);
    } finally {
      await db?.close();
      await workspace.delete(recursive: true);
    }
  });
}
