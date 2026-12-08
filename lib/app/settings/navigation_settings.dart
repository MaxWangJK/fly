import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../features/tasks/presentation/task_providers.dart';

class NavigationSettings {
  const NavigationSettings({
    this.dashboardVisible = false,
    this.focusVisible = false,
    this.familyFinanceVisible = false,
    this.crmVisible = true,
    this.toolsVisible = true,
    this.knowledgeVisible = false,
  });
  final bool dashboardVisible, crmVisible, toolsVisible, knowledgeVisible;
  final bool focusVisible, familyFinanceVisible;
  NavigationSettings copyWith({
    bool? dashboardVisible,
    bool? focusVisible,
    bool? familyFinanceVisible,
    bool? crmVisible,
    bool? toolsVisible,
    bool? knowledgeVisible,
  }) => NavigationSettings(
    dashboardVisible: dashboardVisible ?? this.dashboardVisible,
    focusVisible: focusVisible ?? this.focusVisible,
    familyFinanceVisible: familyFinanceVisible ?? this.familyFinanceVisible,
    crmVisible: crmVisible ?? this.crmVisible,
    toolsVisible: toolsVisible ?? this.toolsVisible,
    knowledgeVisible: knowledgeVisible ?? this.knowledgeVisible,
  );
}

abstract final class StartupWorkspaceResolver {
  static String resolve(NavigationSettings settings, {bool mobile = false}) =>
      !mobile && settings.dashboardVisible
      ? '/dashboard'
      : settings.crmVisible
      ? (mobile ? '/customers/all' : '/customers/today')
      : '/tasks/today';
  static bool allowed(
    String path,
    NavigationSettings settings, {
    bool mobile = false,
  }) =>
      !(mobile &&
          (path.startsWith('/dashboard') ||
              path.startsWith('/tools') ||
              path.startsWith('/knowledge') ||
              path.startsWith('/notes') ||
              path.startsWith('/ai'))) &&
      !(path.startsWith('/tasks/finance') &&
          (mobile || !settings.familyFinanceVisible)) &&
      !(path.startsWith('/tasks/focus') && !settings.focusVisible) &&
      !(path.startsWith('/dashboard') && !settings.dashboardVisible) &&
      !(path.startsWith('/tools') && !settings.toolsVisible) &&
      !((path.startsWith('/knowledge') || path.startsWith('/notes')) &&
          !settings.knowledgeVisible) &&
      !((path.startsWith('/customers') || path.startsWith('/orders')) &&
          !settings.crmVisible);
}

class NavigationSettingsController extends ChangeNotifier {
  NavigationSettingsController(this.db) {
    ready = _load();
  }
  final AppDatabase db;
  NavigationSettings value = const NavigationSettings();
  bool loaded = false;
  bool saving = false;
  String? error;
  bool _disposed = false;
  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  late final Future<void> ready;
  static const key = 'navigationVisibility';
  Future<void> _load() async {
    try {
      final row = await (db.select(
        db.appSettings,
      )..where((r) => r.key.equals(key))).getSingleOrNull();
      if (row != null) {
        final data = jsonDecode(row.value) as Map<String, dynamic>;
        value = NavigationSettings(
          dashboardVisible: data['dashboardVisible'] == true,
          focusVisible: data['focusVisible'] == true,
          familyFinanceVisible: data['familyFinanceVisible'] == true,
          crmVisible: data['crmVisible'] != false,
          toolsVisible: data['toolsVisible'] != false,
          knowledgeVisible: data['knowledgeVisible'] == true,
        );
      }
    } catch (_) {
      error = '导航设置读取失败，已使用默认显示设置';
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> update(NavigationSettings next) async {
    await ready;
    if (saving) return;
    saving = true;
    error = null;
    notifyListeners();
    try {
      await db
          .into(db.appSettings)
          .insertOnConflictUpdate(
            AppSettingsCompanion.insert(
              key: key,
              value: jsonEncode({
                'dashboardVisible': next.dashboardVisible,
                'focusVisible': next.focusVisible,
                'familyFinanceVisible': next.familyFinanceVisible,
                'crmVisible': next.crmVisible,
                'toolsVisible': next.toolsVisible,
                'knowledgeVisible': next.knowledgeVisible,
              }),
              updatedAt: DateTime.now(),
            ),
          );
      value = next;
    } catch (_) {
      error = '保存失败，请重试；原设置已保留';
    }
    saving = false;
    notifyListeners();
  }
}

final navigationSettingsProvider =
    ChangeNotifierProvider<NavigationSettingsController>(
      (ref) => NavigationSettingsController(ref.watch(databaseProvider)),
    );
