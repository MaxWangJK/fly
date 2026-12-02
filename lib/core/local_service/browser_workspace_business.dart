import 'dart:convert';

import 'package:uuid/uuid.dart';
import 'package:drift/drift.dart';

import '../../features/orders/domain/order.dart';
import '../../features/orders/domain/order_lifecycle.dart';

import 'browser_bridge.dart';
import 'business_service.dart';

/// Fixed, reviewed Workspace operations; no arbitrary Desktop command channel.
final class BrowserWorkspaceBusiness {
  BrowserWorkspaceBusiness(
    this.business,
    this.bridge, {
    DateTime Function()? clock,
  }) : clock = clock ?? DateTime.now;
  final LocalBusinessService business;
  final BrowserBridge bridge;
  final DateTime Function() clock;
  final _plans =
      <
        String,
        ({
          String principal,
          String grant,
          String request,
          String encoded,
          DateTime expires,
          String command,
          Map<String, dynamic> spec,
        })
      >{};
  static const views = {
    'business_detail',
    'business_options',
    'business_preview',
    'business_commit',
  };
  static const fields = {
    'orders': {'statusId', 'deliveryDate'},
    'customers': {
      'name',
      'companyName',
      'country',
      'website',
      'categoryId',
      'statusId',
      'nextAction',
      'nextFollowUpDate',
    },
    'tasks': {
      'title',
      'description',
      'dueDate',
      'listId',
      'importance',
      'urgency',
      'completed',
    },
  };

  void checkScope(Object? view, String extension, String profile) {
    if (!views.contains(view)) throw const BusinessFailure('invalid_view');
    // Per-object scopes are checked below, including again after async work.
    bridge.requireScope(extension, profile, 'workspace.business.read');
  }

  void _keys(Map value, Set<String> keys) {
    if (value.keys.any((key) => !keys.contains(key))) {
      throw const BusinessFailure('invalid_request');
    }
  }

  String _kind(Object? value) {
    if (!fields.containsKey(value)) throw const BusinessFailure('invalid_view');
    return value as String;
  }

  Future<Map<String, Object?>> _detail(String kind, String id) async {
    final row = kind == 'orders'
        ? await business.order(id)
        : kind == 'customers'
        ? await business.customer(id)
        : await business.task(id);
    if (row == null || row['deletedAt'] != null) {
      throw const BusinessFailure('not_found');
    }
    if (kind == 'orders' && row['customerId'] != null) {
      final parent = await business.customer(row['customerId'] as String);
      if (parent == null || parent['deletedAt'] != null) {
        throw const BusinessFailure('not_found');
      }
    }
    final projected = <String, Object?>{};
    final truncated = <String>[];
    for (final field in fields[kind]!) {
      final value = field == 'completed'
          ? row['status'] == 'completed'
          : row[field];
      final maximum = field == 'description' ? 4000 : 500;
      if (value is String && value.length > maximum) {
        projected[field] = value.substring(0, maximum);
        truncated.add(field);
      } else {
        projected[field] = value;
      }
    }
    return {
      'kind': kind,
      'id': id,
      'version': row['version'],
      'fields': projected,
      'truncated': truncated,
      if (kind == 'orders') 'orderNumber': row['orderNumber'],
      if (kind == 'orders') 'customerId': row['customerId'],
    };
  }

  Future<Map<String, Object?>> _financial(String id) async {
    // Reject oversized child sets rather than silently computing partial totals.
    return business.database.transaction(() async {
      for (final table in [
        'order_production_items',
        'order_payments',
        'order_cost_entries',
      ]) {
        final count = await business.database
            .customSelect(
              'SELECT COUNT(*) AS n FROM $table WHERE order_id=? AND deleted_at IS NULL',
              variables: [Variable(id)],
            )
            .getSingle();
        if (count.read<int>('n') > 1000) return {'unavailable': 'record_limit'};
      }
      final order = await business.orders.watchOrder(id).first;
      if (order == null || order.deletedAt != null) {
        throw const BusinessFailure('not_found');
      }
      final items = await business.orders.watchItems(id).first;
      final payments = await business.orders.watchPayments(id).first;
      final costs = await business.orders.watchCostEntries(id).first;
      if (items.length > 1000 ||
          payments.length > 1000 ||
          costs.length > 1000) {
        return {'unavailable': 'record_limit'};
      }
      final summary = OrderFinancialSummary(
        order: order,
        items: items,
        payments: payments,
        costEntries: costs,
      );
      return {
        'salesCurrency': order.currency,
        'salesMinor': order.salesAmount,
        'receivedMinor': summary.receivedInSalesCurrency,
        'outstandingMinor': summary.outstandingAmount,
        'profitCurrency': 'CNY',
        'estimatedProfitMinor': summary.profit,
        'receivedByCurrency': summary.receivedByCurrency,
        'costByCurrency': summary.costByCurrency,
        'hasCostRecords':
            items.isNotEmpty ||
            costs.isNotEmpty ||
            order.inlandCost + order.portCharges + order.otherCost != 0,
      };
    });
  }

