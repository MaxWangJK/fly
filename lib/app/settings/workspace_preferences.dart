import 'dart:convert';
import 'dart:ui' show Offset;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../features/tasks/presentation/task_providers.dart';

/// Local UI preferences only. No business schema, rule or service contract.
class WorkspacePreferences extends ChangeNotifier {
  WorkspacePreferences(this.db) {
    ready = _load();
  }
  final AppDatabase db;
  late final Future<void> ready;
  final Map<String, double> _widths = {};
  final Map<String, double> _ratios = {};
  Offset? phoneCreatePosition;
  bool compactRows = false;
  bool sidebarCollapsed = false;
  bool _disposed = false;
  String? error;
  Future<void> _pending = Future.value();
  static const key = 'ui.calm.workspace.v1';

  double width(String module) => _widths[module] ?? 380;
  double ratio(String module) => _ratios[module] ?? .55;
  Future<void> _load() async {
    try {
      final row = await (db.select(
        db.appSettings,
      )..where((t) => t.key.equals(key))).getSingleOrNull();
      if (row != null) {
        final data = jsonDecode(row.value) as Map<String, dynamic>;
        if (data['phoneCreatePosition'] case [final num x, final num y]
            when x.isFinite && y.isFinite) {
          phoneCreatePosition = Offset(
            x.toDouble().clamp(0.0, 1.0),
            y.toDouble().clamp(0.0, 1.0),
          );
        }
        compactRows = data['compactRows'] == true;
        sidebarCollapsed = data['sidebarCollapsed'] == true;
        if (data['ratios'] case final Map<String, dynamic> values) {
          for (final entry in values.entries) {
            if (entry.value is num && (entry.value as num).isFinite) {
              _ratios[entry.key] = (entry.value as num).toDouble().clamp(
                .25,
                .8,
              );
            }
          }
        }
        if (data['widths'] case final Map<String, dynamic> values) {
          for (final entry in values.entries) {
            if (entry.value is num && (entry.value as num).isFinite) {
              _widths[entry.key] = (entry.value as num).toDouble().clamp(
                320,
                560,
              );
            }
          }
        }
      }
    } catch (_) {
      error = 'uiPreferenceLoadFailed';
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> update({
    String? module,
    double? width,
    double? ratio,
    bool? compact,
    bool? collapsed,
    Offset? createPosition,
  }) {
    return _pending = _pending.then((_) async {
      await ready;
      final next = Map<String, double>.of(_widths);
      final nextRatios = Map<String, double>.of(_ratios);
      if (module != null && ratio != null && ratio.isFinite) {
        nextRatios[module] = ratio.clamp(.25, .8);
      }
      if (module != null && width != null) next[module] = width.clamp(320, 560);
      final nextPosition = createPosition ?? phoneCreatePosition;
      final nextCompact = compact ?? compactRows;
      final nextCollapsed = collapsed ?? sidebarCollapsed;
      try {
        await db
            .into(db.appSettings)
            .insertOnConflictUpdate(
              AppSettingsCompanion.insert(
                key: key,
                value: jsonEncode({
                  'widths': next,
                  'ratios': nextRatios,
                  if (nextPosition != null)
                    'phoneCreatePosition': [nextPosition.dx, nextPosition.dy],
                  'compactRows': nextCompact,
                  'sidebarCollapsed': nextCollapsed,
                }),
                updatedAt: DateTime.now(),
              ),
            );
        _widths
          ..clear()
          ..addAll(next);
        _ratios
          ..clear()
          ..addAll(nextRatios);
        phoneCreatePosition = nextPosition;
        compactRows = nextCompact;
        sidebarCollapsed = nextCollapsed;
        error = null;
      } catch (_) {
        error = 'uiPreferenceSaveFailed';
      }
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

final workspacePreferencesProvider =
    ChangeNotifierProvider<WorkspacePreferences>(
      (ref) => WorkspacePreferences(ref.watch(databaseProvider)),
    );
