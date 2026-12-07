import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as sql;
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/storage/database_safety.dart';
import 'package:fly/features/customers/data/drift_customer_repository.dart';
import 'package:fly/features/orders/data/drift_order_repository.dart';
import 'package:fly/features/orders/domain/order.dart';
import 'package:fly/features/dashboard/data/dashboard_service.dart';

void main() {
  test('recognition persists, follows month not order date, and cancellation is excluded', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    await db.ensureBuiltInData();
    final customer = await DriftCustomerRepository(db)
        .createCustomer(name: 'Synthetic');
    final repo = DriftOrderRepository(db);
    var order = await repo.createOrder(
      customerId: customer.id,
      orderNumber: 'Profit',
    );
    await repo.saveOrder(
      order.copyWith(
        currency: 'CNY',
        salesAmount: 100000,
        orderDate: DateTime(2020, 1),
      ),
    );
    order = (await repo.watchOrder(order.id).first)!;
    Future<int> profit(DateTime month) async =>
        (await DashboardService(db, now: () => month).load()).monthProfitRmb;
    expect(await profit(DateTime(2026, 12, 7)), 0);
    await repo.saveOrder(
      order.copyWith(profitRecognizedMonth: DateTime(2026, 12, 17)),
    );
    order = (await repo.watchOrder(order.id).first)!;
    expect(order.profitRecognizedMonth, DateTime(2026, 12));
    expect(await profit(DateTime(2026, 12, 7)), 100000);
    expect(await profit(DateTime(2027, 1, 7)), 0);
    expect(
      await repo
          .watchOrders(
            const OrderQuery(
              projection: OrderProjection.status,
              tagId: 'order-awaiting-deposit',
            ),
          )
          .first,
      hasLength(1),
    );
    await repo.saveOrder(order.copyWith(statusId: 'order-cancelled'));
    expect(await profit(DateTime(2026, 12, 7)), 0);
    order = (await repo.watchOrder(order.id).first)!;
    await repo.saveOrder(
      order.copyWith(statusId: 'order-production', profitRecognizedMonth: null),
    );
    expect(await profit(DateTime(2026, 12, 7)), 0);
    final event = await db
        .customSelect(
          "SELECT payload FROM sync_outbox WHERE entity_type='orders' ORDER BY created_at DESC LIMIT 1",
        )
        .getSingle();
    expect(event.read<String>('payload'), contains('profit_recognized_month'));
  });

  for (final failure in [false, true]) {
    test('26 to 27 snapshot, migrate and restore failure=$failure', () async {
      final root = await Directory.systemTemp.createTemp('fly-profit27-');
      final file = File('${root.path}/fly.db');
      AppDatabase? db;
      try {
        db = AppDatabase(NativeDatabase(file));
        await db.ensureBuiltInData();
        final customer = await DriftCustomerRepository(db)
            .createCustomer(name: 'Keep customer');
        final repo = DriftOrderRepository(db);
        final order = await repo.createOrder(
          customerId: customer.id,
          orderNumber: 'Keep order',
        );
        await db.close();
        db = null;
        final old = sql.sqlite3.open(file.path);
        for (final event in ['insert', 'update', 'delete']) {
          old.execute('DROP TRIGGER IF EXISTS sync_orders_$event');
        }
        old.execute('ALTER TABLE orders DROP COLUMN profit_recognized_month');
        old.execute('PRAGMA user_version=26');
        old.close();
        final snapshot = await DatabaseSafety.beforeOpen(root.path);
        expect(snapshot, isNotNull);
        expect(DatabaseSafety.inspect(snapshot!), 26);
        if (failure) {
          final broken = sql.sqlite3.open(file.path);
          broken.execute('PRAGMA foreign_keys=OFF');
          broken.execute("UPDATE orders SET customer_id='missing' WHERE id=?", [
            order.id,
          ]);
          broken.close();
        }

        db = AppDatabase(NativeDatabase(file));
        if (failure) {
          await expectLater(
            db.customSelect('SELECT * FROM orders').get(),
            throwsA(anything),
          );
          await db.close();
          db = null;
          await DatabaseSafety.restoreFailedUpgrade(root.path, snapshot);
          expect(DatabaseSafety.inspect(file.path), 26);
        } else {
          expect(
            (await DriftOrderRepository(
              db,
            ).watchOrder(order.id).first)!.profitRecognizedMonth,
            isNull,
          );
          expect(
            (await db.customSelect('PRAGMA integrity_check').getSingle())
                .data
                .values
                .single,
            'ok',
          );
          await db.close();
          db = null;
          // Actually restore the old database backup, not only inspect its presence.
          await DatabaseSafety.restoreFailedUpgrade(root.path, snapshot);
          expect(DatabaseSafety.inspect(file.path), 26);
        }
        final restored = sql.sqlite3.open(file.path);
        expect(
          restored.select('SELECT name FROM customers WHERE id=?', [
            customer.id,
          ]).single['name'],
          'Keep customer',
        );
        expect(
          restored.select('SELECT order_number FROM orders WHERE id=?', [
            order.id,
          ]).single['order_number'],
          'Keep order',
        );
        restored.close();
      } finally {
        await db?.close();
        await root.delete(recursive: true);
      }
    });
  }
}
