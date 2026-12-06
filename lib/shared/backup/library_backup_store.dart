import 'backup_work_budget.dart';

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';
import 'package:archive/archive_io.dart';

/// Immutable sidecar objects prevent each daily ZIP from duplicating videos.
/// Objects are intentionally not garbage-collected with individual snapshots.
class LibraryBackupStore {
  static const manifestName = 'library-manifest.json';
  static const objectDirectory = '.fly-file-objects';

  /// Retained snapshots (including PreRestore) jointly own content objects.
  /// An unreadable snapshot aborts collection rather than guessing references.
  Future<void> collectUnreferenced(String backupDirectory) async {
    final root = Directory(backupDirectory);
    final referenced = <String>{};
    await for (final file in root.list(followLinks: false)) {
      if (file is! File || p.extension(file.path).toLowerCase() != '.zip') {
        continue;
      }
      final stream = InputFileStream(file.path);
      try {
        final archive = ZipDecoder().decodeBuffer(stream, verify: true);
        try {
          final manifest = archive.findFile(manifestName);
          if (manifest == null) continue;
          if (manifest.size > 32 * 1024 * 1024) return;
          final decoded = jsonDecode(
            utf8.decode(manifest.content as List<int>),
          );
          if (decoded is! Map || decoded['files'] is! List) return;
          for (final entry in decoded['files'] as List) {
            if (entry is! Map || entry['sha256'] is! String) return;
            referenced.add(entry['sha256'] as String);
          }
        } finally {
          await archive.clear();
        }
      } catch (_) {
        return;
      } finally {
        await stream.close();
      }
    }
    final objects = Directory(p.join(backupDirectory, objectDirectory));
    if (!await objects.exists()) return;
    await for (final file in objects.list(followLinks: false)) {
      if (file is File &&
          RegExp(r'^[a-f0-9]{64}$').hasMatch(p.basename(file.path)) &&
          !referenced.contains(p.basename(file.path))) {
        await file.delete();
      }
    }
  }

  Future<void> snapshot({
    required String dataRoot,
    required String backupDirectory,
    required String stage,
    BackupWorkBudget budget = const BackupWorkBudget(),
  }) async {
    final library = Directory(p.join(dataRoot, 'files'));
    final entries = <Map<String, Object>>[];
    if (await library.exists()) {
      await for (final entity in library.list(
        recursive: true,
        followLinks: false,
      )) {
        if (entity is! File || entity.path.endsWith('.importing')) continue;
        final hash = await budget.hash(entity);
        final size = await entity.length();
        final object = File(p.join(backupDirectory, objectDirectory, hash));
        if (!await object.exists()) {
          await object.parent.create(recursive: true);
          final partial = File('${object.path}.${const Uuid().v7()}.partial');
          try {
            await budget.copy(entity, partial.path);
            if ((await budget.hash(partial)) != hash) {
              throw StateError('备份期间库文件发生变化，请重试');
            }
            await partial.rename(object.path);
          } finally {
            if (await partial.exists()) await partial.delete();
          }
        } else if (await object.length() != size ||
            (await budget.hash(object)) != hash) {
          throw StateError('文件备份对象校验失败：$hash');
        }
        await budget.yieldFile();
        entries.add({
          'relativePath': p.relative(entity.path, from: dataRoot),
          'sha256': hash,
          'size': size,
        });
      }
    }
    await File(
      p.join(stage, manifestName),
    ).writeAsString(jsonEncode({'version': 1, 'files': entries}), flush: true);
  }

  Future<void> restore({
    required String packageDirectory,
    required String stage,
  }) async {
    final manifest = File(p.join(stage, manifestName));
    if (!await manifest.exists()) throw const FormatException('备份缺少库文件清单');
    final decoded = jsonDecode(await manifest.readAsString());
    if (decoded is! Map ||
        decoded['version'] != 1 ||
        decoded['files'] is! List) {
      throw const FormatException('库文件清单格式无效');
    }
    final targets = <String>{};
    for (final value in decoded['files'] as List) {
      if (value is! Map ||
          value['relativePath'] is! String ||
          value['sha256'] is! String ||
          value['size'] is! int) {
        throw const FormatException('无效库文件条目');
      }
      final relative = value['relativePath'] as String;
      final hash = value['sha256'] as String;
      final target = p.normalize(p.join(stage, relative));
      if (p.isAbsolute(relative) ||
          !p.isWithin(p.join(stage, 'files'), target) ||
          !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) ||
          !targets.add(target.toLowerCase())) {
        throw const FormatException('库文件路径或摘要无效');
      }
      final object = File(p.join(packageDirectory, objectDirectory, hash));
      if (!await object.exists() || await object.length() != value['size']) {
        throw StateError('缺少备份文件对象，请同时复制 .fly-file-objects 文件夹');
      }
      if ((await sha256.bind(object.openRead()).first).toString() != hash) {
        throw StateError('备份文件摘要校验失败');
      }
      await File(target).parent.create(recursive: true);
      await object.copy(target);
    }
    await Directory(p.join(stage, 'files')).create(recursive: true);
    await manifest.delete();
  }
}
