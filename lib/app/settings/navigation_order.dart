import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/app_database.dart';
import '../../features/tasks/presentation/task_providers.dart';

/// Presentation preferences only: never change business IDs or relationships.
class NavigationOrder extends ChangeNotifier {
  NavigationOrder(this.db) {
    ready = _load();
  }
  final AppDatabase db;
  static const key = 'navigationOrder.v1';
  final Map<String, List<String>> _groups = {};
  late final Future<void> ready;
  Future<void> _pending = Future.value();
  bool _disposed = false;
  String? error;

  Future<void> _load() async {
    try {
      final row = await (db.select(
        db.appSettings,
      )..where((r) => r.key.equals(key))).getSingleOrNull();
      final raw = row == null ? null : jsonDecode(row.value);
      if (raw is Map) {
        for (final entry in raw.entries) {
          if (entry.key is String && entry.value is List) {
            _groups[entry.key as String] = (entry.value as List)
                .whereType<String>()
                .toSet()
                .toList();
          }
        }
      }
    } catch (_) {
      error = 'Unable to load navigation order';
    }
    if (!_disposed) notifyListeners();
  }

  List<T> sorted<T>(String group, Iterable<T> items, String Function(T) id) {
    final remaining = {for (final item in items) id(item): item};
    return [
      for (final key in _groups[group] ?? const <String>[])
        if (remaining.containsKey(key)) remaining.remove(key) as T,
      ...remaining.values,
    ];
  }

  Future<void> move(
    String group,
    List<String> visible,
    String from,
    String to,
  ) {
    // Serialize quick successive drops so a slower save cannot overwrite a newer one.
    final result = _pending.then((_) async {
      await ready;
      if (from == to || !visible.contains(from) || !visible.contains(to)) {
        return;
      }
      final ordered = sorted(group, visible, (s) => s);
      final destination = ordered.indexOf(to);
      ordered.remove(from);
      ordered.insert(destination, from);
      // Hidden destinations retain their slots when they are enabled again.
      final full = {...?_groups[group], ...visible}.toList();
      var index = 0;
      final merged = [
        for (final id in full) visible.contains(id) ? ordered[index++] : id,
      ];
      final next = {..._groups, group: merged};
      try {
        await db
            .into(db.appSettings)
            .insertOnConflictUpdate(
              AppSettingsCompanion.insert(
                key: key,
                value: jsonEncode(next),
                updatedAt: DateTime.now(),
              ),
            );
        _groups[group] = merged;
        error = null;
      } catch (_) {
        error = 'Unable to save navigation order';
      }
      if (!_disposed) notifyListeners();
    });
    _pending = result;
    return result;
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

final navigationOrderProvider = ChangeNotifierProvider<NavigationOrder>(
  (ref) => NavigationOrder(ref.watch(databaseProvider)),
);
