import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/business_service.dart';
import 'package:fly/core/storage/data_paths.dart';
import 'package:fly/core/storage/data_root_service.dart';
import 'package:fly/core/storage/database_safety.dart';
import 'package:fly/core/storage/disk_capacity.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory workspace;
  late String root;
  setUp(() async {
    workspace = await Directory.systemTemp.createTemp('fly-p0-storage-');
    root = '${workspace.path}/原目录 data';
    await Directory(root).create();
    final db = AppDatabase(NativeDatabase(File('$root/fly.db')));
    await db.ensureBuiltInData();
    await LocalBusinessService(db).tasks.createTask(title: '保留');
    await db.close();
    await Directory('$root/attachments/木门').create(recursive: true);
    await File('$root/attachments/木门/a file.png').writeAsBytes([1, 2, 3]);
  });
  tearDown(() => workspace.delete(recursive: true));

  test(
    'safe snapshot restores actual WAL commits and rejects newer schema',
    () async {
      final db = AppDatabase(NativeDatabase(File('$root/fly.db')));
      await db.customStatement('PRAGMA journal_mode=WAL');
      final created = await LocalBusinessService(db).tasks
          .createTask(title: 'WAL data');
      final target = '${workspace.path}/copy.db';
      await DatabaseSafety.snapshot('$root/fly.db', target);
      await db.close();
      final copy = AppDatabase(NativeDatabase(File(target)));
      expect(
        (await LocalBusinessService(copy).task(created.id))!['title'],
        'WAL data',
      );
      await copy.customStatement('PRAGMA user_version=999');
      await copy.close();
      expect(() => DatabaseSafety.inspect(target), throwsFormatException);
    },
  );

  test(
    'directory migration preserves attachments, IDs, settings and source',
    () async {
      final service = FlyDataRootService(
        supportDirectory: Directory('${workspace.path}/support'),
      );
      await service.saveDataRoot(root);
      final target = '${workspace.path}/新磁盘 space';
      await service.migrateDataRoot(root, target);
      expect(await service.loadDataRoot(), p.normalize(target));
      expect(await File('$target/attachments/木门/a file.png').readAsBytes(), [
        1,
        2,
        3,
      ]);
      expect(await File('$root/fly.db').exists(), isTrue);
      expect(DatabaseSafety.inspect('$target/fly.db'), 22);
      expect((await DataPaths(target).usage())['attachments'], 3);
    },
  );

  test(
    'insufficient capacity and corrupt database never switch the source',
    () async {
      final service = FlyDataRootService(
        supportDirectory: Directory('${workspace.path}/support'),
        freeBytes: (_) async => 1,
      );
      await service.saveDataRoot(root);
      await expectLater(
        service.migrateDataRoot(root, '${workspace.path}/no-space'),
        throwsStateError,
      );
      expect(await service.loadDataRoot(), p.normalize(root));
      expect(DatabaseSafety.inspect('$root/fly.db'), 22);
      final normal = FlyDataRootService(
        supportDirectory: Directory('${workspace.path}/support'),
      );
      await File('$root/fly.db').writeAsString('corrupt');
      await expectLater(
        normal.migrateDataRoot(root, '${workspace.path}/bad-copy'),
        throwsA(anything),
      );
      expect(await normal.loadDataRoot(), p.normalize(root));
      await expectLater(
        normal.migrateDataRoot(root, '$root/nested'),
        throwsStateError,
      );
    },
  );

  test('schema upgrade creates validated pre-upgrade backup', () async {
    final db = AppDatabase(NativeDatabase(File('$root/fly.db')));
    await db.customStatement('PRAGMA user_version=21');
    await db.close();
    await DatabaseSafety.beforeOpen(root);
    final files = await Directory('$root/backups').list().toList();
    expect(files, hasLength(1));
    expect(DatabaseSafety.inspect(files.single.path), 21);
    expect(await availableDiskBytes(root), greaterThan(0));
  });
}
