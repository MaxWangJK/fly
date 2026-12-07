import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/features/tasks/data/drift_task_repository.dart';
import 'package:fly/features/tasks/presentation/task_list_page.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';
import 'package:fly/features/tasks/presentation/widgets/task_components.dart';
import 'package:fly/shared/design_system/success_feedback.dart';

import 'input_continuity_widget_test.dart' as ui;

void main() {
  for (final reduced in [false, true]) {
    testWidgets(
      'burst stays centered after trigger unmounts reduced=$reduced',
      (tester) async {
        final done = Completer<void>();
        final visible = ValueNotifier(true);
        await tester.pumpWidget(
          ui.app(
            MediaQuery(
              data: MediaQueryData(disableAnimations: reduced),
              child: ValueListenableBuilder<bool>(
                valueListenable: visible,
                builder: (_, show, _) => Stack(
                  children: [
                    if (show)
                      Positioned(
                        left: 170,
                        top: 230,
                        child: Builder(
                          builder: (context) => TextButton(
                            onPressed: () async {
                              final anchor = flySuccessPosition(context);
                              final success = prepareFlySuccess(
                                context,
                                globalPosition: anchor,
                              );
                              await done.future;
                              success();
                            },
                            child: const Text('complete'),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('complete'));
        visible.value = false;
        await tester.pump();
        done.complete();
        await tester.pump();
        expect(
          (tester.getCenter(find.byKey(const ValueKey('fly-success-burst'))) -
                  tester.getCenter(find.byType(Scaffold)))
              .distance,
          lessThan(1),
        );
        expect(find.byType(SnackBar), findsNothing);
        await tester.pump(const Duration(seconds: 1));
        expect(find.byKey(const ValueKey('fly-success-burst')), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        visible.dispose();
      },
    );
  }

  for (final collection in [TaskCollection.today, TaskCollection.completed]) {
    testWidgets(
      'selection follows visible ${collection.name} projection after completion change',
      (tester) async {
        ui.viewport(tester, false);
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        final db = AppDatabase(NativeDatabase.memory());
        final repo = DriftTaskRepository(db);
        final task = await tester.runAsync(() async {
          await db.ensureBuiltInData();
          final task = await repo.createTask(
            title: 'Selection fixture',
            dueDate: DateTime.now(),
          );
          if (collection == TaskCollection.completed) {
            await repo.setCompleted(task.id, completed: true);
          }
          return task;
        });
        final nextTask = collection == TaskCollection.today
            ? await tester.runAsync(
                () => repo.createTask(
                  title: 'Next today fixture',
                  dueDate: DateTime.now(),
                ),
              )
            : null;
        final scope = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            taskRepositoryProvider.overrideWithValue(repo),
          ],
        );
        scope.read(selectedTaskIdProvider.notifier).state = task!.id;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: scope,
            child: ui.app(TaskListPage(collection: collection)),
          ),
        );
        await ui.settle(tester);
        final checkbox = find
            .descendant(
              of: find.byType(FlyTaskRowSurface),
              matching: find.byType(Checkbox),
            )
            .last;
        await tester.tap(checkbox);
        await ui.settle(tester);
        expect(scope.read(selectedTaskIdProvider), nextTask?.id);
        expect(
          find.byType(FlyTaskRowSurface),
          collection == TaskCollection.today ? findsOneWidget : findsNothing,
        );
        expect(find.byType(SnackBar), findsNothing);
        if (collection == TaskCollection.today) {
          expect(
            (tester.getCenter(find.byKey(const ValueKey('fly-success-burst'))) -
                    tester.getCenter(find.byType(Scaffold)))
                .distance,
            lessThan(1),
          );
        }
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpWidget(const SizedBox.shrink());
        scope.dispose();
        await ui.settle(tester);
        await tester.runAsync(db.close);
        await tester.pump();
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }
}
