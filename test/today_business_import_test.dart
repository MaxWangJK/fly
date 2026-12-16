import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/features/customers/data/drift_customer_repository.dart';
import 'package:fly/features/files/data/business_file_index.dart';
import 'package:fly/features/files/data/managed_file_repository.dart';
import 'package:fly/features/files/data/managed_file_storage.dart';
import 'package:fly/features/files/presentation/business_import_target.dart';
import 'package:fly/features/files/presentation/local_file_visual.dart';
import 'package:fly/features/orders/data/drift_order_repository.dart';
import 'package:fly/features/orders/domain/order.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';
import 'package:fly/features/tasks/presentation/today_business.dart';

void main() {
  late AppDatabase db;
  late DriftOrderRepository orders;
  late SalesOrder order;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.ensureBuiltInData();
    final customer = await DriftCustomerRepository(db)
        .createCustomer(name: 'Max');
    orders = DriftOrderRepository(db);
    order = await orders.createOrder(
      customerId: customer.id,
      orderNumber: 'MX01',
    );
  });
  tearDown(() => db.close());
  test(
    'today shows one row per active order and excludes closed orders',
    () async {
      Future<List<PendingOrder>> read() async {
        final scope = ProviderContainer(
          overrides: [databaseProvider.overrideWithValue(db)],
        );
        try {
          return await scope.read(pendingOrdersProvider.future);
        } finally {
          scope.dispose();
        }
      }

      expect(await read(), isEmpty);
      final items = [
        for (final name in ['A', 'B'])
          await orders.addProductionItem(
            order.id,
            factoryName: 'Factory',
            productName: name,
            quantityMilli: 1000,
            unit: 'pcs',
            salesAmount: 100,
            factoryCost: 10,
          ),
      ];
      expect((await read()).single.missing, 2);
      await orders.updateFactoryOrderStatus(
        items.first.id,
        FactoryOrderStatus.producing,
      );
      await orders.saveOrder(order.copyWith(urgency: true));
      final row = (await read()).single;
      expect(row.urgent, isTrue);
      expect(row.missing, 1);
      await orders.saveOrder(
        order.copyWith(statusId: 'order-completed', urgency: true),
      );
      expect(await read(), isEmpty);
    },
  );
  test(
    'business import creates the owner folders and rejects stale owner IDs',
    () async {
      final dir = await Directory.systemTemp.createTemp('fly-import-');
      addTearDown(() => dir.delete(recursive: true));
      final index = BusinessFileIndex(db);
      final snapshot = await index.load();
      final target = snapshot.locations[businessFolderId('order', order.id)]!;
      expect(businessPath(snapshot, target), 'Max › MX01');
      final folder = await index.ensureDestination(target);
      final source = await File('${dir.path}/PI.pdf').writeAsString('test');
      final storage = ManagedFileStorage(dir.path);
      final copy = await storage.import(source.path, folderId: folder);
      final id = await ManagedFileRepository(
        db,
        storage: storage,
      ).commit(copy, folderId: folder);
      expect((await index.load()).contents(folder).single.id, id);
      expect(await localCopy(storage.absolute(copy.relativePath), 4), isTrue);
      expect(await localCopy(storage.absolute(copy.relativePath), 5), isFalse);
      await File(storage.absolute(copy.relativePath)).delete();
      expect(await localCopy(storage.absolute(copy.relativePath), 4), isFalse);
      await db.customStatement('UPDATE orders SET deleted_at=1');
      await expectLater(index.ensureDestination(target), throwsStateError);
    },
  );
}
