import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'service_client.dart';
import 'service_preferences.dart';

final desktopServiceProvider = Provider<DesktopServiceController?>(
  (ref) => null,
);

final class DesktopServiceController extends ChangeNotifier {
  DesktopServiceController({
    required this.client,
    required this.support,
    required this.preferences,
    required this.reconnect,
    required this.backup,
    this.executable,
    this.startupRegistrar = configureLoginStartup,
  });
  final ServiceClient client;
  final Directory support;
  ServicePreferences preferences;
  final Future<void> Function() reconnect;
  final Future<String?> Function(bool databaseOnly) backup;
  final String? executable;
  final Future<void> Function({
    required bool enabled,
    required String executable,
    required String root,
  })
  startupRegistrar;
  bool connected = true;
  bool busy = false;
  String? error;
  String? startupError;
  String? automaticBackupState, automaticBackupError;

  /// Refresh the registration after an upgrade or directory move. Failure must
  /// never prevent users from opening their existing local business data.
  Future<void> initializeLoginStartup() async {
    if (!preferences.loginStartup) return;
    try {
      await _registerStartup(true);
      await preferences.save(support);
      startupError = null;
    } catch (_) {
      startupError = '登录启动未设置成功；当前后台服务仍可使用，请在此重试开启。';
    }
    notifyListeners();
  }

  Future<void> _registerStartup(bool enabled) => startupRegistrar(
    enabled: enabled,
    executable: executable ?? ServiceClient.bundledExecutable,
    root: client.root,
  );
  Future<void> refresh() async {
    try {
      final status = await client
          .request('GET', '/v1/status')
          .timeout(const Duration(seconds: 3));
      final backup = status['automaticBackup'];
      if (backup is Map) {
        automaticBackupState = backup['state'] as String?;
        automaticBackupError = backup['error'] as String?;
      }
      connected = true;
      error = null;
    } catch (_) {
      connected = false;
      error = '后台服务连接中断。输入内容保留，请重新连接后再保存。';
    }
    notifyListeners();
  }

  void disconnected() {
    connected = false;
    error = '后台服务连接中断。请重新连接后重试未保存的操作。';
    notifyListeners();
  }

  Future<void> stop() async {
    busy = true;
    notifyListeners();
    try {
      await client.stop();
      connected = false;
    } catch (_) {
      error = '停止失败，请检查后台服务状态。';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> setPreferences({bool? keepRunning, bool? loginStartup}) async {
    final next = ServicePreferences(
      keepRunning: keepRunning ?? preferences.keepRunning,
      loginStartup: loginStartup ?? preferences.loginStartup,
    );
    if (next.loginStartup != preferences.loginStartup || startupError != null) {
      await _registerStartup(next.loginStartup);
      startupError = null;
    }
    await next.save(support);
    preferences = next;
    notifyListeners();
  }
}
