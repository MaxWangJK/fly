import 'package:fly/features/customers/presentation/customer_extension_panel.dart';
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/features/customers/data/drift_customer_repository.dart';
import 'package:fly/features/customers/domain/customer.dart';
import 'package:fly/features/customers/presentation/customer_board.dart';
import 'package:fly/features/customers/presentation/customer_providers.dart';
import 'package:fly/features/customers/presentation/customer_view_state.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';
import 'package:fly/shared/domain/priority.dart';

import 'input_continuity_widget_test.dart' as ui;

class _RejectingCustomerRepository extends DriftCustomerRepository {
  _RejectingCustomerRepository(super.database);
  @override
  Future<CustomerNote> addNote(
    String customerId, {
    required String content,
  }) async => throw StateError('Synthetic save failure');
  @override
  Future<void> saveCustomer(Customer customer) async =>
      throw StateError('Synthetic save failure');
}

void main() {
  test('combined view filters preserve category, search and sort without modifying records', () async {
    final db = AppDatabase(NativeDatabase.memory());
    await db.ensureBuiltInData();
    final repo = DriftCustomerRepository(db);
    final first = await repo.createCustomer(name: 'Atlas buyer');
    final second = await repo.createCustomer(name: 'Other buyer');
    final now = DateTime.now();
    await repo.saveCustomer(
      first.copyWith(
        country: 'France',
        priority: PriorityLevel.high,
        nextFollowUpDate: DateTime(now.year, now.month, now.day),
      ),
    );
    await repo.saveCustomer(second.copyWith(country: 'Spain'));
    final scope = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    const route = (projection: CustomerProjection.all, categoryId: null);
    final subscription = scope.listen(customerListProvider(route), (_, _) {});
    try {
      scope.read(customerSearchProvider.notifier).state = 'buyer';
      scope
          .read(customerUiFiltersProvider.notifier)
          .state = const CustomerUiFilters(
        country: 'France',
        priority: PriorityLevel.high,
        dates: 'today',
      );
      expect(
        (await scope.read(customerListProvider(route).future)).map((c) => c.id),
        [first.id],
      );
      scope.read(customerSortProvider.notifier).state = CustomerSort.name;
      expect((await scope.read(customerListProvider(route).future)).length, 1);
      scope.read(customerSearchProvider.notifier).state = 'absent';
      expect(await scope.read(customerListProvider(route).future), isEmpty);
      expect(scope.read(customerUiFiltersProvider).country, 'France');
      scope.read(customerSearchProvider.notifier).state = '';
      expect(
        (await scope.read(customerListProvider(route).future)).single.id,
        first.id,
      );
      expect(
        (await repo.watchCustomer(first.id).first)!.version,
        first.version + 1,
      );
      expect(db.schemaVersion, 25);
    } finally {
      subscription.close();
      scope.dispose();
      await db.close();
    }
  });

  testWidgets(
    'board failed drag retains source column and supports status menu',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = AppDatabase(NativeDatabase.memory());
      final data = await tester.runAsync(() async {
        await db.ensureBuiltInData();
        final repo = DriftCustomerRepository(db);
        final created = await repo.createCustomer(name: 'Board buyer');
        final statuses = await repo.watchStatuses().first;
        final customer = created.copyWith(statusId: statuses.first.id);
        await repo.saveCustomer(customer);
        return (customer, statuses);
      });
      final (customer, statuses) = data!;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            customerRepositoryProvider.overrideWithValue(
              _RejectingCustomerRepository(db),
            ),
          ],
          child: ui.app(
            CustomerBoard(customers: [customer], statuses: statuses),
          ),
        ),
      );
      await ui.settle(tester);
      final target = tester.widget<DragTarget<Customer>>(
        find.byKey(ValueKey('customer-column-${statuses[1].id}')),
      );
      target.onAcceptWithDetails!(
        DragTargetDetails(data: customer, offset: Offset.zero),
      );
      await ui.settle(tester);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(ValueKey('customer-column-${statuses.first.id}')),
          matching: find.text('Board buyer'),
        ),
        findsOneWidget,
      );
      expect(
        (await tester.runAsync(
          () => DriftCustomerRepository(db).watchCustomer(customer.id).first,
        ))!.statusId,
        statuses.first.id,
      );
      expect(find.byTooltip('修改客户状态'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await ui.settle(tester);
      await tester.runAsync(db.close);
      await tester.pump(Duration.zero);
    },
  );
  testWidgets('failed note save preserves draft and does not create a record', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = AppDatabase(NativeDatabase.memory());
    await tester.runAsync(db.ensureBuiltInData);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          customerRepositoryProvider.overrideWithValue(
            _RejectingCustomerRepository(db),
          ),
        ],
        child: ui.app(
          CustomerExtensionPanel(
            customerId: 'test-draft',
            type: DetailExtensionType.notes,
            onClose: () {},
          ),
        ),
      ),
    );
    await ui.settle(tester);
    final field = find.byKey(const ValueKey('new-customer-note'));
    final input = field.evaluate().isNotEmpty
        ? field
        : find.byType(TextField).last;
    await tester.enterText(input, 'Draft to keep');
    await tester.tap(find.byKey(const ValueKey('save-customer-record')));
    await ui.settle(tester);
    expect(find.text('Draft to keep'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(
      (await tester.runAsync(
        () => DriftCustomerRepository(db).watchNotes('test-draft').first,
      ))!,
      isEmpty,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await ui.settle(tester);
    await tester.runAsync(db.close);
    await tester.pump(Duration.zero);
  });
}
