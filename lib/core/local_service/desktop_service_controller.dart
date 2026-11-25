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
  });
  final ServiceClient client;
  final Directory support;
  ServicePreferences preferences;
  final Future<void> Function() reconnect;
  final Future<String?> Function(bool databaseOnly) backup;
  bool connected = true;
  bool busy = false;
  String? error;
  Future<void> refresh() async {
    try {
      await client
          .request('GET', '/v1/status')
          .timeout(const Duration(seconds: 3));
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
    if (next.loginStartup != preferences.loginStartup) {
      await configureLoginStartup(
        enabled: next.loginStartup,
        executable: ServiceClient.bundledExecutable,
        root: client.root,
      );
    }
    await next.save(support);
    preferences = next;
    notifyListeners();
  }
}
