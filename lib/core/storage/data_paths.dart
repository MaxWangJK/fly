import 'dart:io';

import 'package:path/path.dart' as p;

/// Retains the established layout so existing relative attachment paths survive.
final class DataPaths {
  DataPaths(String root) : root = p.normalize(p.absolute(root));
  final String root;
  String get database => p.join(root, 'fly.db');
  String get backups => p.join(root, 'backups');
  String get cache => p.join(root, 'cache');
  String get serviceLock => p.join(root, '.fly-service.lock');
  String get discovery => p.join(root, '.fly-service.json');
  String child(String relative) {
    final target = p.normalize(p.join(root, relative));
    if (p.isAbsolute(relative) || !p.isWithin(root, target)) {
      throw const FileSystemException('invalid_relative_path');
    }
    return target;
  }

  Future<Map<String, int>> usage() async {
    final result = <String, int>{};
    await for (final file in Directory(
      root,
    ).list(recursive: true, followLinks: false)) {
      if (file is! File) continue;
      final name = p.split(p.relative(file.path, from: root)).first;
      final bytes = await file.length();
      result.update(name, (n) => n + bytes, ifAbsent: () => bytes);
    }
    return result;
  }
}
