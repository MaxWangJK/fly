import 'dart:io';

import 'package:crypto/crypto.dart';

/// One bounded I/O stream at a time. Automatic work deliberately yields instead
/// of competing continuously with foreground editing and media playback.
class BackupWorkBudget {
  const BackupWorkBudget({this.lowImpact = false});
  final bool lowImpact;
  Stream<List<int>> read(File file) async* {
    await for (final block in file.openRead()) {
      yield block;
      if (lowImpact) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
    }
  }

  Future<String> hash(File file) async =>
      (await sha256.bind(read(file)).first).toString();
  Future<void> copy(File source, String target) async {
    if (!lowImpact) {
      await source.copy(target);
      return;
    }
    final sink = File(target).openWrite();
    try {
      await sink.addStream(read(source));
      await sink.flush();
    } finally {
      await sink.close();
    }
  }

  Future<void> yieldFile() async {
    if (lowImpact) await Future<void>.delayed(const Duration(milliseconds: 12));
  }
}
