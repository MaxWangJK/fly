import 'package:fly/app/settings/navigation_settings.dart';
import 'package:fly/shared/design_system/mobile_record_row.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/app/app.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/features/customers/data/drift_customer_repository.dart';
import 'package:fly/features/customers/domain/customer.dart';
import 'package:fly/features/customers/presentation/customer_detail_panel.dart';
import 'package:fly/features/customers/presentation/customer_providers.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';
import 'package:fly/shared/design_system/capsule_navigation.dart';
import 'package:fly/l10n/fly_localizations.dart';

import 'input_continuity_widget_test.dart' as ui;

class _FailedNameRepository extends DriftCustomerRepository {
  _FailedNameRepository(super.db);
  @override
  Future<void> saveCustomer(Customer customer) async =>
      throw StateError('Synthetic save failure');
}

void main() {
  testWidgets(
    'landscape queue keeps search and close reachable above keyboard',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      tester.view.physicalSize = const Size(844, 390);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.view.resetViewInsets();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });
      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() async {
        await db.ensureBuiltInData();
        final nav = NavigationSettingsController(db);
        await nav.ready;
        await nav.update(const NavigationSettings(dashboardVisible: true));
        nav.dispose();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            localeProvider.overrideWith((ref) => const Locale('en')),
          ],
          child: const FlyApp(),
        ),
      );
      await ui.settle(tester);
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(FlyApp)),
      );
      scope.read(appRouterProvider).go('/dashboard');
      await ui.settle(tester);
      final metric = find.byKey(const ValueKey('dashboard-metric-customers'));
      await tester.ensureVisible(metric);
      await tester.tapAt(tester.getTopLeft(metric) + const Offset(28, 28));
      await ui.settle(tester);
      await tester.tap(find.byKey(const ValueKey('dashboard-queue-search')));
      tester.view.viewInsets = const FakeViewPadding(bottom: 180);
      await ui.settle(tester);
      expect(
        find.byKey(const ValueKey('dashboard-queue-close')).hitTestable(),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('dashboard-queue-search')),
        'none',
      );
      await ui.settle(tester);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('dashboard-queue-close')));
      await ui.settle(tester);
      tester.view.resetViewInsets();
      await tester.pumpWidget(const SizedBox.shrink());
      await ui.settle(tester);
      await tester.runAsync(db.close);
      debugDefaultTargetPlatformOverride = null;
    },
  );
  testWidgets(
    'customer rename keeps duplicate warning, draft and original record until a valid save',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = AppDatabase(NativeDatabase.memory());
      final first = await tester.runAsync(() async {
        await db.ensureBuiltInData();
        final repo = DriftCustomerRepository(db);
        final first = await repo.createCustomer(name: 'Atlas');
        await repo.createCustomer(name: 'Cedar');
        return first;
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: ui.app(CustomerDetailPanel(customerId: first!.id)),
        ),
      );
      await ui.settle(tester);
      await tester.tap(find.byTooltip('编辑客户名称'));
      await ui.settle(tester);
      final field = find.byKey(ValueKey('customer-name-${first.id}'));
      await tester.enterText(field, '');
      await tester.tap(find.text('保存'));
      await ui.settle(tester);
      expect(find.text('请输入客户名称'), findsOneWidget);
      await tester.enterText(field, 'Cedar');
      await tester.tap(find.text('保存'));
      await ui.settle(tester);
      expect(
        find.text(
          const FlyLocalizations(Locale('zh')).t('openExistingCustomer'),
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.text(const FlyLocalizations(Locale('zh')).t('useDifferentName')),
      );
      await ui.settle(tester);
      expect(tester.widget<TextField>(field).controller!.text, 'Cedar');
      expect(
        (await tester.runAsync(
          () => DriftCustomerRepository(db).watchCustomer(first.id).first,
        ))!.name,
        'Atlas',
      );
      await tester.enterText(field, 'Birch');
      await tester.tap(find.text('保存'));
      await ui.settle(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        (await tester.runAsync(
          () => DriftCustomerRepository(db).watchCustomer(first.id).first,
        ))!.name,
        'Birch',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await ui.settle(tester);
      await tester.runAsync(db.close);
    },
  );
  testWidgets(
    '320 wide English large text: toolbar search, keyboard, sticky header and real filters',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      tester.view.physicalSize = const Size(640, 1440);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.view.resetViewInsets();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });
      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() async {
        await db.ensureBuiltInData();
        for (var i = 0; i < 12; i++) {
          await DriftCustomerRepository(db).createCustomer(name: 'Buyer $i');
        }
        final navigation = NavigationSettingsController(db);
        await navigation.ready;
        await navigation.update(
          const NavigationSettings(dashboardVisible: true),
        );
        navigation.dispose();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            localeProvider.overrideWith((ref) => const Locale('en')),
          ],
          child: const FlyApp(),
        ),
      );
      await ui.settle(tester);
      final scope = ProviderScope.containerOf(
        tester.element(find.byType(FlyApp)),
      );
      scope.read(appRouterProvider).go('/customers/all');
      await ui.settle(tester);
      expect(find.byKey(const ValueKey('customer-list-columns')), findsNothing);
      expect(
        tester
            .widget<FlyCapsuleNavigation>(find.byType(FlyCapsuleNavigation))
            .labels,
        hasLength(5),
      );
      final search = find.byKey(const ValueKey('customer-search-button'));
      expect(
        find.descendant(
          of: find.byType(FloatingActionButton),
          matching: find.byIcon(Icons.search),
        ),
        findsNothing,
      );
      await tester.tap(search);
      await ui.settle(tester);
      final input = find.byKey(const ValueKey('customer-search-input'));
      await tester.enterText(input, 'Buyer 11');
      await ui.settle(tester);
      expect(
        find.descendant(
          of: find.byType(FlyMobileRecordRow),
          matching: find.text('Buyer 11'),
        ),
        findsOneWidget,
      );
      expect(find.text('Buyer 0'), findsNothing);
      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      await ui.settle(tester);
      expect(tester.getSize(find.byType(FlyCapsuleNavigation)).height, 0);
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await tester.tap(find.byTooltip('Close search'));
      await ui.settle(tester);
      expect(scope.read(customerSearchProvider), isEmpty);
      await tester.drag(find.byType(ListView).first, const Offset(0, -200));
      await ui.settle(tester);
      expect(
        find.byKey(const ValueKey('customer-search-button')),
        findsOneWidget,
      );
      await tester.tap(find.byIcon(Icons.filter_list).first);
      await ui.settle(tester);
      expect(find.byType(DraggableScrollableSheet), findsOneWidget);
      expect(find.byKey(const ValueKey('filter-country')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('filter-panel-close')));
      await ui.settle(tester);
      await tester.tap(find.byKey(const ValueKey('capsule-destination-4')));
      await ui.settle(tester);
      await tester.tap(find.byKey(const ValueKey('my-workspace')));
      await ui.settle(tester);
      final followUps = find.byKey(
        const ValueKey('dashboard-metric-customers'),
      );
      await tester.ensureVisible(followUps);
      await tester.tap(followUps);
      await ui.settle(tester);
      final drawer = find.byKey(const ValueKey('dashboard-action-drawer'));
      final initialHeight = tester.getSize(drawer).height;
      await tester.drag(
        find.byKey(const ValueKey('detent-sheet-grip')),
        const Offset(0, -150),
      );
      await ui.settle(tester);
      expect(tester.getSize(drawer).height, greaterThan(initialHeight));
      await tester.tap(find.byKey(const ValueKey('dashboard-queue-search')));
      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      await ui.settle(tester);
      expect(tester.takeException(), isNull);
      tester.view.resetViewInsets();
      await ui.settle(tester);
      await tester.tap(find.byKey(const ValueKey('dashboard-queue-close')));
      await ui.settle(tester);
      await tester.pumpWidget(const SizedBox.shrink());
      await ui.settle(tester);
      await tester.runAsync(db.close);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'explicit customer name editor retains unsaved text after failure',
    (tester) async {
      tester.view.physicalSize = const Size(900, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = AppDatabase(NativeDatabase.memory());
      final created = await tester.runAsync(() async {
        await db.ensureBuiltInData();
        return DriftCustomerRepository(db).createCustomer(name: 'Original');
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            customerRepositoryProvider.overrideWithValue(
              _FailedNameRepository(db),
            ),
          ],
          child: ui.app(CustomerDetailPanel(customerId: created!.id)),
        ),
      );
      await ui.settle(tester);
      await tester.tap(find.byTooltip('编辑客户名称'));
      await ui.settle(tester);
      await tester.enterText(
        find.byKey(ValueKey('customer-name-${created.id}')),
        'Changed name',
      );
      await tester.tap(find.text('保存'));
      await ui.settle(tester);
      expect(find.text('Changed name'), findsOneWidget);
      expect(find.byType(AlertDialog), findsOneWidget);
      final stored = await tester.runAsync(
        () => DriftCustomerRepository(db).watchCustomer(created.id).first,
      );
      expect(stored!.name, 'Original');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await ui.settle(tester);
      await tester.runAsync(db.close);
    },
  );
}
