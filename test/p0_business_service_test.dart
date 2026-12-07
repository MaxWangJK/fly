import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/local_service/business_service.dart';
import 'package:fly/core/local_service/model_codec.dart';
import 'package:fly/core/database/app_database.dart';

void main() {
  late AppDatabase db;
  late LocalBusinessService service;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.ensureBuiltInData();
    service = LocalBusinessService(db);
  });
  tearDown(() => db.close());

  test(
    'real customer and task commands preserve IDs, versions, outbox and fields',
    () async {
      final c = await service.command(
        commandId: const Uuid().v4(),
        operation: 'customer.create',
        body: {'name': '中文 客户', 'country': 'AU'},
      );
      final id = c['id'] as String;
      expect((await service.customer(id))!['name'], '中文 客户');
      final edited = customerFromJson(c.cast()).copyWith(
        companyName: 'Company',
        email: 'owner@example.com',
        notes: '备注',
      );
      final result = await service.command(
        commandId: const Uuid().v4(),
        operation: 'customer.update',
        id: id,
        body: customerJson(edited).cast(),
      );
      expect(result['id'], id);
      expect(result['version'], (c['version'] as int) + 1);
      expect(result['email'], 'owner@example.com');
      final t = await service.command(
        commandId: const Uuid().v4(),
        operation: 'task.create',
        body: {'title': '跟进客户', 'listId': 'inbox', 'importance': true},
      );
      final task = taskFromJson(t.cast()).copyWith(description: '链接与说明');
      final updated = await service.command(
        commandId: const Uuid().v4(),
        operation: 'task.update',
        id: task.id,
        body: taskJson(task).cast(),
      );
      expect(updated['description'], '链接与说明');
      expect((await service.query('tasks'))['items'], hasLength(1));
      expect((await service.query('customers'))['items'], hasLength(1));
      expect(
        (await db
                .customSelect('SELECT COUNT(*) AS c FROM sync_outbox')
                .getSingle())
            .read<int>('c'),
        greaterThan(0),
      );
    },
  );

  test(
    'idempotent retry is atomic and conflicting content or version is rejected',
    () async {
      final key = const Uuid().v4();
      final first = await service.command(
        commandId: key,
        operation: 'task.create',
        body: {'title': 'one'},
      );
      final again = await service.command(
        commandId: key,
        operation: 'task.create',
        body: {'title': 'one'},
      );
      expect(again, first);
      expect((await service.query('tasks'))['items'], hasLength(1));
      await expectLater(
        service.command(
          commandId: key,
          operation: 'task.create',
          body: {'title': 'different'},
        ),
        throwsA(
          isA<BusinessFailure>().having((e) => e.status, 'conflict', 409),
        ),
      );
      await service.command(
        commandId: const Uuid().v4(),
        operation: 'task.update',
        id: first['id'] as String,
        body: {...first, 'title': 'updated'},
      );
      await expectLater(
        service.command(
          commandId: const Uuid().v4(),
          operation: 'task.update',
          id: first['id'] as String,
          body: {...first, 'title': 'stale'},
        ),
        throwsA(
          isA<BusinessFailure>().having(
            (e) => e.code,
            'version',
            'version_conflict',
          ),
        ),
      );
    },
  );

  test(
    'invalid references, protected deletion and SQL operations roll back',
    () async {
      final before =
          (await db
                  .customSelect('SELECT COUNT(*) AS c FROM service_commands')
                  .getSingle())
              .read<int>('c');
      for (final operation in [
        'task.create',
        'customer.create',
        'sql.execute',
      ]) {
        final body = operation == 'task.create'
            ? {'title': 'bad', 'listId': 'missing'}
            : operation == 'customer.create'
            ? {'name': 'bad', 'categoryId': 'missing'}
            : {'sql': 'DELETE FROM customers'};
        await expectLater(
          service.command(
            commandId: const Uuid().v4(),
            operation: operation,
            body: body,
          ),
          throwsA(isA<BusinessFailure>()),
        );
      }
      expect(
        (await db
                .customSelect('SELECT COUNT(*) AS c FROM service_commands')
                .getSingle())
            .read<int>('c'),
        before,
      );
      final t = await service.command(
        commandId: const Uuid().v4(),
        operation: 'task.create',
        body: {'title': 'safe'},
      );
      await expectLater(
        service.command(
          commandId: const Uuid().v4(),
          operation: 'task.update',
          id: t['id'] as String,
          body: {...t, 'deletedAt': DateTime.now().toIso8601String()},
        ),
        throwsA(
          isA<BusinessFailure>().having(
            (e) => e.code,
            'protected',
            'protected_field',
          ),
        ),
      );
      await expectLater(
        service.command(
          commandId: const Uuid().v4(),
          operation: 'task.create',
          body: {'title': 'safe', 'sql': 'bad'},
        ),
        throwsA(isA<BusinessFailure>()),
      );
      expect((await service.query('tasks'))['items'], hasLength(1));
    },
  );

  test(
    'schema21 upgrades retain business IDs and add local command receipts',
    () async {
      final temp = await Directory.systemTemp.createTemp('fly-p0-schema-');
      final file = File('${temp.path}/fly.db');
      var old = AppDatabase(NativeDatabase(file));
      try {
        await old.ensureBuiltInData();
        final task = await LocalBusinessService(old).tasks
            .createTask(title: 'retained');
        await old.customStatement('DROP TABLE service_commands');
        await old.customStatement('PRAGMA user_version=21');
        await old.close();
        old = AppDatabase(NativeDatabase(file));
        expect(
          (await LocalBusinessService(old).task(task.id))!['title'],
          'retained',
        );
        expect(old.schemaVersion, 27);
        expect(
          (await old
                  .customSelect(
                    "SELECT name FROM sqlite_master WHERE name='service_commands'",
                  )
                  .get())
              .length,
          1,
        );
      } finally {
        await old.close();
        await temp.delete(recursive: true);
      }
    },
  );
}
