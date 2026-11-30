import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/ai/ai_repository.dart';
import 'package:fly/core/ai/business/business_access.dart';
import 'package:fly/core/ai/memory/memory_service.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/business_service.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/storage/database_safety.dart';
import 'package:uuid/uuid.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

class _Vault implements CredentialVault {
  final values = <String, String>{};
  @override
  String? read(String key) => values[key];
  @override
  void write(String key, String value) {
    values[key] = value;
  }

  @override
  void delete(String key) {
    values.remove(key);
  }
}

void main() {
  late AppDatabase db;
  late MemoryService memory;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.ensureBuiltInData();
    final ai = AiRepository(db), business = BusinessAccess(AiRepository(db));
    await business.initialize();
    memory = MemoryService(ai, business);
  });
  tearDown(() async => db.close());
  Future<Json> draft([String type = 'user']) async {
    final who = await memory.identity();
    return {
      'type': type,
      'subjectType': type == 'enterprise' ? 'enterprise' : 'user',
      'subjectId': type == 'enterprise' ? who['workspace'] : who['user'],
      'semanticKey': 'reply.style',
      'title': '表达偏好',
      'content': '回复尽量简短',
      'knowledgeType': 'preference',
    };
  }

  test('ten thousand local memories remain paginated and do not eagerly load history', () async {
    final who = await memory.identity();
    await db.customStatement(
      """WITH RECURSIVE numbers(n) AS (VALUES(1) UNION ALL SELECT n+1 FROM numbers WHERE n<10000)
      INSERT INTO memory_items(id,workspace_id,user_id,type,subject_type,subject_id,semantic_key,title,content,knowledge_type,confirmation,lifecycle,locked,pinned,version,permissions_json,origin_json,created_at,updated_at)
      SELECT 'perf-'||n,?,?,'user','user',?,'pref.'||n,'Memory '||n,'Synthetic local preference '||n,'preference','confirmed','active',0,0,1,'["memory"]','{"manual":true}','2026-11-25','2026-11-25' FROM numbers""",
      [who['workspace'], who['user'], who['user']],
    );
    final times = <int>[];
    for (var i = 0; i < 20; i++) {
      final timer = Stopwatch()..start();
      final page = await memory.list({
        'type': 'user',
        'limit': 20,
        'offset': i * 20,
      });
      times.add(timer.elapsedMicroseconds);
      expect(page['total'], 10000);
      expect(page['items'], hasLength(20));
      expect(
        (page['items'] as List).every((m) => m['revisions'] == null),
        isTrue,
      );
    }
    times.sort();
    final report = {
      'date': '2026-11-25',
      'synthetic': true,
      'records': 10000,
      'queries': 20,
      'pageSize': 20,
      'medianMs': times[10] / 1000,
      'maxMs': times.last / 1000,
      'apiCalls': 0,
      'database': 'isolated SQLite memory',
    };
    final output = Platform.environment['FLY_MEMORY_PERF_REPORT'];
    if (output != null) {
      await File(output).writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(report)}\n',
      );
    }
    expect(times.last, lessThan(const Duration(seconds: 10).inMicroseconds));
  });

  test('manual memory uses identity, receipts, version checks and survives reopening rows', () async {
    final body = {
      'commandId': const Uuid().v4(),
      'action': 'create',
      'draft': await draft(),
    };
    final created = await memory.mutate(body);
    expect(await memory.mutate(body), created);
    expect((await memory.list({}))['total'], 1);
    final item = await memory.detail(created['id'] as String);
    expect(item['confirmation'], 'confirmed');
    expect(item['freshness'], 'current');
    await memory.mutate({
      'commandId': const Uuid().v4(),
      'action': 'lock',
      'id': created['id'],
      'expectedVersion': 1,
    });
    await expectLater(
      memory.mutate({
        'commandId': const Uuid().v4(),
        'action': 'archive',
        'id': created['id'],
        'expectedVersion': 1,
      }),
      throwsA(isA<AiFailure>()),
    );
    expect((await memory.detail(created['id'] as String))['version'], 2);
    expect((await memory.detail(created['id'] as String))['locked'], 1);
  });
  test('six categories, workspaces and invalid objects are isolated', () async {
    final customer = (await LocalBusinessService(db).customers
        .createCustomer(name: 'Isolated customer', country: 'FR'));
    await db.customStatement(
      "INSERT INTO products(id,name,created_at,updated_at) VALUES('isolated-product','Isolated product',1,1)",
    );
    for (final type in [
      'user',
      'work',
      'enterprise',
      'experience',
      'customer',
      'product',
    ]) {
      final value = await draft(type);
      if (type == 'customer') {
        value['subjectType'] = 'customer';
        value['subjectId'] = customer.id;
      }
      if (type == 'product') {
        value['subjectType'] = 'product';
        value['subjectId'] = 'isolated-product';
      }
      await memory.mutate({
        'commandId': const Uuid().v4(),
        'action': 'create',
        'draft': value,
      });
    }
    final bad = await draft();
    bad['subjectId'] = 'someone-else';
    await expectLater(
      memory.mutate({
        'commandId': const Uuid().v4(),
        'action': 'create',
        'draft': bad,
      }),
      throwsA(isA<AiFailure>()),
    );
    final s = await memory.business.settings();
    s['workspaceId'] = const Uuid().v4();
    await memory.ai.execute(
      "UPDATE ai_settings SET json=? WHERE id='business.v1'",
      [jsonEncode(s)],
    );
    expect((await memory.list({}))['total'], 0);
  });
  test('permanent removal clears bodies, revisions and leaves only hash suppression', () async {
    final row = await memory.mutate({
      'commandId': const Uuid().v4(),
      'action': 'create',
      'draft': await draft(),
    });
    await memory.mutate({
      'commandId': const Uuid().v4(),
      'action': 'delete',
      'id': row['id'],
      'expectedVersion': 1,
      'confirmed': true,
      'permanent': true,
    });
    expect(await memory.ai.rows('SELECT * FROM memory_items'), isEmpty);
    expect(await memory.ai.rows('SELECT * FROM memory_revisions'), isEmpty);
    expect(await memory.ai.rows('SELECT * FROM memory_sources'), isEmpty);
    expect(
      await memory.ai.rows('SELECT * FROM memory_suppressions'),
      hasLength(1),
    );
    expect(
      jsonEncode(await memory.ai.rows('SELECT * FROM service_commands')),
      isNot(contains('回复尽量简短')),
    );
  });
  test(
    'disabled memory blocks creating new entries, local reads remain possible',
    () async {
      await memory.configure({'enabled': false});
      await expectLater(
        memory.mutate({
          'commandId': const Uuid().v4(),
          'action': 'create',
          'draft': await draft(),
        }),
        throwsA(isA<AiFailure>()),
      );
      expect((await memory.list({}))['total'], 0);
    },
  );
  test('real schema24 migration takes consistent pre-upgrade snapshot, keeps business and rejects old clients', () async {
    final root = await Directory.systemTemp.createTemp('fly-memory-migration-');
    LocalBusinessServer? server;
    try {
      final old = AppDatabase(NativeDatabase(File('${root.path}/fly.db')));
      await old.ensureBuiltInData();
      await old.customStatement(
        "INSERT INTO products(id,name,unit,created_at,updated_at) VALUES('preserved-product','original','pcs',1,1)",
      );
      for (final table in [
        'memory_sources',
        'memory_revisions',
        'memory_items',
        'memory_update_states',
        'memory_suppressions',
      ]) {
        await old.customStatement('DROP TABLE $table');
      }
      await old.customStatement('PRAGMA user_version=24');
      await old.close();
      expect(DatabaseSafety.inspect('${root.path}/fly.db'), 24);
      server = await LocalBusinessServer.start(root.path, vault: _Vault());
      final repo = AiRepository(server.database);
      expect(
        (await repo.one(
          "SELECT name FROM products WHERE id='preserved-product'",
        ))!['name'],
        'original',
      );
      expect(
        await repo.rows(
          "SELECT name FROM sqlite_master WHERE type='table' AND name LIKE 'memory_%'",
        ),
        hasLength(5),
      );
      final snapshots = await Directory('${root.path}/backups').list().toList();
      final backup = snapshots.singleWhere(
        (s) => s.path.contains('BeforeSchema24To26'),
      );
      expect(DatabaseSafety.inspect(backup.path), 24);
      await server.close();
      server = null;
      await DatabaseSafety.snapshot(backup.path, '${root.path}/rollback.db');
      expect(
        DatabaseSafety.inspect('${root.path}/rollback.db', maximumSchema: 24),
        24,
      );
      expect(
        () => DatabaseSafety.inspect('${root.path}/fly.db', maximumSchema: 24),
        throwsFormatException,
      );
    } finally {
      await server?.close();
      await root.delete(recursive: true);
    }
  });
  test('failed schema24 to25 upgrade restores original data and keeps both recovery copies', () async {
    final root = await Directory.systemTemp.createTemp(
      'fly-memory-failed-upgrade-',
    );
    try {
      final old = AppDatabase(NativeDatabase(File('${root.path}/fly.db')));
      await old.ensureBuiltInData();
      await old.customStatement(
        "INSERT INTO products(id,name,unit,created_at,updated_at) VALUES('kept','before failure','pcs',1,1)",
      );
      for (final name in [
        'memory_sources',
        'memory_revisions',
        'memory_items',
        'memory_update_states',
        'memory_suppressions',
      ]) {
        await old.customStatement('DROP TABLE $name');
      }
      await old.customStatement(
        'CREATE VIEW memory_items AS SELECT 1 AS marker',
      );
      await old.customStatement('PRAGMA user_version=24');
      await old.close();
      await expectLater(
        LocalBusinessServer.start(root.path, vault: _Vault()),
        throwsA(anything),
      );
      expect(DatabaseSafety.inspect('${root.path}/fly.db'), 24);
      final original = sqlite.sqlite3.open(
        '${root.path}/fly.db',
        mode: sqlite.OpenMode.readOnly,
      );
      try {
        expect(
          original
              .select("SELECT name FROM products WHERE id='kept'")
              .single['name'],
          'before failure',
        );
      } finally {
        original.close();
      }
      expect(await File('${root.path}/.fly-service.json').exists(), isFalse);
      final backups = await Directory('${root.path}/backups').list().toList();
      expect(backups.any((e) => e.path.contains('BeforeSchema24To26')), isTrue);
      expect(backups.any((e) => e.path.contains('FailedUpgrade-')), isTrue);
    } finally {
      await root.delete(recursive: true);
    }
  });
}
