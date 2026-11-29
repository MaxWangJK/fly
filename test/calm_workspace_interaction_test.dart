import 'package:fly/app/shell/primary_navigation_rail.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/app/app.dart';
import 'package:fly/app/settings/navigation_settings.dart';
import 'package:fly/app/settings/workspace_preferences.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/features/customers/data/drift_customer_repository.dart';
import 'package:fly/features/customers/presentation/customer_providers.dart';
import 'package:fly/features/orders/data/drift_order_repository.dart';
import 'package:fly/features/tasks/data/drift_task_repository.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';
import 'package:fly/shared/design_system/resizable_pane.dart';
import 'package:fly/shared/design_system/capsule_navigation.dart';
import 'package:fly/shared/dev/first_run_demo_seeder.dart';

import '../tool/design_system_gallery.dart';

Future<void> pumpUi(WidgetTester tester) async {
  for (var i = 0; i < 16; i++) {
    await tester.pump(const Duration(milliseconds: 80));
  }
}

void main() {
  test('UI preferences serialize concurrent writes and survive reload without schema change', () async {
    final db = AppDatabase(NativeDatabase.memory());
    await db.ensureBuiltInData();
    final schema = db.schemaVersion;
    final prefs = WorkspacePreferences(db);
    await prefs.ready;
    await Future.wait([
      prefs.update(module: 'customers', width: 444),
      prefs.update(collapsed: true),
      prefs.update(compact: true),
    ]);
    final restored = WorkspacePreferences(db);
    await restored.ready;
    expect(restored.width('customers'), 444);
    expect(restored.sidebarCollapsed, isTrue);
    expect(restored.compactRows, isTrue);
    await restored.update(module: 'orders', width: 9999);
    expect(restored.width('orders'), 560);
    expect(db.schemaVersion, schema);
    prefs.dispose();
    restored.dispose();
    await db.close();
  });
  testWidgets(
    'development gallery switches theme, density and real component selection',
    (tester) async {
      await tester.pumpWidget(const FlyDesignGallery());
      await tester.pump();
      await tester.tap(find.text('Dark'));
      await tester.pump();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(
        Theme.of(tester.element(find.text('Primary'))).brightness,
        Brightness.dark,
      );
      await tester.tap(find.text('Compact'));
      await tester.tap(find.text('Reduce motion'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('priority-high')));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    },
  );
  testWidgets(
    'actual app preserves selection, resizes panes and creates a real task from commands',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = AppDatabase(NativeDatabase.memory());
      var closed = false;
      addTearDown(() async {
        if (!closed) {
          await db.close();
        }
      });
      await tester.runAsync(() async {
        await db.ensureBuiltInData();
        await FirstRunDemoSeeder(
          database: db,
          tasks: DriftTaskRepository(db),
          customers: DriftCustomerRepository(db),
          orders: DriftOrderRepository(db),
        ).seedIfEligible();
        final nav = NavigationSettingsController(db);
        await nav.ready;
        await nav.update(const NavigationSettings(dashboardVisible: true));
        nav.dispose();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: const FlyApp(),
        ),
      );
      await pumpUi(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(FlyApp)),
      );
      container.read(appRouterProvider).go('/customers/all');
      await pumpUi(tester);
      await tester.tap(find.byKey(const ValueKey('primary-navigation-menu')));
      await pumpUi(tester);
      expect(
        find.widgetWithText(PopupMenuItem<PrimaryModule>, '客户'),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await pumpUi(tester);
      final selected = container.read(selectedCustomerIdProvider);
      expect(selected, isNotNull);
      await tester.tap(find.byKey(const ValueKey('workspace-detail-full')));
      await pumpUi(tester);
      expect(
        find.byKey(ValueKey('customer-details-$selected')),
        findsOneWidget,
      );
      expect(find.byType(FlyResizablePane), findsNothing);
      await tester.tap(find.byKey(const ValueKey('workspace-detail-full')));
      await pumpUi(tester);
      await tester.tap(find.byKey(const ValueKey('workspace-detail-close')));
      await pumpUi(tester);
      expect(find.byKey(ValueKey('customer-details-$selected')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('workspace-detail-reopen')));
      await pumpUi(tester);
      expect(container.read(selectedCustomerIdProvider), selected);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      final searchField = find
          .descendant(
            of: find.byType(FlyResizablePane),
            matching: find.byType(TextField),
          )
          .first;
      expect(tester.widget<TextField>(searchField).focusNode!.hasFocus, isTrue);
      final before = tester.getSize(find.byType(FlyResizablePane)).width;
      await tester.drag(
        find.byKey(const ValueKey('resize-list-handle')),
        const Offset(48, 0),
      );
      await pumpUi(tester);
      expect(
        tester.getSize(find.byType(FlyResizablePane)).width,
        greaterThan(before),
      );
      await tester.tap(find.byKey(const ValueKey('primary-files')));
      await pumpUi(tester);
      await tester.tap(find.byKey(const ValueKey('primary-customers')));
      await pumpUi(tester);
      expect(container.read(selectedCustomerIdProvider), selected);
      tester.view.physicalSize = const Size(1024, 768);
      await pumpUi(tester);
      expect(find.byType(FlyResizablePane), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(
        find.byKey(const ValueKey('toggle-secondary-navigation')),
      );
      await pumpUi(tester);
      expect(
        find.byKey(const ValueKey('customer-secondary-sidebar')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await pumpUi(tester);
      final count = await tester.runAsync(() => db.select(db.tasks).get());
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await pumpUi(tester);
      expect(find.byKey(const ValueKey('global-search-input')), findsOneWidget);
      await tester.tap(find.text('新建任务'));
      await pumpUi(tester);
      await tester.enterText(
        find.byKey(const ValueKey('quick-capture-task-title')),
        'Command capture regression',
      );
      await tester.tap(find.text('创建'));
      await pumpUi(tester);
      final records = await tester.runAsync(() => db.select(db.tasks).get());
      expect(records!.length, count!.length + 1);
      expect(
        records
            .singleWhere((t) => t.title == 'Command capture regression')
            .listId,
        'inbox',
      );
      expect(
        container
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .path,
        '/tasks/inbox',
      );
      container.read(appRouterProvider).go('/me');
      await pumpUi(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(FlyCapsuleNavigation),
          matching: find.text('任务'),
        ),
      );
      await pumpUi(tester);
      expect(
        container
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .path,
        '/tasks/inbox',
      );
      await tester.tap(find.byKey(const ValueKey('primary-files')));
      await pumpUi(tester);
      await tester.tap(find.byKey(const ValueKey('primary-tasks')));
      await pumpUi(tester);
      expect(
        container
            .read(appRouterProvider)
            .routeInformationProvider
            .value
            .uri
            .path,
        '/tasks/inbox',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await tester.pump(Duration.zero);
      await tester.runAsync(db.close);
      closed = true;
      await tester.pump(Duration.zero);
    },
  );
}
