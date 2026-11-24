import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

typedef _SpaceNative = Int32 Function(
  Pointer<Utf16>,
  Pointer<Uint64>,
  Pointer<Uint64>,
  Pointer<Uint64>,
);
typedef _SpaceDart = int Function(
  Pointer<Utf16>,
  Pointer<Uint64>,
  Pointer<Uint64>,
  Pointer<Uint64>,
);

/// Returns bytes available to the current user, never assumes unknown means free.
Future<int> availableDiskBytes(String directory) async {
  if (Platform.isWindows) {
    final name = directory.toNativeUtf16();
    final available = calloc<Uint64>();
    final total = calloc<Uint64>();
    final free = calloc<Uint64>();
    try {
      final call = DynamicLibrary.open('kernel32.dll')
          .lookupFunction<_SpaceNative, _SpaceDart>('GetDiskFreeSpaceExW');
      if (call(name, available, total, free) == 0) {
        throw const FileSystemException('disk_capacity_unavailable');
      }
      return available.value;
    } finally {
      calloc.free(name);
      calloc.free(available);
      calloc.free(total);
      calloc.free(free);
    }
  }
  if (Platform.isMacOS || Platform.isLinux) {
    final result = await Process.run('/bin/df', [
      '-Pk',
      directory,
    ], runInShell: false);
    final lines = '${result.stdout}'.trim().split('\n');
    final fields = lines.last.trim().split(RegExp(r'\s+'));
    final blocks = fields.length >= 6 ? int.tryParse(fields[3]) : null;
    if (result.exitCode == 0 && blocks != null) return blocks * 1024;
  }
  throw const FileSystemException('disk_capacity_unavailable');
}
