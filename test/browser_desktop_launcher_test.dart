import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/local_service/browser_desktop_launcher.dart';
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/business_service.dart';

import 'business_workflow_test.dart' show TestWorkflowVault;

void main() {
  test('only a Desktop-registered unchanged installation can receive the fixed launch', () async {
    final root = await Directory.systemTemp.createTemp('fly-desktop-shortcut-');
    final vault = TestWorkflowVault(),
        bridge = BrowserBridge(root.path, vault),
        started = <String>[];
    const ext = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
    final profile = '1' * 32;
    final launcher = BrowserDesktopLauncher(
      root.path,
      vault,
      start: (path) async {
        started.add(path);
      },
    );
    final executable = File('${root.path}/Fly 中文 space/fly.exe');
    await executable.parent.create(recursive: true);
    await executable.writeAsBytes([1, 2, 3]);
    final app = File('${executable.parent.path}/data/app.so');
    await app.parent.create();
    await app.writeAsBytes([4]);
    bridge.enable();
    final pending = bridge.native('pair', ext, profile);
    bridge.desktop('approve', {
      'code': pending['code'],
      'scopes': ['files.list'],
    });
    try {
      await expectLater(
        launcher.open(bridge, ext, profile),
        throwsA(isA<BusinessFailure>()),
      );
      await launcher.register(executable.path);
      expect(await launcher.open(bridge, ext, profile), {'opened': true});
      expect(started, [await executable.resolveSymbolicLinks()]);
      await executable.writeAsBytes([9]);
      await expectLater(
        launcher.open(bridge, ext, profile),
        throwsA(isA<BusinessFailure>()),
      );
      expect(started, hasLength(1));
      await launcher.register(executable.path);
      bridge.desktop('update', {'id': '$ext:$profile', 'scopes': <String>[]});
      await expectLater(
        launcher.open(bridge, ext, profile),
        throwsA(isA<BusinessFailure>()),
      );
      expect(started, hasLength(1));
      for (final path in ['fly.exe', 'C:/arbitrary/tool.exe']) {
        await expectLater(
          launcher.register(path),
          throwsA(isA<BusinessFailure>()),
        );
      }
    } finally {
      await root.delete(recursive: true);
    }
  });
}
