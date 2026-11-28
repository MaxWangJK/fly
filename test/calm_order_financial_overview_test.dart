import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/features/customers/data/drift_customer_repository.dart';
import 'package:fly/features/orders/data/drift_order_repository.dart';
import 'package:fly/features/orders/domain/order.dart';
import 'package:fly/features/orders/presentation/order_financial_overview.dart';

import 'input_continuity_widget_test.dart' as ui;

void main() {
  for (final scenario in [
    'partial',
    'zero',
    'missingRate',
    'overpaid',
    'refund',
  ]) {
    testWidgets(
      'payment overview preserves actual money and safe percentage: $scenario',
      (tester) async {
        tester.view.physicalSize = const Size(360, 1000);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final db = AppDatabase(NativeDatabase.memory());
        final summary = await tester.runAsync(() async {
          await db.ensureBuiltInData();
          final repo = DriftOrderRepository(db);
          final customer = await DriftCustomerRepository(db)
              .createCustomer(name: 'Financial test');
          var order = await repo.createOrder(
            customerId: customer.id,
            orderNumber: 'UI-M4',
          );
          order = order.copyWith(
            salesAmount: scenario == 'zero' ? 0 : 100000,
            currency: 'USD',
            exchangeRateMicros: scenario == 'missingRate' ? 0 : 7000000,
          );
          await repo.saveOrder(order);
          if (scenario != 'zero') {
            await repo.addPayment(
              order.id,
              amount: scenario == 'overpaid'
                  ? 150000
                  : scenario == 'refund'
                  ? -10000
                  : 25000,
              currency: scenario == 'missingRate' ? 'CNY' : 'USD',
              paymentType: 'Receipt',
              paidAt: DateTime.now(),
            );
          }
          return OrderFinancialSummary(
            order: order,
            items: const [],
            payments: await repo.watchPayments(order.id).first,
          );
        });
        await tester.pumpWidget(
          ui.app(
            SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: OrderFinancialOverview(summary: summary!),
            ),
            phone: true,
          ),
        );
        await ui.settle(tester);
        expect(tester.takeException(), isNull);
        final bar = find.byKey(const ValueKey('order-payment-progress'));
        if (['zero', 'missingRate', 'refund'].contains(scenario)) {
          expect(bar, findsNothing);
          expect(find.text('当前金额无法计算收款比例'), findsOneWidget);
        } else {
          expect(
            tester.widget<LinearProgressIndicator>(bar).value,
            scenario == 'partial' ? .25 : 1,
          );
          expect(
            find.textContaining(scenario == 'partial' ? '25.0%' : '150.0%'),
            findsOneWidget,
          );
        }
        if (scenario == 'overpaid') {
          expect(find.text('USD -500.00'), findsOneWidget);
        }
        if (scenario == 'missingRate') {
          expect(find.text('部分收款无法换算，请填写有效汇率'), findsOneWidget);
        }
        expect(find.textContaining('收款与订单状态分别记录'), findsOneWidget);
        await tester.pumpWidget(const SizedBox.shrink());
        await ui.settle(tester);
        await tester.runAsync(db.close);
        await tester.pump(Duration.zero);
      },
    );
  }
}
