import 'backup_work_budget.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

import '../../core/database/app_database.dart';
import '../../config/app_version.dart';
import 'library_backup_store.dart';
import 'backup_manifest.dart';
import '../../core/storage/database_safety.dart';
import '../../core/storage/disk_capacity.dart';

class BackupSettings {
  const BackupSettings({
    this.enabled = true,
    this.retentionDays = 7,
    this.directory,
    this.maximumCount = 30,
    this.maximumBytes = 5 * 1024 * 1024 * 1024,
  });

  final bool enabled;
  final int retentionDays;
  final String? directory;
  final int maximumCount;
  final int maximumBytes;

  BackupSettings copyWith({
    bool? enabled,
    int? retentionDays,
    String? directory,
    int? maximumCount,
    int? maximumBytes,
  }) => BackupSettings(
    enabled: enabled ?? this.enabled,
    retentionDays: retentionDays ?? this.retentionDays,
    directory: directory ?? this.directory,
    maximumCount: maximumCount ?? this.maximumCount,
    maximumBytes: maximumBytes ?? this.maximumBytes,
  );
}

class BackupMetadata {
  const BackupMetadata({
    required this.backupVersion,
    required this.appVersion,
    required this.databaseSchemaVersion,
    required this.createdAt,
    this.dataRootPath,
  });

  final int backupVersion;
  final String appVersion;
  final int databaseSchemaVersion;
  final DateTime createdAt;
  final String? dataRootPath;

  Map<String, Object?> toJson() => {
    'backupVersion': backupVersion,
    'appVersion': appVersion,
    'databaseSchemaVersion': databaseSchemaVersion,
    'createdAt': createdAt.toUtc().toIso8601String(),
    if (dataRootPath != null) 'dataRootPath': dataRootPath,
  };

  factory BackupMetadata.fromJson(Map<String, Object?> json) => BackupMetadata(
    backupVersion: (json['backupVersion'] as num?)?.toInt() ?? 0,
    appVersion: json['appVersion'] as String? ?? '',
    databaseSchemaVersion:
        (json['databaseSchemaVersion'] as num?)?.toInt() ?? 0,
    createdAt: DateTime.parse(json['createdAt'] as String).toLocal(),
    dataRootPath: json['dataRootPath'] as String?,
  );
}

class PreparedRestore {
  const PreparedRestore({
    required this.directory,
    required this.metadata,
    this.databaseOnly = false,
  });

  final Directory directory;
  final BackupMetadata metadata;
  final bool databaseOnly;

  Future<void> dispose() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  }
}

class FlyBackupService {
  FlyBackupService({
    required this.database,
    required this.dataRootPath,
    this.appVersion = flyAppVersion,
  });

  final AppDatabase database;
  final String dataRootPath;
  final String appVersion;

  static const backupVersion = 2;
  static const _settingEnabled = 'backup.enabled';
  static const _settingRetention = 'backup.retentionDays';
  static const _settingDirectory = 'backup.directory';
  static const _settingLastDate = 'backup.lastDate';
  static const _settingCount = 'backup.maximumCount';
  static const _settingBytes = 'backup.maximumBytes';

  /// A separate connection keeps VACUUM off the UI connection's request queue;
  /// file hashing and ZIP compression also remain entirely in this worker.
  static Future<void> runAutomaticBackupInBackground(String root) =>
      Isolate.run(() async {
        final database = AppDatabase(
          NativeDatabase(File(p.join(root, 'fly.db'))),
        );
        try {
          await FlyBackupService(
            database: database,
            dataRootPath: root,
          ).runDailyBackupIfDue();
        } finally {
          await database.close();
        }
      });

  Future<bool> automaticBackupDue() async {
    final settings = await loadSettings();
    if (!settings.enabled) return false;
    final last = await (database.select(
      database.appSettings,
    )..where((s) => s.key.equals(_settingLastDate))).getSingleOrNull();
    return last?.value != _dateKey(DateTime.now());
  }

