import 'backup_work_budget.dart';

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:path/path.dart' as p;

const backupManifestName = 'backup-manifest.json';

Future<Map<String, Object?>> backupInventory(
  Directory root, {
  BackupWorkBudget budget = const BackupWorkBudget(),
}) async {
  final result = <String, Object?>{};
  await for (final file in root.list(recursive: true, followLinks: false)) {
    if (file is! File || p.basename(file.path) == backupManifestName) continue;
    result[p.relative(file.path, from: root.path).replaceAll('\\', '/')] = {
      'size': await file.length(),
      'sha256': await budget.hash(file),
    };
  }
  return result;
}

Future<void> writeBackupManifest(
  Directory root, {
  BackupWorkBudget budget = const BackupWorkBudget(),
}) async {
  await File(p.join(root.path, backupManifestName)).writeAsString(
    jsonEncode({
      'version': 1,
      'files': await backupInventory(root, budget: budget),
    }),
    flush: true,
  );
}

Future<void> verifyBackupManifest(Directory root) async {
  final file = File(p.join(root.path, backupManifestName));
  // Historical v1/v2 packages predate the additional complete SHA-256 manifest.
  if (!await file.exists()) return;
  final manifest = jsonDecode(await file.readAsString());
  if (manifest is! Map ||
      manifest['version'] != 1 ||
      manifest['files'] is! Map) {
    throw const FormatException('invalid_backup_manifest');
  }
  final actual = await backupInventory(root);
  final expected = manifest['files'] as Map;
  if (actual.length != expected.length ||
      actual.entries.any(
        (entry) => jsonEncode(entry.value) != jsonEncode(expected[entry.key]),
      )) {
    throw const FormatException('backup_checksum_failed');
  }
}

/// Validate before extracting anything, including Windows names on other hosts.
int validateBackupArchive(Archive archive) {
  if (archive.length > 100000) {
    throw const FormatException('too_many_backup_files');
  }
  final names = <String>{};
  var bytes = 0;
  for (final file in archive) {
    final name = file.name.replaceAll('\\', '/');
    final segments = name.split('/');
    if (file.isSymbolicLink ||
        name.startsWith('/') ||
        name.contains(':') ||
        segments.any(
          (part) => part == '..' || part.endsWith('.') || part.endsWith(' '),
        ) ||
        segments.any(
          (part) => RegExp(
            r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(\.|$)',
            caseSensitive: false,
          ).hasMatch(part),
        ) ||
        name.contains('\u0000') ||
        !names.add(name.toLowerCase()) ||
        name.startsWith('.fly-service') ||
        {
          'backups',
          'logs',
          'cache',
          'config',
          '.fly-file-objects',
          'fly.db-wal',
          'fly.db-shm',
        }.contains(segments.first)) {
      throw const FormatException('unsafe_backup_path');
    }
    bytes += file.size;
    if (bytes > 50 * 1024 * 1024 * 1024) {
      throw const FormatException('backup_too_large');
    }
  }
  return bytes;
}
