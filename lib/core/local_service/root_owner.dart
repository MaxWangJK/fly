import 'dart:io';

import '../storage/data_paths.dart';

final class RootOwner {
  RootOwner._(this.root, this._handle);
  final String root;
  final RandomAccessFile _handle;
  static Future<RootOwner> acquire(String root) async {
    final directory = await Directory(root).create(recursive: true);
    final canonical = await directory.resolveSymbolicLinks();
    final handle = await File(DataPaths(canonical).serviceLock)
        .open(mode: FileMode.append);
    try {
      await handle.lock(FileLock.exclusive, 0, 1);
      return RootOwner._(canonical, handle);
    } catch (_) {
      await handle.close();
      throw StateError('data_root_in_use');
    }
  }

  Future<void> release() async {
    await _handle.unlock(0, 1);
    await _handle.close();
  }
}