  Future<void> markAutomaticBackupSucceeded() async {
    await database
        .into(database.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: _settingLastDate,
            value: _dateKey(DateTime.now()),
            updatedAt: DateTime.now(),
          ),
        );
  }

  static Future<String> finishAutomaticSnapshot(String snapshot, String root) =>
      Isolate.run(() async {
        final db = AppDatabase(NativeDatabase(File(snapshot)));
        try {
          final backup = FlyBackupService(database: db, dataRootPath: root);
          final settings = await backup.loadSettings();
          final file = await backup.createBackup(
            directory: settings.directory,
            lowImpact: true,
            validateReferences: true,
          );
          await backup.cleanup(
            settings.retentionDays,
            directory: settings.directory,
            maximumCount: settings.maximumCount,
            maximumBytes: settings.maximumBytes,
          );
          return file.path;
        } finally {
          await db.close();
        }
      });
  Future<void> _validateSnapshotFiles(
    Directory stage,
    BackupWorkBudget budget,
  ) async {
    final manifest = jsonDecode(
      await File(p.join(stage.path, LibraryBackupStore.manifestName))
          .readAsString(),
    ) as Map;
    final library = {
      for (final item in manifest['files'] as List)
        (item as Map)['relativePath'].toString().replaceAll('\\', '/'): item,
    };
    final records = await (database.select(
      database.attachments,
    )..where((a) => a.deletedAt.isNull())).get();
    for (final record in records) {
      final relative = record.relativePath.replaceAll('\\', '/');
      final path = p.normalize(p.join(stage.path, relative));
      if (!p.isWithin(stage.path, path)) {
        throw const FormatException('backup_reference_outside_root');
      }
      final indexed = library[relative];
      if (indexed != null) {
        if (indexed['size'] != record.fileSize ||
            (record.sha256 != null && indexed['sha256'] != record.sha256)) {
          throw const FormatException('backup_source_changed');
        }
      } else {
        final file = File(path);
        if (!await file.exists() || await file.length() != record.fileSize) {
          throw const FormatException('backup_source_unavailable');
        }
        if (record.sha256 != null && await budget.hash(file) != record.sha256) {
          throw const FormatException('backup_source_changed');
        }
      }
      await budget.yieldFile();
    }
  }

  void _checkBackupDirectory(String directory) {
    final root = p.normalize(p.absolute(dataRootPath));
    final output = p.normalize(p.absolute(directory));
    final defaultDirectory = p.join(root, 'backups');
    if (p.isWithin(root, output) && !p.equals(output, defaultDirectory)) {
      throw ArgumentError.value(
        directory,
        'directory',
        '数据目录内只允许使用 FlyData/backups；其他位置会使备份递归包含自身。',
      );
    }
  }

  Future<BackupSettings> loadSettings() async {
    final rows =
        await (database.select(database.appSettings)..where(
              (row) => row.key.isIn([
                _settingEnabled,
                _settingRetention,
                _settingDirectory,
                _settingCount,
                _settingBytes,
              ]),
            ))
            .get();
    final values = {for (final row in rows) row.key: row.value};
    final retention = int.tryParse(values[_settingRetention] ?? '') ?? 7;
    return BackupSettings(
      enabled: values[_settingEnabled] != 'false',
      retentionDays: retention == 30 ? 30 : 7,
      directory: (values[_settingDirectory]?.trim().isEmpty ?? true)
          ? null
          : values[_settingDirectory],
      maximumCount: (int.tryParse(values[_settingCount] ?? '') ?? 30).clamp(
        1,
        365,
      ),
      maximumBytes:
          (int.tryParse(values[_settingBytes] ?? '') ?? 5 * 1024 * 1024 * 1024)
              .clamp(100 * 1024 * 1024, 1024 * 1024 * 1024 * 1024),
    );
  }

  Future<void> saveSettings(BackupSettings settings) async {
    final now = DateTime.now();
    for (final entry in {
      _settingEnabled: settings.enabled.toString(),
      _settingRetention: settings.retentionDays.toString(),
      _settingDirectory: settings.directory ?? '',
      _settingCount: settings.maximumCount.toString(),
      _settingBytes: settings.maximumBytes.toString(),
    }.entries) {
      await database
          .into(database.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: entry.key,
              value: entry.value,
              updatedAt: now,
            ),
          );
    }
  }

  Future<File?> runDailyBackupIfDue({DateTime? now}) async {
    final settings = await loadSettings();
    if (!settings.enabled) return null;
    final current = now ?? DateTime.now();
    final last = await (database.select(
      database.appSettings,
    )..where((row) => row.key.equals(_settingLastDate))).getSingleOrNull();
    final today = _dateKey(current);
    if (last?.value == today) return null;
    final result = await createBackup(
      directory: settings.directory,
      now: current,
      lowImpact: true,
      validateReferences: true,
    );
    await database
        .into(database.appSettings)
        .insertOnConflictUpdate(
          AppSettingsCompanion.insert(
            key: _settingLastDate,
            value: today,
            updatedAt: current,
          ),
        );
    await cleanup(
      settings.retentionDays,
      directory: settings.directory,
      now: current,
      maximumCount: settings.maximumCount,
      maximumBytes: settings.maximumBytes,
    );
    return result;
  }

  Future<File> createBackup({
    String? directory,
    DateTime? now,
    bool preRestore = false,
    bool lowImpact = false,
    bool validateReferences = false,
  }) async {
    final budget = BackupWorkBudget(lowImpact: lowImpact);
    final createdAt = now ?? DateTime.now();
    final outputDirectory = Directory(
      directory == null || directory.trim().isEmpty
          ? p.join(dataRootPath, 'backups')
          : p.normalize(p.absolute(directory)),
    );
    _checkBackupDirectory(outputDirectory.path);
    await outputDirectory.create(recursive: true);
    final prefix = preRestore ? 'PreRestore' : 'FlyBackup';
    final stamp =
        '${createdAt.year.toString().padLeft(4, '0')}'
        '${createdAt.month.toString().padLeft(2, '0')}'
        '${createdAt.day.toString().padLeft(2, '0')}-'
        '${createdAt.hour.toString().padLeft(2, '0')}'
        '${createdAt.minute.toString().padLeft(2, '0')}'
        '${createdAt.second.toString().padLeft(2, '0')}';
    var output = File(p.join(outputDirectory.path, '$prefix-$stamp.zip'));
    var sequence = 1;
    while (await output.exists()) {
      output = File(
        p.join(outputDirectory.path, '$prefix-$stamp-${sequence++}.zip'),
      );
    }
    final stage = await Directory.systemTemp.createTemp('fly-backup-stage-');
    try {
      final snapshot = p.join(stage.path, 'fly.db');
      await database.customStatement('VACUUM INTO ?', [snapshot]);
      await _copyBusinessData(Directory(dataRootPath), stage, budget: budget);
      await LibraryBackupStore().snapshot(
        dataRoot: dataRootPath,
        backupDirectory: outputDirectory.path,
        stage: stage.path,
        budget: budget,
      );
      final metadata = BackupMetadata(
        backupVersion: backupVersion,
        appVersion: appVersion,
        databaseSchemaVersion: database.schemaVersion,
        createdAt: createdAt,
      );
      await File(p.join(stage.path, 'metadata.json')).writeAsString(
        const JsonEncoder.withIndent(' ').convert(metadata.toJson()),
        flush: true,
      );
      if (validateReferences) await _validateSnapshotFiles(stage, budget);
      await writeBackupManifest(stage, budget: budget);
      final partial = File('${output.path}.partial');
      final encoder = ZipFileEncoder();
      var closed = false;
      try {
        encoder.create(
          partial.path,
          level: lowImpact ? ZipFileEncoder.STORE : ZipFileEncoder.GZIP,
        );
        // archive.zipDirectoryAsync opens a Future for every file. Explicitly
        // await each entry to bound file handles, memory and compression bursts.
        await for (final file in stage.list(
          recursive: true,
          followLinks: false,
        )) {
          if (file is File) {
            await encoder.addFile(
              file,
              p.relative(file.path, from: stage.path),
              lowImpact ? ZipFileEncoder.STORE : ZipFileEncoder.GZIP,
            );
            await budget.yieldFile();
          }
        }
        await encoder.close();
        closed = true;
        await partial.rename(output.path);
        return output;
      } finally {
        if (!closed) {
          try {
            await encoder.close();
          } catch (_) {}
        }
        if (await partial.exists()) await partial.delete();
      }
    } finally {
      if (await stage.exists()) await stage.delete(recursive: true);
    }
  }

  Future<void> cleanup(
    int retentionDays, {
    String? directory,
    DateTime? now,
    int maximumCount = 30,
    int maximumBytes = 5 * 1024 * 1024 * 1024,
  }) async {
    final root = Directory(
      directory == null || directory.trim().isEmpty
          ? p.join(dataRootPath, 'backups')
          : p.normalize(p.absolute(directory)),
    );
    _checkBackupDirectory(root.path);
    if (!await root.exists()) return;
    final cutoff = (now ?? DateTime.now()).subtract(
      Duration(days: retentionDays),
    );
    final candidates = <File>[];
    await for (final entry in root.list(followLinks: false)) {
      if (entry is! File ||
          !RegExp(r'^FlyBackup-\d{8}-\d{6}(?:-\d+)?\.zip$')
              .hasMatch(p.basename(entry.path))) {
        continue;
      }
      candidates.add(entry);
    }
    candidates.sort(
      (a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()),
    );
    var count = 0;
    var bytes = 0;
    for (final entry in candidates) {
      final size = await entry.length();
      // Keep the latest valid recovery point even if it alone exceeds the cap.
      final remove =
          count > 0 &&
          (count >= maximumCount ||
              bytes + size > maximumBytes ||
              (await entry.lastModified()).isBefore(cutoff));
      if (remove) {
        await entry.delete();
      } else {
        count++;
        bytes += size;
      }
    }
    await LibraryBackupStore().collectUnreferenced(root.path);
    Future<int> size() async {
      var total = 0;
      await for (final file in root.list(recursive: true, followLinks: false)) {
        if (file is File) total += await file.length();
      }
      return total;
    }

    // Include shared media objects in the cap. Never sacrifice the newest copy
    // or PreRestore/BeforeSchema recovery points to meet a soft capacity limit.
    final kept = <File>[];
    for (final file in candidates) {
      if (await file.exists()) kept.add(file);
    }
    while (kept.length > 1 && await size() > maximumBytes) {
      await kept.removeLast().delete();
      await LibraryBackupStore().collectUnreferenced(root.path);
    }
  }

  Future<File> createDatabaseBackup({String? directory}) async {
    final root = directory ?? p.join(dataRootPath, 'backups');
    _checkBackupDirectory(root);
    await Directory(root).create(recursive: true);
    final file = File(
      p.join(
        root,
        'DatabaseBackup-${DateTime.now().microsecondsSinceEpoch}.db',
      ),
    );
    await database.customStatement('VACUUM INTO ?', [file.path]);
    DatabaseSafety.inspect(file.path);
    return file;
  }

  Future<List<File>> listBackups() async {
    final settings = await loadSettings();
    final root = Directory(
      settings.directory ?? p.join(dataRootPath, 'backups'),
    );
    _checkBackupDirectory(root.path);
    if (!await root.exists()) return [];
    final files = await root
        .list(followLinks: false)
        .where(
          (file) =>
              file is File &&
              RegExp(
                r'^(FlyBackup|PreRestore|DatabaseBackup|BeforeSchema)[a-zA-Z0-9_-]*\.(zip|db)$',
              ).hasMatch(p.basename(file.path)),
        )
        .cast<File>()
        .toList();
    files.sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
    return files;
  }

  /// The trusted UI obtains confirmation before deleting a recovery point.
  Future<void> deleteBackup(String path) async {
    final files = await listBackups();
    final matches = files.where(
      (file) => p.equals(
        p.normalize(p.absolute(file.path)),
        p.normalize(p.absolute(path)),
      ),
    );
    if (matches.length != 1) {
      throw const FileSystemException('backup_not_found');
    }
    final file = matches.single;
    await file.delete();
    await LibraryBackupStore().collectUnreferenced(file.parent.path);
  }

  Future<PreparedRestore> prepareRestore(String packagePath) async {
    final package = File(packagePath);
    if (await package.exists() &&
        p.extension(package.path).toLowerCase() == '.db') {
      final version = DatabaseSafety.inspect(package.path);
      final stage = await Directory.systemTemp.createTemp('fly-db-restore-');
      try {
        await DatabaseSafety.snapshot(
          package.path,
          p.join(stage.path, 'fly.db'),
        );
        return PreparedRestore(
          directory: stage,
          databaseOnly: true,
          metadata: BackupMetadata(
            backupVersion: backupVersion,
            appVersion: appVersion,
            databaseSchemaVersion: version,
            createdAt: DateTime.now(),
          ),
        );
      } catch (_) {
        await stage.delete(recursive: true);
        rethrow;
      }
    }
    if (!await package.exists() ||
        p.extension(package.path).toLowerCase() != '.zip') {
      throw const FormatException('请选择有效的 Fly ZIP 备份包。');
    }
    final stage = await Directory.systemTemp.createTemp('fly-restore-stage-');
    try {
      // A disk-backed stream avoids loading a potentially large ZIP into RAM.
      final input = InputFileStream(package.path);
      try {
        final archive = ZipDecoder().decodeBuffer(input, verify: true);
        try {
          final bytes = validateBackupArchive(archive);
          if (await availableDiskBytes(stage.path) < bytes + 64 * 1024 * 1024) {
            throw const FileSystemException('restore_insufficient_space');
          }
          await extractArchiveToDiskAsync(
            archive,
            stage.path,
            asyncWrite: true,
          );
        } finally {
          await archive.clear();
        }
      } finally {
        await input.close();
      }
      final metadataFile = File(p.join(stage.path, 'metadata.json'));
      final databaseFile = File(p.join(stage.path, 'fly.db'));
      if (!await metadataFile.exists() || !await databaseFile.exists()) {
        throw const FormatException('备份缺少 metadata.json 或 fly.db。');
      }
      final decoded = jsonDecode(await metadataFile.readAsString());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('备份元数据格式无效。');
      }
      final metadata = BackupMetadata.fromJson(decoded);
      if (metadata.backupVersion < 1 ||
          metadata.backupVersion > backupVersion) {
        throw const FormatException('当前 Fly 不支持该备份包版本。');
      }
      if (metadata.databaseSchemaVersion > database.schemaVersion) {
        throw StateError(
          '备份数据库版本 ${metadata.databaseSchemaVersion} 高于当前版本 '
          '${database.schemaVersion}，无法安全恢复。',
        );
      }
      await verifyBackupManifest(stage);
      if (metadata.backupVersion >= 2) {
        await LibraryBackupStore().restore(
          packageDirectory: package.parent.path,
          stage: stage.path,
        );
      }
      DatabaseSafety.inspect(databaseFile.path);
      return PreparedRestore(directory: stage, metadata: metadata);
    } on Object {
      if (await stage.exists()) await stage.delete(recursive: true);
      rethrow;
    }
  }

  Future<void> commitRestore(PreparedRestore prepared) async {
    final target = Directory(dataRootPath);
    final rollback = Directory(
      p.join(
        target.parent.path,
        '.fly-restore-rollback-${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    await rollback.create(recursive: true);
    final managedNames = <String>{
      'fly.db',
      'fly.db-wal',
      'fly.db-shm',
      if (!prepared.databaseOnly) ...[
        'files',
        'attachments',
        'orders',
        'customers',
      ],
      for (final entity in await prepared.directory.list().toList())
        if (p.basename(entity.path) != 'metadata.json') p.basename(entity.path),
    };
    final movedCurrent = <String>[];
    final movedIncoming = <String>[];
    var safeToRemoveRollback = false;
    try {
      for (final name in managedNames) {
        final currentPath = p.join(target.path, name);
        if (await FileSystemEntity.type(currentPath) ==
            FileSystemEntityType.notFound) {
          continue;
        }
        await _renameEntity(currentPath, p.join(rollback.path, name));
        movedCurrent.add(name);
      }
      for (final entity in await prepared.directory.list().toList()) {
        final name = p.basename(entity.path);
        if (name == 'metadata.json') continue;
        await _renameEntity(entity.path, p.join(target.path, name));
        movedIncoming.add(name);
      }
      if (!await File(p.join(target.path, 'fly.db')).exists()) {
        throw StateError('恢复后的数据目录缺少 fly.db。');
      }
      safeToRemoveRollback = true;
    } on Object {
      for (final name in movedIncoming.reversed) {
        await _deleteEntity(p.join(target.path, name));
      }
      for (final name in movedCurrent.reversed) {
        await _renameEntity(
          p.join(rollback.path, name),
          p.join(target.path, name),
        );
      }
      safeToRemoveRollback = true;
      rethrow;
    } finally {
      // Never delete the only remaining original if rollback itself fails.
      if (safeToRemoveRollback && await rollback.exists()) {
        await rollback.delete(recursive: true);
      }
      await prepared.dispose();
    }
  }

  Future<void> _copyBusinessData(
    Directory source,
    Directory target, {
    BackupWorkBudget budget = const BackupWorkBudget(),
  }) async {
    await for (final entity in source.list(followLinks: false)) {
      final name = p.basename(entity.path);
      if ({
        'fly.db',
        'fly.db-wal',
        'fly.db-shm',
        'backups',
        'logs',
        'files',
        'cache',
        '.fly-service.lock',
        '.fly-service.json',
        'config',
        LibraryBackupStore.objectDirectory,
      }.contains(name)) {
        continue;
      }
      await _copyEntity(entity, p.join(target.path, name), budget: budget);
    }
  }

  Future<void> _copyEntity(
    FileSystemEntity entity,
    String destination, {
    BackupWorkBudget budget = const BackupWorkBudget(),
  }) async {
    if (entity is File) {
      await File(destination).parent.create(recursive: true);
      await budget.copy(entity, destination);
      await budget.yieldFile();
      return;
    }
    if (entity is Directory) {
      final directory = Directory(destination);
      await directory.create(recursive: true);
      await for (final child in entity.list(followLinks: false)) {
        await _copyEntity(
          child,
          p.join(destination, p.basename(child.path)),
          budget: budget,
        );
      }
    }
  }

  Future<void> _renameEntity(String source, String destination) async {
    await Directory(p.dirname(destination)).create(recursive: true);
    final type = await FileSystemEntity.type(source);
    try {
      if (type == FileSystemEntityType.file) {
        await File(source).rename(destination);
      } else if (type == FileSystemEntityType.directory) {
        await Directory(source).rename(destination);
      }
    } on FileSystemException {
      final entity = type == FileSystemEntityType.file
          ? File(source)
          : Directory(source);
      try {
        await _copyEntity(entity, destination);
        await _deleteEntity(source);
      } on Object {
        // A cross-volume copy can fail after creating part of the target.
        // Remove that partial target so commitRestore can put the rollback
        // entity back at the original path without a name collision.
        await _deleteEntity(destination);
        rethrow;
      }
    }
  }

  Future<void> _deleteEntity(String path) async {
    final type = await FileSystemEntity.type(path);
    if (type == FileSystemEntityType.file) {
      await File(path).delete();
    } else if (type == FileSystemEntityType.directory) {
      await Directory(path).delete(recursive: true);
    }
  }

  String _dateKey(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-'
      '${value.month.toString().padLeft(2, '0')}-'
      '${value.day.toString().padLeft(2, '0')}';
}
