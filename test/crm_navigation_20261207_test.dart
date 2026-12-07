import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/app/app.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/features/customers/data/drift_customer_repository.dart';
import 'package:fly/features/customers/presentation/customer_sidebar.dart';
import 'package:fly/features/orders/data/drift_order_repository.dart';
import 'package:fly/features/orders/presentation/order_stage_strip.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';

import 'input_continuity_widget_test.dart' as ui;

void main() {
  testWidgets(
    'category routes retain selected row; customer priority hidden; order stages and profit editable',
    (tester) async {
      ui.viewport(tester, false);
      await tester.runAsync(ui.fonts);
      final captureKey = GlobalKey();
      final db = AppDatabase(NativeDatabase.memory());
      final seeded = await tester.runAsync(() async {
        await db.ensureBuiltInData();
        final categories = await db.select(db.customerCategories).get();
        final crm = DriftCustomerRepository(db);
        final customer = await crm.createCustomer(
          name: 'Synthetic UI customer',
        );
        await crm.saveCustomer(
          customer.copyWith(categoryId: categories.first.id),
        );
        final order = await DriftOrderRepository(db)
            .createOrder(customerId: customer.id, orderNumber: 'UI profit');
        return (categories, order);
      });
      final scope = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: scope,
          child: RepaintBoundary(key: captureKey, child: const FlyApp()),
        ),
      );
      await ui.settle(tester);
      final router = scope.read(appRouterProvider);
      final categories = seeded!.$1;
      for (final category in categories.take(2)) {
        router.go('/customers/category/${category.id}');
        await ui.settle(tester);
        final tile = find.descendant(
          of: find.byType(CustomerSidebar),
          matching: find.widgetWithText(ListTile, category.name),
        );
        expect(tester.widget<ListTile>(tile).selected, isTrue);
        expect(tester.widget<ListTile>(tile).leading, isNull);
      }
      expect(find.text('最近7天'), findsNothing);
      expect(find.text('收集箱'), findsNothing);
      expect(find.text('优先级'), findsNothing);
      router.go('/customers/category/${categories.first.id}');
      await ui.settle(tester);
      expect(find.text('两月后'), findsNothing);
      await tester.tap(find.text('三天后').first);
      await ui.settle(tester);
      expect(find.textContaining('将在 ', findRichText: true), findsWidgets);
      await ui.capture(tester, captureKey, 'crm-customer-20261207');
      router.go('/orders/all');
      await ui.settle(tester);
      final stage = find.descendant(
        of: find.byType(OrderStageStrip),
        matching: find.text('生产中'),
      );
      await tester.ensureVisible(stage);
      await tester.tap(stage);
      await tester.pump(const Duration(milliseconds: 70));
      await tester.tap(stage);
      await ui.settle(tester);
      final repo = DriftOrderRepository(db);
      final order = await tester.runAsync(
        () => repo.watchOrder(seeded.$2.id).first,
      );
      expect(order!.statusId, 'order-production');
      final checkbox = find.byKey(const ValueKey('order-profit-recognition'));
      await tester.ensureVisible(checkbox);
      await tester.tap(checkbox);
      await ui.settle(tester);
      final saved = await tester.runAsync(
        () => repo.watchOrder(order.id).first,
      );
      expect(saved!.profitRecognizedMonth, isNotNull);
      expect(find.text('重要订单'), findsNothing);
      expect(find.text('一般订单'), findsNothing);
      await ui.capture(tester, captureKey, 'crm-order-20261207');
      await tester.pumpWidget(const SizedBox.shrink());
      scope.dispose();
      await ui.settle(tester);
      await tester.runAsync(db.close);
      debugDefaultTargetPlatformOverride = null;
    },
  );
}