  Future<Map<String, Object?>> handle(
    Map<String, dynamic> args,
    String extension,
    String profile,
  ) async {
    _keys(args, {'view', 'payload'});
    final view = args['view'];
    checkScope(view, extension, profile);
    if (args['payload'] is! Map<String, dynamic>) {
      throw const BusinessFailure('invalid_request');
    }
    final payload = args['payload'] as Map<String, dynamic>;
    final principal = '$extension:$profile',
        grant = bridge.grantRevision(extension, profile);
    void check(String scope) {
      bridge.requireScope(extension, profile, scope);
      if (bridge.grantRevision(extension, profile) != grant) {
        throw const BusinessFailure('browser_unpaired');
      }
    }

    _plans.removeWhere((_, plan) => !clock().isBefore(plan.expires));
    if (view == 'business_detail' || view == 'business_options') {
      _keys(
        payload,
        view == 'business_detail'
            ? {'kind', 'id'}
            : payload['kind'] == 'orders'
            ? {'kind', 'query'}
            : {'kind'},
      );
      final kind = _kind(payload['kind']);
      check('$kind.read');
      final Map<String, Object?> result;
      if (view == 'business_detail') {
        result = await _detail(
          kind,
          LocalBusinessService.text(payload['id'], max: 128, required: true),
        );
        if (kind == 'orders') {
          final permitted = bridge.hasScope(
            extension,
            profile,
            'orders.financial.read',
          );
          result['financialRestricted'] = !permitted;
          if (permitted) {
            result['financial'] = await _financial(payload['id'] as String);
            check('orders.financial.read');
            if ((await business.order(payload['id'] as String))?['version'] !=
                result['version']) {
              throw const BusinessFailure('version_conflict');
            }
          }
        }
      } else if (kind == 'orders') {
        final customerQuery = LocalBusinessService.text(
          payload['query'] ?? '',
          max: 120,
        ).trim();
        final canReadCustomers = bridge.hasScope(
          extension,
          profile,
          'customers.read',
        );
        final customers = canReadCustomers
            ? await (business.database.select(business.database.customers)
                    ..where(
                      (row) =>
                          row.deletedAt.isNull() &
                          (row.name.contains(customerQuery) |
                              row.companyName.contains(customerQuery)),
                    )
                    ..orderBy([(row) => OrderingTerm.desc(row.createdAt)])
                    ..limit(100))
                  .get()
            : [];
        result = {
          'kind': kind,
          'statuses': [
            for (final s in OrderLifecycle.stages) {'id': s.$1, 'name': s.$2},
          ],
          'customers': [
            for (final c in customers)
              {
                'id': c.id,
                'name': c.name.length > 200 ? c.name.substring(0, 200) : c.name,
              },
          ],
        };
        if (canReadCustomers) check('customers.read');
      } else if (kind == 'customers') {
        result = {
          'kind': kind,
          'categories': [
            for (final c
                in (await business.customers.watchCategories().first).take(100))
              {'id': c.id, 'name': c.name},
          ],
          'statuses': [
            for (final s
                in (await business.customers.watchStatuses().first).take(100))
              {'id': s.id, 'name': s.name},
          ],
        };
      } else {
        result = {
          'kind': kind,
          'lists': [
            for (final row in (await business.tasks.watchLists().first).take(
              100,
            ))
              {'id': row.id, 'name': row.name, 'parentId': row.parentId},
          ],
        };
      }
      check('$kind.read');
      return result;
    }
    if (view == 'business_preview') {
      _keys(payload, {'kind', 'id', 'expectedVersion', 'fields', 'requestId'});
      final kind = _kind(payload['kind']),
          id = LocalBusinessService.optionalId(payload['id']);
      final operation =
          '${kind == 'customers'
              ? 'customer'
              : kind == 'orders'
              ? 'order'
              : 'task'}.${id == null ? 'create' : 'patch'}';
      final scope = '$kind.${id == null ? 'create' : 'update'}';
      check('$kind.read');
      check(scope);
      final raw = payload['fields'];
      final version = payload['expectedVersion'];
      if (raw is! Map<String, dynamic> ||
          raw.isEmpty ||
          version is! int ||
          version < 0 ||
          (id == null && version != 0) ||
          raw.keys.any(
            (key) =>
                !(id == null
                        ? kind == 'orders'
                              ? {'customerId', 'orderNumber', 'statusId'}
                              : kind == 'customers'
                              ? {
                                  'name',
                                  'country',
                                  'categoryId',
                                  'statusId',
                                  'source',
                                }
                              : {
                                  'title',
                                  'description',
                                  'listId',
                                  'dueDate',
                                  'importance',
                                  'urgency',
                                }
                        : fields[kind]!)
                    .contains(key),
          )) {
        throw const BusinessFailure('invalid_field');
      }
      final request = LocalBusinessService.text(
        payload['requestId'],
        max: 36,
        required: true,
      );
      if (!RegExp(r'^[0-9a-f-]{36}$').hasMatch(request) ||
          utf8.encode(jsonEncode(raw)).length > 16000) {
        throw const BusinessFailure('invalid_request');
      }
      for (final entry in raw.entries) {
        if ({'importance', 'urgency', 'completed'}.contains(entry.key)) {
          if (entry.value is! bool) {
            throw const BusinessFailure('invalid_field');
          }
        } else if ({
              'categoryId',
              'statusId',
              'dueDate',
              'nextFollowUpDate',
              'deliveryDate',
            }.contains(entry.key) &&
            entry.value == null) {
          continue;
        } else {
          LocalBusinessService.text(
            entry.value,
            max: entry.key == 'description' ? 4000 : 500,
          );
        }
      }
      final spec = <String, dynamic>{
        'kind': kind,
        'operation': operation,
        'scope': scope,
        'id': id,
        'expectedVersion': version,
        'fields': jsonDecode(jsonEncode(raw)) as Map<String, dynamic>,
      };
      if (kind == 'orders' && id == null) {
        check('customers.read');
        final customer = await business.customer(
          LocalBusinessService.text(
            raw['customerId'],
            max: 128,
            required: true,
          ),
        );
        if (customer == null || customer['deletedAt'] != null) {
          throw const BusinessFailure('not_found');
        }
        spec['customerVersion'] = customer['version'];
      }
      final encoded = jsonEncode(spec);
      final prior = _plans.entries
          .where(
            (entry) =>
                entry.value.principal == principal &&
                entry.value.request == request,
          )
          .firstOrNull;
      if (prior != null) {
        if (prior.value.grant != grant || prior.value.encoded != encoded) {
          throw const BusinessFailure('idempotency_conflict');
        }
        return _preview(prior.key, prior.value.spec, prior.value.expires);
      }
      if (id != null && (await _detail(kind, id))['version'] != version) {
        throw const BusinessFailure('version_conflict');
      }
      check(scope);
      if (_plans.length >= 64) throw const BusinessFailure('busy');
      final token = browserRandom(16),
          expires = clock().add(const Duration(minutes: 5));
      _plans[token] = (
        principal: principal,
        grant: grant,
        request: request,
        encoded: encoded,
        expires: expires,
        command: const Uuid().v4(),
        spec: spec,
      );
      return _preview(token, spec, expires);
    }
    _keys(payload, {'previewId', 'confirmed'});
    final token = LocalBusinessService.text(
          payload['previewId'],
          max: 32,
          required: true,
        ),
        plan = _plans[token];
    if (plan == null ||
        plan.principal != principal ||
        plan.grant != grant ||
        payload['confirmed'] != true) {
      throw const BusinessFailure('preview_expired');
    }
    final spec = plan.spec,
        kind = spec['kind'] as String,
        scope = spec['scope'] as String;
    check('$kind.read');
    check(scope);
    return business.database.transaction(() async {
      check(scope);
      final result = await business.command(
        commandId: plan.command,
        operation: spec['operation'] as String,
        id: spec['id'] as String?,
        body: {
          if (spec['id'] != null) 'expectedVersion': spec['expectedVersion'],
          if (kind == 'orders' && spec['id'] == null)
            'customerVersion': spec['customerVersion'],
          if (spec['id'] != null)
            'patch': spec['fields']
          else
            ...spec['fields'] as Map<String, dynamic>,
        },
      );
      check(scope);
      // Do not return the internal command receipt's broad Desktop projection.
      return {
        'kind': kind,
        'id': result['id'],
        'version': result['version'],
        'committed': true,
      };
    });
  }

  Map<String, Object?> _preview(
    String token,
    Map<String, dynamic> spec,
    DateTime expires,
  ) => {
    'previewId': token,
    'expiresAt': expires.toUtc().toIso8601String(),
    'kind': spec['kind'],
    'id': spec['id'],
    'expectedVersion': spec['expectedVersion'],
    'fields': jsonDecode(jsonEncode(spec['fields'])),
  };
}
