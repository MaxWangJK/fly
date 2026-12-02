import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/features/orders/domain/order.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/browser_workspace.dart';
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/business_service.dart';

import 'business_workflow_test.dart' show TestWorkflowVault;

void main() {
  test('existing V2 grants remain frozen until explicit V3 migration', () {
    final vault = TestWorkflowVault(),
        bridge = BrowserBridge('synthetic-v3', TestWorkflowVault());
    final b = BrowserBridge('synthetic-v3', vault);
    const ext = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
    final profile = '1' * 32, hash = 'a' * 64;
    final body = {
      'confirmed': true,
      'hostSha256': hash,
      'migrateExisting': false,
    };
    b.desktop('trust_enable', body);
    b.native('status', ext, profile, {
      'trustedClient': 1,
      'hostSha256': hash,
      'nativeHostVersion': '1.1.0',
      'chromeParentVerified': true,
    });
    final key = '${browserVaultKey('synthetic-v3')}.Grants',
        grants = jsonDecode(vault.read(key)!) as Map;
    grants['$ext:$profile']['presetVersion'] = 2;
    vault.write(key, jsonEncode(grants));
    expect(b.hasScope(ext, profile, 'orders.financial.read'), false);
    b.desktop('trust_enable', body);
    expect(b.hasScope(ext, profile, 'orders.create'), false);
    b.desktop('trust_enable', {...body, 'migrateExisting': true});
    expect(b.hasScope(ext, profile, 'orders.financial.read'), true);
    expect(bridge.hasScope(ext, profile, 'orders.financial.read'), false);
  });

  test('reviewed orders preserve original financial formulas, versioning, scopes and receipts', () async {
    final root = await Directory.systemTemp.createTemp('fly-workspace-orders-');
    final server = await LocalBusinessServer.start(
      root.path,
      vault: TestWorkflowVault(),
    );
    const extension = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
    final profile = '1' * 32;
    Future<Map<String, Object?>> call(
      String view,
      Map<String, dynamic> payload,
    ) => server.workspaceBusiness.handle(
      {'view': view, 'payload': payload},
      extension,
      profile,
    );
    void scopes(Iterable<String> values) => server.browser.desktop('update', {
      'id': '$extension:$profile',
      'scopes': values.toList(),
    });
    Future<Map<String, Object?>> preview(
      Map<String, dynamic> fields, {
      String? id,
      int version = 0,
    }) => call('business_preview', {
      'kind': 'orders',
      'id': id,
      'expectedVersion': version,
      'fields': fields,
      'requestId': const Uuid().v4(),
    });
    server.browser.enable();
    final pending = server.browser.native('pair', extension, profile);
    server.browser.desktop('approve', {
      'code': pending['code'],
      'scopes': browserScopes.toList(),
    });
    try {
      final customer = await server.business.customers.createCustomer(
        name: 'Synthetic order customer',
      );
      final plan = await preview({
        'customerId': customer.id,
        'orderNumber': 'PI-TEST-104',
        'statusId': 'order-awaiting-deposit',
      });
      expect(
        await server.business.orders
            .watchOrders(const OrderQuery(projection: OrderProjection.all))
            .first,
        isEmpty,
      );
      final committed = await call('business_commit', {
        'previewId': plan['previewId'],
        'confirmed': true,
      });
      expect(
        await call('business_commit', {
          'previewId': plan['previewId'],
          'confirmed': true,
        }),
        committed,
      );
      final id = committed['id'] as String;
      var order = (await server.business.orders.watchOrder(id).first)!;
      order = order.copyWith(
        salesAmount: 8000,
        currency: 'USD',
        exchangeRateMicros: 7200000,
      );
      await server.business.orders.saveOrder(order);
      await server.business.orders.addPayment(
        id,
        amount: 14400,
        currency: 'CNY',
        paymentType: 'Synthetic',
        paidAt: DateTime(2026),
      );
      await server.business.orders.addPayment(
        id,
        amount: 1000,
        currency: 'USD',
        paymentType: 'Synthetic',
        paidAt: DateTime(2026),
      );
      await server.business.orders.addCostEntry(
        id,
        amountMinor: 20000,
        currency: 'CNY',
        costType: 'Synthetic',
        occurredAt: DateTime(2026),
      );
      final detail = await call('business_detail', {
        'kind': 'orders',
        'id': id,
      });
      final finance = detail['financial'] as Map;
      expect(finance['receivedMinor'], 3000);
      expect(finance['outstandingMinor'], 5000);
      expect(finance['estimatedProfitMinor'], 37600);
      final patch = await preview(
        {'statusId': 'order-production', 'deliveryDate': '2026-12-10'},
        id: id,
        version: detail['version'] as int,
      );
      await call('business_commit', {
        'previewId': patch['previewId'],
        'confirmed': true,
      });
      expect(
        (await server.business.orders.watchOrder(id).first)!.salesAmount,
        8000,
      );
      await expectLater(
        preview(
          {'salesAmount': 999},
          id: id,
          version: detail['version'] as int,
        ),
        throwsA(isA<BusinessFailure>()),
      );
      final workspace = BrowserWorkspace(server.business, server.browser);
      final rows = await workspace.read(
        {
          'view': 'orders',
          'query': 'PI-TEST',
          'status': 'order-production',
          'offset': 0,
          'limit': 20,
        },
        extension,
        profile,
      );
      expect(rows['total'], 1);
      final options = await call('business_options', {'kind': 'orders'});
      expect(options['statuses'], hasLength(6));
      scopes(browserScopes.where((s) => s != 'orders.financial.read'));
      final restricted = await call('business_detail', {
        'kind': 'orders',
        'id': id,
      });
      expect(restricted['financialRestricted'], true);
      expect(restricted.containsKey('financial'), false);
      // A customer edited after review must invalidate creation without a write.
      scopes(browserScopes);
      final stale = await preview({
        'customerId': customer.id,
        'orderNumber': 'PI-STALE',
        'statusId': 'order-awaiting-deposit',
      });
      await server.business.customers.saveCustomer(
        customer.copyWith(country: 'Changed'),
      );
      await expectLater(
        call('business_commit', {
          'previewId': stale['previewId'],
          'confirmed': true,
        }),
        throwsA(isA<BusinessFailure>()),
      );
    } finally {
      await server.close();
      await root.delete(recursive: true);
    }
  });
}
