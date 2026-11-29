import 'package:drift/drift.dart' as drift;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/features/dashboard/presentation/dashboard_page.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';
import 'package:fly/shared/design_system/animated_records.dart';

import 'input_continuity_widget_test.dart' as ui;

void main() {
  for (final count in [0, 1, 7, 30, 100, 500]) {
    testWidgets(
      'cockpit $count customers has bounded previews and searchable lazy queue',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final db = AppDatabase(NativeDatabase.memory());
        await tester.runAsync(() async {
          await db.ensureBuiltInData();
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          await db.batch(
            (batch) => batch.insertAll(db.customers, [
              for (var i = 0; i < count; i++)
                CustomersCompanion.insert(
                  id: 'buyer-$i',
                  name: 'Buyer ${i.toString().padLeft(4, '0')}',
                  nextFollowUpDate: drift.Value(today),
                  sortOrder: i,
                  createdAt: now,
                  updatedAt: now,
                ),
            ]),
          );
        });
        await tester.pumpWidget(
          ProviderScope(
            overrides: [databaseProvider.overrideWithValue(db)],
            child: ui.app(const DashboardPage()),
          ),
        );
        await ui.settle(tester);
        // At most three customer preview rows; the other groups are empty.
        expect(find.byType(ListTile).evaluate().length, lessThanOrEqualTo(3));
        final card = find.byKey(const ValueKey('dashboard-metric-customers'));
        expect(
          find.descendant(
            of: card,
            matching: find.text('$count'.padLeft(2, '0')),
          ),
          findsOneWidget,
        );
        final state = tester.state<ScrollableState>(
          find
              .descendant(
                of: find.byKey(const PageStorageKey('dashboard-cockpit')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(state.position.maxScrollExtent, lessThan(1300));
        final offset = state.position.pixels;
        await tester.tap(card);
        await ui.settle(tester);
        expect(
          find.byKey(const ValueKey('dashboard-action-drawer')),
          findsOneWidget,
        );
        expect(find.text('$count / $count'), findsOneWidget);
        if (count > 0) {
          // Invisible items are not built; a search can still access the last ID.
          if (count >= 30) {
            expect(
              find.byKey(ValueKey('queue-buyer-${count - 1}')),
              findsNothing,
            );
          }
          await tester.enterText(
            find.byKey(const ValueKey('dashboard-queue-search')),
            'Buyer ${(count - 1).toString().padLeft(4, '0')}',
          );
          await ui.settle(tester);
          expect(find.text('1 / $count'), findsOneWidget);
          expect(
            find.byKey(ValueKey('queue-buyer-${count - 1}')),
            findsOneWidget,
          );
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await ui.settle(tester);
        expect(
          find.byKey(const ValueKey('dashboard-action-drawer')),
          findsNothing,
        );
        expect(state.position.pixels, offset);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await ui.settle(tester);
        await tester.runAsync(db.close);
      },
    );
  }
  testWidgets(
    'saved row removal reflows lazily and reduced motion has no delay',
    (tester) async {
      var items = List.generate(500, (i) => '$i');
      var reduced = false;
      late StateSetter update;
      await tester.pumpWidget(
        MaterialApp(
          home: StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(disableAnimations: reduced),
                child: FlyAnimatedRecords<String>(
                  items: items,
                  identity: (e) => e,
                  itemBuilder: (_, item) =>
                      SizedBox(height: 60, child: Text('Row $item')),
                ),
              );
            },
          ),
        ),
      );
      expect(find.text('Row 499'), findsNothing);
      update(() => items = items.sublist(1));
      await tester.pump();
      expect(find.text('Row 0'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 240));
      expect(find.text('Row 0'), findsNothing);
      update(() {
        reduced = true;
        items = items.sublist(1);
      });
      await tester.pump();
      await tester.pump();
      expect(find.text('Row 1'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
