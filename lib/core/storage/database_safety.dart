import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

import 'data_paths.dart';

/// Native SQLite Backup API, including committed WAL pages; no active DB copy.
final class DatabaseSafety {
  static const supportedSchema = 26;

  static int inspect(String path, {int maximumSchema = supportedSchema}) {
    final db = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      final version =
          db.select('PRAGMA user_version').single.values.single as int;
      if (version > maximumSchema) {
        throw const FormatException('database_version_too_new');
      }
      final result = db.select('PRAGMA integrity_check');
      if (result.length != 1 || result.single.values.single != 'ok') {
        throw const FormatException('database_integrity_failed');
      }
      if (db.select('PRAGMA foreign_key_check').isNotEmpty) {
        throw const FormatException('database_references_failed');
      }
      return version;
    } finally {
      db.close();
    }
  }

  static Future<void> snapshot(
    String source,
    String target, {
    Database? connection,
  }) async {
    if (await File(target).exists()) {
      throw const FileSystemException('backup_already_exists');
    }
    await File(target).parent.create(recursive: true);
    final input = connection ?? sqlite3.open(source, mode: OpenMode.readOnly);
    Database? output;
    var completed = false;
    try {
      input.execute('PRAGMA busy_timeout=10000');
      output = sqlite3.open(target);
      await input.backup(output, nPage: 128).drain<void>();
      output.execute('PRAGMA journal_mode=DELETE');
      output.close();
      output = null;
      inspect(target);
      completed = true;
    } finally {
      output?.close();
      if (connection == null) input.close();
      if (!completed && await File(target).exists()) {
        await File(target).delete();
      }
    }
  }

  /// Must run while the root owner lock is held, before Drift opens/migrates.
  static Future<String?> beforeOpen(String root, {Database? connection}) async {
    final paths = DataPaths(root);
    if (!await File(paths.database).exists()) return null;
    final probe =
        connection ?? sqlite3.open(paths.database, mode: OpenMode.readOnly);
    final int version;
    final bool empty;
    try {
      version = probe.select('PRAGMA user_version').single.values.single as int;
      empty = probe
          .select("SELECT name FROM sqlite_master WHERE type='table'")
          .isEmpty;
    } finally {
      if (connection == null) probe.close();
    }
    if (version > supportedSchema) {
      throw const FormatException('database_version_too_new');
    }
    if (version < supportedSchema && !empty) {
      final target = p.join(
        paths.backups,
        'BeforeSchema${version}To$supportedSchema-${DateTime.now().microsecondsSinceEpoch}.db',
      );
      await snapshot(paths.database, target, connection: connection);
      return target;
    }
    return null;
  }

  static Future<void> restoreFailedUpgrade(
    String root,
    String snapshotPath,
  ) async {
    inspect(snapshotPath);
    final paths = DataPaths(root);
    final retained = Directory(
      p.join(
        paths.backups,
        'FailedUpgrade-${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    await retained.create(recursive: true);
    final moved = <String>[];
    try {
      for (final suffix in ['', '-wal', '-shm']) {
        final file = File('${paths.database}$suffix');
        if (await file.exists()) {
          await file.rename(p.join(retained.path, 'fly.db$suffix'));
          moved.add(suffix);
        }
      }
      await snapshot(snapshotPath, paths.database);
    } catch (_) {
      if (moved.contains('') && await File(paths.database).exists()) {
        await File(paths.database).delete();
      }
      for (final suffix in moved) {
        await File(p.join(retained.path, 'fly.db$suffix'))
            .rename('${paths.database}$suffix');
      }
      rethrow;
    }
    // Retain the failed files for diagnosis/manual recovery, never discard them.
  }
}
