import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/app/settings/navigation_order.dart';
import 'package:fly/app/settings/workspace_preferences.dart';
import 'package:fly/app/app.dart';
import 'package:fly/app/settings/navigation_settings.dart';
import 'package:fly/app/shell/primary_navigation_rail.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/features/ai/presentation/ai_client.dart';
import 'package:fly/features/customers/data/drift_customer_repository.dart';
import 'package:fly/features/customers/presentation/customer_today_membership.dart';
import 'package:fly/features/customers/presentation/customer_providers.dart';
import 'package:fly/features/customers/domain/customer.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';
import 'package:fly/features/orders/data/drift_order_repository.dart';
import 'package:fly/shared/design_system/reorderable_navigation.dart';
import 'package:fly/shared/design_system/mobile_workspace_actions.dart';

import 'input_continuity_widget_test.dart' as ui;

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);
  for (final size in [const Size(390, 844), const Size(1000, 800)]) {
    testWidgets('mobile basic shell ignores desktop modules at $size', (
      tester,
    ) async {
      ui.viewport(tester, true);
      tester.view.physicalSize = size;
      await tester.runAsync(ui.fonts);
      final db = AppDatabase(NativeDatabase.memory());
      final scope = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      await tester.runAsync(() async {
        await db.ensureBuiltInData();
        await scope.read(navigationSettingsProvider).ready;
        await scope
            .read(navigationSettingsProvider)
            .update(
              const NavigationSettings(
                dashboardVisible: true,
                knowledgeVisible: true,
                toolsVisible: true,
              ),
            );
      });
      if (size.width == 390) {
        await tester.runAsync(() async {
          final crm = DriftCustomerRepository(db);
          final customer = await crm.createCustomer(name: 'Today Max');
          await crm.saveCustomer(
            customer.copyWith(nextFollowUpDate: DateTime.now()),
          );
          final orders = DriftOrderRepository(db);
          final order = await orders.createOrder(
            customerId: customer.id,
            orderNumber: 'MX019',
          );
          await orders.saveOrder(order.copyWith(urgency: true));
        });
      }
      final key = GlobalKey();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: RepaintBoundary(key: key, child: const FlyApp()),
        ),
      );
      await ui.settle(tester);
      await ui.settle(tester);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      expect(
        scope.read(appRouterProvider).routeInformationProvider.value.uri.path,
        '/customers/all',
      );
      expect(
        find.byKey(const ValueKey('primary-navigation-rail')),
        findsNothing,
      );
      expect(find.text('AI'), findsNothing);
      await ui.capture(
        tester,
        key,
        'mobile-basic-${size.width.toInt()}-20261208',
      );
      if (size.width == 390) {
        final router = scope.read(appRouterProvider);
        final sync = find.byKey(const ValueKey('mobile-sync-button'));
        final bar = find.byType(PhoneWorkspaceBar);
        expect(bar, findsOneWidget);
        final headerBounds = tester.getRect(bar);
        final syncBounds = tester.getRect(sync);
        Rect? addBounds;
        for (final (route, action) in [
          ('/customers/all', 'customer'),
          ('/orders/all', 'order'),
          ('/tasks/today', 'task'),
          ('/files', null),
          ('/me', null),
        ]) {
          router.go(route);
          await ui.settle(tester);
          expect(bar, findsOneWidget, reason: route);
          final title = switch (route) {
            '/customers/all' => '客户',
            '/orders/all' => '订单',
            '/tasks/today' => '任务',
            '/files' => '文件',
            _ => '我的',
          };
          expect(
            find.descendant(of: bar, matching: find.text(title)),
            findsOneWidget,
          );
          expect(tester.getRect(bar), headerBounds, reason: route);
          expect(tester.getRect(sync), syncBounds, reason: route);
          if (action != null) {
            final add = find.byKey(ValueKey('$action-add-button'));
            expect(tester.widget(add), isA<FloatingActionButton>());
            addBounds ??= tester.getRect(add);
            expect(tester.getRect(add), addBounds, reason: route);
          }
        }
        router.go('/customers/all');
        await ui.settle(tester);
        final create = find.byKey(const ValueKey('customer-add-button'));
        final original = tester.getCenter(create);
        final drag = await tester.startGesture(original);
        await tester.pump(const Duration(milliseconds: 650));
        await drag.moveBy(const Offset(-96, -140));
        await tester.pump();
        await drag.up();
        await ui.settle(tester);
        expect(tester.getCenter(create), original - const Offset(96, 140));
        expect(find.byType(Dialog), findsNothing);
        final moved = tester.getCenter(create);
        for (final (route, action) in [
          ('/orders/all', 'order'),
          ('/tasks/today', 'task'),
          ('/files', 'file'),
          ('/customers/all', 'customer'),
        ]) {
          router.go(route);
          await ui.settle(tester);
          expect(
            tester.getCenter(find.byKey(ValueKey('$action-add-button'))),
            moved,
            reason: route,
          );
        }
        await tester.runAsync(() async {
          final reopened = WorkspacePreferences(db);
          await reopened.ready;
          expect(reopened.phoneCreatePosition, isNotNull);
          expect(
            reopened.phoneCreatePosition,
            scope.read(workspacePreferencesProvider).phoneCreatePosition,
          );
          reopened.dispose();
        });

        await tester.tap(create);
        await ui.settle(tester);
        expect(find.byType(Dialog), findsOneWidget);
        router.routerDelegate.navigatorKey.currentState!.pop();
        await ui.settle(tester);

        Rect? tabBounds;
        for (final route in [
          '/tasks/today',
          '/tasks/all',
          '/tasks/review',
          '/matrix',
        ]) {
          router.go(route);
          await ui.settle(tester);
          final first = find.byKey(const ValueKey('task-view-tasks'));
          expect(first, findsOneWidget);
          expect(
            find.byKey(const ValueKey('task-view-review')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('task-view-matrix')),
            findsOneWidget,
          );
          expect(find.byKey(const ValueKey('task-view-lists')), findsOneWidget);
          expect(
            find.byKey(const ValueKey('mobile-inline-list-filters')),
            route == '/tasks/all' ? findsOneWidget : findsNothing,
          );
          expect(
            find.byKey(const ValueKey('task-view-calendar')),
            findsNothing,
          );
          tabBounds ??= tester.getRect(first);
          expect(tester.getRect(first), tabBounds);
        }
        final task = await tester.runAsync(
          () => scope
              .read(taskRepositoryProvider)
              .createTask(title: 'Haptic test task', dueDate: DateTime.now()),
        );
        router.go('/tasks/today');
        await ui.settle(tester);
        expect(find.text('Today Max'), findsOneWidget);
        expect(find.text('MX019'), findsOneWidget);
        expect(find.text('Haptic test task'), findsOneWidget);
        await tester.tap(find.text('Today Max'));
        await ui.settle(tester);
        expect(
          find.byKey(const ValueKey('customer-detail-sheet')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('workspace-sheet-close')));
        await ui.settle(tester);
        await tester.tap(find.text('MX019'));
        await ui.settle(tester);
        expect(
          find.byKey(const ValueKey('order-detail-sheet')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('workspace-sheet-close')));
        await ui.settle(tester);
        final haptics = <Object?>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'HapticFeedback.vibrate') {
              haptics.add(call.arguments);
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        router.go('/customers/all');
        await ui.settle(tester);
        await tester.tap(find.byKey(const ValueKey('capsule-destination-2')));
        await ui.settle(tester);
        expect(haptics, ['HapticFeedbackType.lightImpact']);
        router.go('/tasks/all');
        await ui.settle(tester);
        final taskRow = find.byKey(ValueKey(task!.id));
        await tester.tap(
          find.descendant(of: taskRow, matching: find.byType(Checkbox)),
        );
        await ui.settle(tester);
        expect(haptics, List.filled(2, 'HapticFeedbackType.lightImpact'));
        expect(find.byType(SnackBar), findsNothing);
        expect(find.byKey(const ValueKey('fly-success-burst')), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        expect(find.byKey(const ValueKey('fly-success-burst')), findsNothing);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        scope.dispose();
        await db.close();
      });
      debugDefaultTargetPlatformOverride = null;
    });
  }
  test(
    'order moves up/down, preserves hidden slots and survives reopening',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      final order = NavigationOrder(db);
      await order.ready;
      await order.move('primary', ['a', 'b', 'c'], 'a', 'b');
      expect(order.sorted('primary', ['a', 'b', 'c'], (s) => s), [
        'b',
        'a',
        'c',
      ]);
      await order.move('primary', ['b', 'c'], 'c', 'b');
      expect(order.sorted('primary', ['a', 'b', 'c', 'new'], (s) => s), [
        'c',
        'a',
        'b',
        'new',
      ]);
      final reopened = NavigationOrder(db);
      await reopened.ready;
      expect(reopened.sorted('primary', ['a', 'b', 'c'], (s) => s), [
        'c',
        'a',
        'b',
      ]);
      await reopened.move('primary', ['a', 'b'], 'missing', 'b');
      expect(reopened.sorted('primary', ['a', 'b', 'c'], (s) => s), [
        'c',
        'a',
        'b',
      ]);
      order.dispose();
      reopened.dispose();
      await db.close();
    },
  );

  test('daily cohort retains rescheduled clients, survives reopen, expires and respects deletion', () async {
    final db = AppDatabase(NativeDatabase.memory());
    await db.ensureBuiltInData();
    final repo = DriftCustomerRepository(db);
    final day = DateTime(2026, 12, 8);
    final first = (await repo.createCustomer(name: 'Synthetic due'))
        .copyWith(nextFollowUpDate: day);
    final future = (await repo.createCustomer(name: 'Synthetic future'))
        .copyWith(nextFollowUpDate: DateTime(2026, 12, 15));
    final cohort = CustomerTodayMembership(db, day);
    await cohort.load();
    expect((await cohort.project([first, future])).map((e) => e.id), [
      first.id,
    ]);
    final changed = first.copyWith(nextFollowUpDate: DateTime(2026, 12, 11));
    final reopened = CustomerTodayMembership(db, day);
    await reopened.load();
    expect((await reopened.project([changed, future])).map((e) => e.id), [
      first.id,
    ]);
    expect(
      (await reopened.project([changed.copyWith(deletedAt: day), future])),
      isEmpty,
    );
    final tomorrow = CustomerTodayMembership(db, DateTime(2026, 12, 9));
    await tomorrow.load();
    expect(await tomorrow.project([changed, future]), isEmpty);
    await db.close();
  });

  test('today provider keeps client after saving future date, without modifying follow-up history', () async {
    final db = AppDatabase(NativeDatabase.memory());
    await db.ensureBuiltInData();
    final repo = DriftCustomerRepository(db);
    final day = DateTime.now();
    var customer = await repo.createCustomer(name: 'Synthetic schedule');
    customer = customer.copyWith(nextFollowUpDate: day);
    await repo.saveCustomer(customer);
    final scope = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    const route = (projection: CustomerProjection.today, categoryId: null);
    final sub = scope.listen(customerListProvider(route), (p, n) {});
    expect(
      (await scope.read(customerListProvider(route).future)).map((e) => e.id),
      contains(customer.id),
    );
    await repo.saveCustomer(
      customer.copyWith(nextFollowUpDate: day.add(const Duration(days: 3))),
    );
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(
      scope.read(customerListProvider(route)).requireValue.map((e) => e.id),
      contains(customer.id),
    );
    expect(
      (await repo.watchCustomer(customer.id).first)!.lastFollowUpAt,
      isNull,
    );
    sub.close();
    scope.dispose();
    await db.close();
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test(
      'mobile has no AI client and does not route to desktop-only modules: $platform',
      () {
        debugDefaultTargetPlatformOverride = platform;
        final scope = ProviderContainer();
        expect(scope.read(aiClientProvider), isNull);
        const settings = NavigationSettings(
          dashboardVisible: true,
          toolsVisible: true,
          knowledgeVisible: true,
        );
        for (final path in [
          '/dashboard',
          '/tools/container-loading',
          '/knowledge',
          '/notes',
          '/ai',
        ]) {
          expect(
            StartupWorkspaceResolver.allowed(path, settings, mobile: true),
            isFalse,
          );
        }
        expect(
          StartupWorkspaceResolver.resolve(settings, mobile: true),
          '/customers/all',
        );
        scope.dispose();
        debugDefaultTargetPlatformOverride = null;
      },
    );
  }

  testWidgets(
    'actual pointer drag reorders destinations and clicks still select immediately',
    (tester) async {
      ui.viewport(tester, false);
      await tester.runAsync(ui.fonts);
      final db = AppDatabase(NativeDatabase.memory());
      final scope = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      await tester.runAsync(() => scope.read(navigationOrderProvider).ready);
      var clicked = 0;
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: ui.app(
            SizedBox(
              width: 200,
              child: FlyNavigationGroup(
                group: 'test',
                items: [
                  for (final id in ['a', 'b', 'c'])
                    (
                      id,
                      SizedBox(
                        height: 50,
                        child: TextButton(
                          onPressed: () => clicked++,
                          child: Text(id),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      await ui.settle(tester);
      await tester.tap(find.text('a'));
      await tester.pump();
      expect(clicked, 1);
      final from = tester.getCenter(
        find.byKey(const ValueKey('reorder-test-a')),
      );
      final to = tester.getCenter(find.byKey(const ValueKey('reorder-test-c')));
      await tester.dragFrom(from, to - from);
      await ui.settle(tester);
      expect(
        scope.read(navigationOrderProvider).sorted('test', [
          'a',
          'b',
          'c',
        ], (s) => s),
        ['b', 'c', 'a'],
      );
      expect(clicked, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        scope.dispose();
        await db.close();
      });
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'primary rail sorts real modules and retains selected destination at narrow desktop size',
    (tester) async {
      ui.viewport(tester, false);
      await tester.runAsync(ui.fonts);
      final db = AppDatabase(NativeDatabase.memory());
      final scope = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      await tester.runAsync(() async {
        await scope.read(navigationSettingsProvider).ready;
        await scope
            .read(navigationSettingsProvider)
            .update(const NavigationSettings(dashboardVisible: true));
        await scope.read(navigationOrderProvider).ready;
        await scope
            .read(navigationOrderProvider)
            .move(
              'primary',
              [
                'dashboard',
                'customers',
                'orders',
                'tasks',
                'calendar',
                'matrix',
                'files',
                'tools',
              ],
              'files',
              'dashboard',
            );
      });
      PrimaryModule? selected;
      final key = GlobalKey();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: ui.app(
            RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 64,
                child: PrimaryNavigationRail(
                  selectedModule: PrimaryModule.customers,
                  onSelected: (m) => selected = m,
                ),
              ),
            ),
          ),
        ),
      );
      await ui.settle(tester);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('primary-files'))).dy,
        lessThan(
          tester.getTopLeft(find.byKey(const ValueKey('primary-dashboard'))).dy,
        ),
      );
      await tester.tap(find.byKey(const ValueKey('primary-customers')));
      expect(selected, PrimaryModule.customers);
      await ui.settle(tester);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();

      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(() async {
        scope.dispose();
        await db.close();
      });
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
