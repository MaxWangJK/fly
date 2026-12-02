import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'browser_bridge.dart';
import 'business_service.dart';
import 'credential_vault.dart';

/// Desktop registers its own installation through its authenticated channel.
/// Browser callers can request only the fixed file palette, never a path/args.
final class BrowserDesktopLauncher {
  BrowserDesktopLauncher(this.root, this.vault, {this.start = _start});
  final String root;
  final CredentialVault vault;
  final Future<void> Function(String) start;
  String get _key => '${browserVaultKey(root)}.Desktop';
  static Future<void> _start(String executable) async {
    await Process.start(executable, [
      '--fly-files',
    ], mode: ProcessStartMode.detached);
  }

  Future<void> register(Object? executable) async {
    if (executable is! String ||
        !p.isAbsolute(executable) ||
        p.basename(executable).toLowerCase() != 'fly.exe') {
      throw const BusinessFailure('invalid_desktop');
    }
    final file = File(await File(executable).resolveSymbolicLinks());
    if (await file.length() > 64 * 1024 * 1024 ||
        !await File(p.join(file.parent.path, 'data', 'app.so')).exists()) {
      throw const BusinessFailure('invalid_desktop');
    }
    final hash = (await sha256.bind(file.openRead()).first).toString();
    vault.write(_key, jsonEncode({'path': file.path, 'sha256': hash}));
  }

  Future<Map<String, Object?>> open(
    BrowserBridge bridge,
    String extension,
    String profile,
  ) async {
    bridge.requireScope(extension, profile, 'files.list');
    final revision = bridge.grantRevision(extension, profile);
    final saved = vault.read(_key);
    if (saved == null) throw const BusinessFailure('desktop_setup_required');
    final record = jsonDecode(saved) as Map;
    final file = File(record['path'] as String);
    if (!await file.exists() ||
        await file.length() > 64 * 1024 * 1024 ||
        (await sha256.bind(file.openRead()).first).toString() !=
            record['sha256']) {
      throw const BusinessFailure('desktop_setup_required');
    }
    bridge.requireScope(extension, profile, 'files.list');
    if (bridge.grantRevision(extension, profile) != revision) {
      throw const BusinessFailure('browser_unpaired');
    }
    await start(file.path);
    return {'opened': true};
  }
}
