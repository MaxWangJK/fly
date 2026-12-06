import 'package:fly/features/matrix/presentation/matrix_page.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/app/app.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/features/tasks/data/drift_task_repository.dart';
import 'package:fly/features/tasks/domain/task.dart';
import 'package:fly/features/tasks/presentation/task_detail_panel.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';
import 'package:fly/features/tasks/presentation/widgets/task_components.dart';

import 'input_continuity_widget_test.dart' as ui;

class _FailingTasks extends DriftTaskRepository {
  _FailingTasks(super.db);
  bool reject = true;
  int calls = 0;
  @override
  Future<void> saveTask(FlyTask task) async {
    calls++;
    if (reject) throw StateError('Synthetic save failure');
    await super.saveTask(task);
  }
}

void main() {
  testWidgets(
    'task failed save stops retries and preserves editor across return',
    (tester) async {
      final db = AppDatabase(NativeDatabase.memory());
      final repo = _FailingTasks(db);
      final task = await tester.runAsync(() async {
        await db.ensureBuiltInData();
        return repo.createTask(title: 'Original');
      });
      final scope = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          taskRepositoryProvider.overrideWithValue(repo),
        ],
      );
      final page = ValueNotifier<Widget>(TaskDetailPanel(taskId: task!.id));
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: ui.app(
            ValueListenableBuilder<Widget>(
              valueListenable: page,
              builder: (_, w, _) => w,
            ),
          ),
        ),
      );
      await ui.settle(tester);
      await tester.enterText(
        find.byType(TextField).first,
        'Unsaved changed title',
      );
      await tester.pump(const Duration(milliseconds: 900));
      await ui.settle(tester);
      expect(find.text('保存失败，草稿已保留'), findsOneWidget);
      expect(repo.calls, 1);
      await tester.pump(const Duration(seconds: 5));
      await ui.settle(tester);
      expect(repo.calls, 1);
      page.value = const SizedBox.shrink();
      await ui.settle(tester);
      page.value = TaskDetailPanel(taskId: task.id);
      await ui.settle(tester);
      expect(find.text('Unsaved changed title'), findsOneWidget);
      repo.reject = false;
      await tester.tap(find.text('重试'));
      await ui.settle(tester);
      expect(
        (await tester.runAsync(() => repo.watchTask(task.id).first))!.title,
        'Unsaved changed title',
      );
      expect(find.text('已自动保存'), findsNothing);
      expect(find.text('保存失败，草稿已保留'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      scope.dispose();
      page.dispose();
      await ui.settle(tester);
      await tester.runAsync(db.close);
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    '1000 actual Today tasks build lazily and calendar exposes full day agenda',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = AppDatabase(NativeDatabase.memory());
      final now = DateTime.now();
      final day = DateTime(now.year, now.month, now.day);
      await tester.runAsync(() async {
        await db.ensureBuiltInData();
        final repo = DriftTaskRepository(db);
        await db.transaction(() async {
          for (var i = 0; i < 1000; i++) {
            await repo.createTask(title: 'Task fixture $i', dueDate: day);
          }
        });
      });
      final scope = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          localTodayProvider.overrideWith((ref) => day),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(container: scope, child: const FlyApp()),
      );
      await ui.settle(tester);
      final router = scope.read(appRouterProvider);
      router.go('/tasks/today');
      await ui.settle(tester);
      expect(
        find.byType(FlyTaskRowSurface).evaluate().length,
        inInclusiveRange(1, 60),
      );
      router.go('/calendar');
      await ui.settle(tester);
      final cell = find.byKey(
        ValueKey('calendar-day-${day.year}-${day.month}-${day.day}'),
      );
      expect(
        find.descendant(of: cell, matching: find.textContaining('+')),
        findsWidgets,
      );
      await tester.tap(
        find.descendant(of: cell, matching: find.textContaining('+')).last,
      );
      await tester.pump(const Duration(milliseconds: 400));
      await ui.settle(tester);
      expect(
        find.byKey(ValueKey('day-agenda-${day.toIso8601String()}')),
        findsOneWidget,
      );
      expect(find.text('为当天添加任务'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      scope.dispose();
      await ui.settle(tester);
      await tester.runAsync(db.close);
      await tester.pump(Duration.zero);
    },
  );
  testWidgets('matrix hides completed records until explicitly shown', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(() async {
      await db.ensureBuiltInData();
      final repo = DriftTaskRepository(db);
      final task = await repo.createTask(
        title: 'Completed matrix fixture',
        importance: true,
        urgency: true,
      );
      await repo.setCompleted(task.id, completed: true);
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [databaseProvider.overrideWithValue(db)],
        child: ui.app(const MatrixPage()),
      ),
    );
    await ui.settle(tester);
    expect(find.text('Completed matrix fixture'), findsNothing);
    await tester.tap(find.byTooltip('显示已完成').first);
    await ui.settle(tester);
    await tester.tap(
      find.widgetWithText(CheckedPopupMenuItem<bool>, '显示已完成 (1)'),
    );
    await ui.settle(tester);
    expect(find.text('Completed matrix fixture'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await ui.settle(tester);
    await tester.runAsync(db.close);
    await tester.pump(Duration.zero);
  });
}
