import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/business_service.dart';
import 'package:fly/core/storage/database_safety.dart';
import 'package:fly/shared/backup/backup_service.dart';

void main() {
  late Directory root;
  late AppDatabase db;
  late FlyBackupService backup;
  setUp(() async {
    root = await Directory.systemTemp.createTemp('fly-p0-restore-');
    db = AppDatabase(NativeDatabase(File('${root.path}/fly.db')));
    await db.ensureBuiltInData();
    await Directory('${root.path}/attachments').create();
    await File('${root.path}/attachments/说明.txt').writeAsString('original');
    await Directory('${root.path}/files').create();
    await File('${root.path}/files/photo.jpg').writeAsBytes([1, 2, 3]);
    backup = FlyBackupService(database: db, dataRootPath: root.path);
  });
  tearDown(() async {
    await db.close();
    await root.delete(recursive: true);
  });

  test(
    'full backup restores real records/files; pre-restore snapshot can undo',
    () async {
      final task = await LocalBusinessService(db).tasks
          .createTask(title: 'before');
      final original = await backup.createBackup(
        now: DateTime(2026, 11, 24, 10),
      );
      await LocalBusinessService(db).tasks
          .saveTask(task.copyWith(title: 'after'));
      await File('${root.path}/attachments/说明.txt').writeAsString('changed');
      final preRestore = await backup.createBackup(preRestore: true);
      final prepared = await backup.prepareRestore(original.path);
      await db.close();
      await backup.commitRestore(prepared);
      db = AppDatabase(NativeDatabase(File('${root.path}/fly.db')));
      expect(
        (await LocalBusinessService(db).task(task.id))!['title'],
        'before',
      );
      expect(
        await File('${root.path}/attachments/说明.txt').readAsString(),
        'original',
      );
      expect(await File('${root.path}/files/photo.jpg').readAsBytes(), [
        1,
        2,
        3,
      ]);
      final undo = await backup.prepareRestore(preRestore.path);
      await db.close();
      await backup.commitRestore(undo);
      db = AppDatabase(NativeDatabase(File('${root.path}/fly.db')));
      expect((await LocalBusinessService(db).task(task.id))!['title'], 'after');
    },
  );

  test('database-only restore leaves associated files in place', () async {
    final snapshot = await backup.createDatabaseBackup();
    final later = await LocalBusinessService(db).tasks
        .createTask(title: 'later');
    final prepared = await backup.prepareRestore(snapshot.path);
    expect(prepared.databaseOnly, isTrue);
    await db.close();
    await backup.commitRestore(prepared);
    db = AppDatabase(NativeDatabase(File('${root.path}/fly.db')));
    expect(await LocalBusinessService(db).task(later.id), isNull);
    expect(await File('${root.path}/files/photo.jpg').exists(), isTrue);
    expect(DatabaseSafety.inspect(snapshot.path), 22);
  });

  test(
    'a failed commit rolls original database and attachments back',
    () async {
      final task = await LocalBusinessService(db).tasks
          .createTask(title: 'retained');
      final stage = await Directory.systemTemp.createTemp('fly-p0-incomplete-');
      final prepared = PreparedRestore(
        directory: stage,
        metadata: BackupMetadata(
          backupVersion: 2,
          appVersion: 'test',
          databaseSchemaVersion: 22,
          createdAt: DateTime.now(),
        ),
      );
      await db.close();
      await expectLater(backup.commitRestore(prepared), throwsStateError);
      db = AppDatabase(NativeDatabase(File('${root.path}/fly.db')));
      expect(
        (await LocalBusinessService(db).task(task.id))!['title'],
        'retained',
      );
      expect(
        await File('${root.path}/attachments/说明.txt').readAsString(),
        'original',
      );
    },
  );

  test('unsafe archives and changed attachment checksums are rejected before commit', () async {
    final malicious = Archive()
      ..addFile(ArchiveFile('../escape.txt', 3, [1, 2, 3]));
    final file = File('${root.path}/bad.zip');
    await file.writeAsBytes(ZipEncoder().encode(malicious)!);
    await expectLater(backup.prepareRestore(file.path), throwsFormatException);
    final original = await backup.createBackup();
    final archive = ZipDecoder().decodeBytes(await original.readAsBytes());
    final changed = Archive();
    for (final entry in archive) {
      final bytes = entry.name == 'attachments/说明.txt'
          ? [9, 9, 9]
          : entry.content as List<int>;
      changed.addFile(
        ArchiveFile(entry.name, bytes.length, bytes)..isFile = entry.isFile,
      );
    }
    final tampered = File('${original.parent.path}/tampered.zip');
    await tampered.writeAsBytes(ZipEncoder().encode(changed)!);
    await expectLater(
      backup.prepareRestore(tampered.path),
      throwsFormatException,
    );
    expect((await db.select(db.taskLists).get()).isNotEmpty, isTrue);
  });

  test(
    'retention collects only unreferenced media; newest backup restores',
    () async {
      final first = await backup.createBackup(now: DateTime(2026, 11, 23));
      await first.setLastModified(DateTime(2026, 11, 23));
      await File('${root.path}/files/photo.jpg').writeAsBytes([4, 5, 6]);
      final last = await backup.createBackup(now: DateTime(2026, 11, 24));
      await last.setLastModified(DateTime(2026, 11, 24));
      await backup.cleanup(30, maximumCount: 1, now: DateTime(2026, 11, 24));
      expect(await first.exists(), isFalse);
      final objects = await Directory('${last.parent.path}/.fly-file-objects')
          .list()
          .toList();
      expect(objects, hasLength(1));
      final prepared = await backup.prepareRestore(last.path);
      expect(
        await File('${prepared.directory.path}/files/photo.jpg').readAsBytes(),
        [4, 5, 6],
      );
      await prepared.dispose();
    },
  );
}
