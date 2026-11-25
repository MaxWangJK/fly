import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

final class ServicePreferences {
  const ServicePreferences({this.keepRunning = true, this.loginStartup = true});
  final bool keepRunning;
  final bool loginStartup;
  static Future<ServicePreferences> load(Directory support) async {
    final file = File(p.join(support.path, 'local-service-settings.json'));
    if (!await file.exists()) return const ServicePreferences();
    final value = jsonDecode(await file.readAsString()) as Map;
    return ServicePreferences(
      keepRunning: value['keepRunning'] is bool
          ? value['keepRunning'] as bool
          : true,
      loginStartup: value['loginStartup'] is bool
          ? value['loginStartup'] as bool
          : true,
    );
  }

  Future<void> save(Directory support) async {
    await support.create(recursive: true);
    final file = File(p.join(support.path, 'local-service-settings.json'));
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(
      jsonEncode({'keepRunning': keepRunning, 'loginStartup': loginStartup}),
      flush: true,
    );
    if (await file.exists()) await file.delete();
    await temp.rename(file.path);
  }
}

/// User-level registration, enabled by default under the current product policy.
/// No admin/system service or secret arguments; users can disable it in settings.
Future<void> configureLoginStartup({
  required bool enabled,
  required String executable,
  required String root,
}) async {
  if (Platform.isWindows) {
    const key = r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run';
    final result = await Process.run(
      'reg.exe',
      enabled
          ? [
              'ADD',
              key,
              '/v',
              'FlyLocalService',
              '/t',
              'REG_SZ',
              '/d',
              '"$executable" --root "$root"',
              '/f',
            ]
          : ['DELETE', key, '/v', 'FlyLocalService', '/f'],
      runInShell: false,
    );
    if (enabled && result.exitCode != 0) {
      throw StateError('login_startup_failed');
    }
  } else if (Platform.isMacOS) {
    final home = Platform.environment['HOME'];
    if (home == null) throw StateError('login_startup_failed');
    final file = File(
      p.join(
        home,
        'Library',
        'LaunchAgents',
        'com.flyproduct.local-service.plist',
      ),
    );
    if (!enabled) {
      if (await file.exists()) await file.delete();
      return;
    }
    String xml(String value) => value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;');
    await file.parent.create(recursive: true);
    await file.writeAsString('''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>Label</key><string>com.flyproduct.local-service</string>
<key>ProgramArguments</key><array><string>${xml(executable)}</string><string>--root</string><string>${xml(root)}</string></array>
<key>RunAtLoad</key><true/><key>ProcessType</key><string>Background</string>
</dict></plist>''', flush: true);
    // Takes effect on next user login. Signing, Sandbox and modern login-item
    // consent must be validated in the macOS distribution before shipping.
  } else {
    throw UnsupportedError('login_startup_unavailable');
  }
}
