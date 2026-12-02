import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import 'existing_data.dart';
import 'model_codec.dart';
import 'business_read_repository.dart';
import '../../features/customers/domain/customer_name.dart';
import '../../features/orders/data/drift_order_repository.dart';
import '../../features/orders/domain/order_lifecycle.dart';

final class BusinessFailure implements Exception {
  const BusinessFailure(this.code, {this.status = 422});
  final String code;
  final int status;
  @override
  String toString() => code;
}

/// Shared rules for the native API and the desktop repository adapters.
final class LocalBusinessService {
  LocalBusinessService(this.database)
    : customers = DriftCustomerRepository(database),
      tasks = DriftTaskRepository(database),
      orders = DriftOrderRepository(database);
  final AppDatabase database;
  final DriftCustomerRepository customers;
  final DriftTaskRepository tasks;
  final DriftOrderRepository orders;

  Future<Map<String, Object?>?> order(String id) async {
    final row = await orders
        .watchOrder(text(id, max: 128, required: true))
        .first;
    if (row == null) return null;
    return {
      'id': row.id,
      'version': row.version,
      'deletedAt': row.deletedAt?.toIso8601String(),
      'orderNumber': row.orderNumber,
      'customerId': row.customerId,
      'statusId': row.statusId,
      'deliveryDate': row.deliveryDate?.toIso8601String(),
    };
  }

  /// Read-only business projections for AI; never the desktop SQL channel.
  Future<Map<String, dynamic>> readForAi(
    String tool,
    Map<String, dynamic> parameters,
    DateTime now,
  ) => BusinessReadRepository(database).query(tool, parameters, now);

  static String text(Object? value, {int max = 200, bool required = false}) {
    if (value is! String ||
        value.length > max ||
        value.contains('\u0000') ||
        (required && value.trim().isEmpty)) {
      throw const BusinessFailure('invalid_field');
    }
    return value;
  }

  static String? optionalId(Object? value) =>
      value == null ? null : text(value, max: 128, required: true);

  Future<Map<String, Object?>?> customer(String id) async {
    final value = await customers
        .watchCustomer(text(id, max: 128, required: true))
        .first;
    return value == null ? null : customerJson(value);
  }

  Future<Map<String, Object?>?> task(String id) async {
    final value = await tasks
        .watchTask(text(id, max: 128, required: true))
        .first;
    return value == null ? null : taskJson(value);
  }

  Future<Map<String, Object?>> query(
    String kind, {
    int offset = 0,
    int limit = 100,
  }) async {
    if (offset < 0 || limit < 1 || limit > 500) {
      throw const BusinessFailure('invalid_page');
    }
    final List<Map<String, Object?>> values;
    if (kind == 'customers') {
      values =
          (await customers
                  .watchCustomers(
                    const CustomerQuery(projection: CustomerProjection.all),
                  )
                  .first)
              .map(customerJson)
              .toList();
    } else if (kind == 'tasks') {
      values = (await tasks.watchAllTasks().first).map(taskJson).toList();
    } else {
      throw const BusinessFailure('not_found', status: 404);
    }
    final end = (offset + limit).clamp(0, values.length);
    return {
      'items': offset >= values.length
          ? <Object?>[]
          : values.sublist(offset, end),
      'nextOffset': end < values.length ? end : null,
    };
  }

  Future<Map<String, Object?>> command({
    required String commandId,
    required String operation,
    required Map<String, dynamic> body,
    String? id,
  }) async {
    if (!RegExp(
      r'^[a-fA-F0-9]{8}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{4}-[a-fA-F0-9]{12}$',
    ).hasMatch(commandId)) {
      throw const BusinessFailure('invalid_command_id');
    }
    Object? sorted(Object? value) => switch (value) {
      Map<String, dynamic>() => {
        for (final k in value.keys.toList()..sort()) k: sorted(value[k]),
      },
      List<dynamic>() => value.map(sorted).toList(),
      _ => value,
    };
    final hash = sha256
        .convert(utf8.encode(jsonEncode([operation, id, sorted(body)])))
        .toString();
    return database.transaction(() async {
      final previous = await database
          .customSelect(
            'SELECT request_hash,result_json FROM service_commands WHERE command_id=?',
            variables: [Variable(commandId)],
          )
          .getSingleOrNull();
      if (previous != null) {
        if (previous.read<String>('request_hash') != hash) {
          throw const BusinessFailure('idempotency_conflict', status: 409);
        }
        return (jsonDecode(previous.read<String>('result_json')) as Map)
            .cast<String, Object?>();
      }
      final Map<String, Object?> result;
      try {
        result = await _execute(operation, body, id);
      } on FormatException {
        throw const BusinessFailure('invalid_field');
      } on TypeError {
        throw const BusinessFailure('invalid_field');
      } on ArgumentError {
        throw const BusinessFailure('invalid_field');
      } on DuplicateCustomerName {
        throw const BusinessFailure('customer_name_exists', status: 409);
      } on StateError catch (error) {
        if (operation == 'order.create' && error.message.contains('订单号已存在')) {
          throw const BusinessFailure('order_number_exists', status: 409);
        }
        rethrow;
      }
      await database.customStatement(
        'INSERT INTO service_commands(command_id,request_hash,operation,result_json,created_at) VALUES(?,?,?,?,?)',
        [
          commandId,
          hash,
          operation,
          jsonEncode(result),
          DateTime.now().millisecondsSinceEpoch,
        ],
      );
      return result;
    });
  }

  Future<Map<String, Object?>> view(
    String kind,
    Map<String, dynamic> body,
  ) async {
    _keys(body, {
      'projection',
      'categoryId',
      'categoryTagId',
      'search',
      'tagIds',
      'sort',
      'today',
      'view',
      'date',
      'start',
      'end',
      'listId',
      'offset',
      'limit',
    });
    final offset = body['offset'] ?? 0, limit = body['limit'] ?? 500;
    if (offset is! int ||
        limit is! int ||
        offset < 0 ||
        limit < 1 ||
        limit > 500) {
      throw const BusinessFailure('invalid_page');
    }
    DateTime date(Object? value) => DateTime.parse(text(value));
    final List<Map<String, Object?>> rows;
    if (kind == 'customers') {
      final tags = body['tagIds'] ?? <String>[];
      if (tags is! List || tags.length > 50) {
        throw const BusinessFailure('invalid_field');
      }
      final values = await customers
          .watchCustomers(
            CustomerQuery(
              projection: CustomerProjection.values.byName(
                text(body['projection'] ?? 'all'),
              ),
              categoryId: optionalId(body['categoryId']),
              categoryTagId: optionalId(body['categoryTagId']),
              search: text(body['search'] ?? '', max: 500),
              tagIds: tags
                  .map((id) => text(id, max: 128, required: true))
                  .toSet(),
              sort: CustomerSort.values.byName(
                text(body['sort'] ?? 'todayDefault'),
              ),
              today: body['today'] == null ? null : date(body['today']),
            ),
          )
          .first;
      rows = values.map(customerJson).toList();
    } else if (kind == 'tasks') {
      final stream = switch (body['view'] ?? 'all') {
        'all' => tasks.watchAllTasks(),
        'completed' => tasks.watchCompletedTasks(),
        'deleted' => tasks.watchDeletedTasks(),
        'inbox' => tasks.watchInboxTasks(),
        'today' => tasks.watchTodayTasks(date(body['date'])),
        'upcoming' => tasks.watchUpcomingTasks(date(body['date'])),
        'list' => tasks.watchTasksForList(
          text(body['listId'], max: 128, required: true),
        ),
        'range' => tasks.watchTasksForRange(
          date(body['start']),
          date(body['end']),
        ),
        _ => throw const BusinessFailure('invalid_view'),
      };
      rows = (await stream.first).map(taskJson).toList();
    } else {
      throw const BusinessFailure('not_found', status: 404);
    }
    final end = (offset + limit).clamp(0, rows.length);
    return {
      'items': offset >= rows.length ? <Object?>[] : rows.sublist(offset, end),
      'nextOffset': end < rows.length ? end : null,
    };
  }

  Future<Map<String, Object?>> _execute(
    String operation,
    Map<String, dynamic> body,
    String? id,
  ) async {
    if (operation == 'order.create') {
      _keys(body, {'customerId', 'customerVersion', 'orderNumber', 'statusId'});
      final customerId = text(body['customerId'], max: 128, required: true);
      final customer = await this.customer(customerId);
      if (customer == null ||
          customer['deletedAt'] != null ||
          customer['version'] != body['customerVersion']) {
        throw const BusinessFailure('version_conflict');
      }
      final status = optionalId(body['statusId']) ?? OrderLifecycle.pending;
      if (!OrderLifecycle.stages.any((s) => s.$1 == status)) {
        throw const BusinessFailure('status_not_found');
      }
      final row = await orders.createOrder(
        customerId: customerId,
        orderNumber: text(body['orderNumber'], max: 120, required: true),
        statusId: status,
      );
      return (await order(row.id))!;
    }
    if (operation == 'order.patch') {
      _keys(body, {'expectedVersion', 'patch'});
      final current = id == null ? null : await orders.watchOrder(id).first;
      if (current == null || current.deletedAt != null) {
        throw const BusinessFailure('not_found');
      }
      if (current.version != body['expectedVersion']) {
        throw const BusinessFailure('version_conflict');
      }
      if (current.customerId != null) {
        final parent = await customer(current.customerId!);
        if (parent == null || parent['deletedAt'] != null) {
          throw const BusinessFailure('not_found');
        }
      }
      final patch = body['patch'];
      if (patch is! Map<String, dynamic> || patch.isEmpty) {
        throw const BusinessFailure('invalid_field');
      }
      _keys(patch, {'statusId', 'deliveryDate'});
      final status = patch.containsKey('statusId')
          ? text(patch['statusId'], max: 128)
          : current.statusId;
      if (!OrderLifecycle.stages.any((s) => s.$1 == status)) {
        throw const BusinessFailure('status_not_found');
      }
      final due = patch.containsKey('deliveryDate')
          ? patch['deliveryDate']
          : current.deliveryDate?.toIso8601String();
      if (due != null && DateTime.tryParse(text(due, max: 40)) == null) {
        throw const BusinessFailure('invalid_date');
      }
      await orders.saveOrder(
        current.copyWith(
          statusId: status,
          deliveryDate: due == null ? null : DateTime.parse(due as String),
        ),
      );
      return (await order(id!))!;
    }
    if (operation == 'customer.patch' || operation == 'task.patch') {
      _keys(body, {'expectedVersion', 'patch'});
      final raw = body['patch'];
      if (raw is! Map<String, dynamic> ||
          raw.isEmpty ||
          body['expectedVersion'] is! int) {
        throw const BusinessFailure('invalid_field');
      }
      final customer = operation == 'customer.patch';
      final current = id == null
          ? null
          : customer
          ? await this.customer(id)
          : await task(id);
      if (current == null || current['deletedAt'] != null) {
        throw const BusinessFailure('not_found', status: 404);
      }
      if (body['expectedVersion'] != current['version']) {
        throw const BusinessFailure('version_conflict', status: 409);
      }
      _keys(
        raw,
        customer
            ? {
                'name',
                'companyName',
                'country',
                'website',
                'categoryId',
                'statusId',
                'nextAction',
                'nextFollowUpDate',
              }
            : {
                'title',
                'description',
                'listId',
                'dueDate',
                'importance',
                'urgency',
                'completed',
              },
      );
      for (final field in raw.entries) {
        if ({'importance', 'urgency', 'completed'}.contains(field.key)) {
          if (field.value is! bool) {
            throw const BusinessFailure('invalid_field');
          }
        } else if ({'categoryId', 'statusId'}.contains(field.key)) {
          optionalId(field.value);
        } else if ({'dueDate', 'nextFollowUpDate'}.contains(field.key)) {
          if (field.value != null &&
              DateTime.tryParse(text(field.value, max: 40)) == null) {
            throw const BusinessFailure('invalid_date');
          }
        } else {
          text(
            field.value,
            max: field.key == 'description' ? 4000 : 500,
            required: {'name', 'title', 'listId'}.contains(field.key),
          );
        }
      }
      final merged = <String, dynamic>{...current, ...raw}..remove('completed');
      if (raw.keys.any((key) => key != 'completed')) {
        await _execute(
          customer ? 'customer.update' : 'task.update',
          merged,
          id,
        );
      }
      if (!customer && raw.containsKey('completed')) {
        await tasks.setCompleted(id!, completed: raw['completed'] as bool);
      }
      return (customer ? await this.customer(id!) : await task(id!))!;
    }
    if (operation == 'customer.quick') {
      _keys(body, {
        'expectedVersion',
        'note',
        'communication',
        'schedule',
        'task',
      });
      final current = id == null ? null : await customers.readCustomer(id);
      if (current == null || current.deletedAt != null) {
        throw const BusinessFailure('customer_not_found', status: 404);
      }
      if (body['expectedVersion'] != current.version) {
        throw const BusinessFailure('version_conflict', status: 409);
      }
      final result = <String, Object?>{'customerId': current.id};
      if (body['note'] != null) {
        final note = await customers.addNote(
          current.id,
          content: text(body['note'], max: 16000, required: true),
        );
        result['noteId'] = note.id;
      }
      if (body['communication'] != null) {
        final content = text(body['communication'], max: 4000, required: true);
        final record = await customers.addFollowUp(
          current.id,
          channel: 'browser',
          content: content,
        );
        result['followUpId'] = record.id;
      }
      if (body['schedule'] != null) {
        final schedule = (body['schedule'] as Map).cast<String, dynamic>();
        _keys(schedule, {'date', 'nextAction'});
        final date = DateTime.tryParse(text(schedule['date'], required: true));
        if (date == null) throw const BusinessFailure('invalid_date');
        final latest = (await customers.readCustomer(current.id))!;
        await customers.saveCustomer(
          latest.copyWith(
            nextFollowUpDate: date,
            nextAction:
                text(schedule['nextAction'] ?? '', max: 500).trim().isEmpty
                ? latest.nextAction
                : text(schedule['nextAction'], max: 500),
          ),
        );
        result['scheduledDate'] = date.toIso8601String();
      } else {
        // Notes/follow-up are child rows; still advance the parent version so a
        // second stale browser preview cannot silently repeat the operation.
        await customers.saveCustomer(
          (await customers.readCustomer(current.id))!,
        );
      }
      if (body['task'] != null) {
        final task = (body['task'] as Map).cast<String, dynamic>();
        _keys(task, {
          'title',
          'description',
          'dueDate',
          'importance',
          'urgency',
        });
        final created = await _execute('task.create', {
          ...task,
          'description':
              '${text(task['description'] ?? '', max: 4000)}\n[Fly customer: ${current.id}]',
        }, null);
        result['taskId'] = created['id'];
      }
      if (result.length == 1) throw const BusinessFailure('empty_action');
      result['customerVersion'] = (await customers.readCustomer(current.id))!
          .version;
      return result;
    }
    if (operation == 'customer.capture') {
      _keys(body, {
        'name',
        'companyName',
        'country',
        'website',
        'email',
        'phone',
        'categoryId',
        'statusId',
        'source',
        'note',
      });
      final created = await _execute('customer.create', {
        for (final key in [
          'name',
          'country',
          'categoryId',
          'statusId',
          'source',
        ])
          key: body[key],
      }, null);
      final customer = (await customers.readCustomer(created['id'] as String))!;
      await customers.saveCustomer(
        customer.copyWith(
          companyName: text(body['companyName'] ?? '', max: 200),
          website: text(body['website'] ?? '', max: 500),
          email: text(body['email'] ?? '', max: 250),
          phone: text(body['phone'] ?? '', max: 100),
        ),
      );
      final note = body['note'] == null
          ? null
          : await customers.addNote(
              customer.id,
              content: text(body['note'], max: 6000, required: true),
            );
      return {
        'customerId': customer.id,
        if (note != null) 'noteId': note.id,
        'customerVersion': (await customers.readCustomer(customer.id))!.version,
      };
    }
    if (operation == 'customer.create') {
      _keys(body, {'name', 'country', 'categoryId', 'statusId', 'source'});
      final category = optionalId(body['categoryId']);
      final status = optionalId(body['statusId']);
      await _references(category, status);
      final result = await customers.createCustomer(
        name: text(body['name'], required: true),
        country: text(body['country'] ?? ''),
        categoryId: category,
        statusId: status,
        source: text(body['source'] ?? ''),
      );
      return customerJson((await customers.readCustomer(result.id))!);
    }
    if (operation == 'task.create') {
      _keys(body, {
        'title',
        'description',
        'listId',
        'dueDate',
        'importance',
        'urgency',
      });
      final list = text(body['listId'] ?? 'inbox', max: 128, required: true);
      if (await (database.select(database.taskLists)
                ..where((r) => r.id.equals(list) & r.deletedAt.isNull()))
              .getSingleOrNull() ==
          null) {
        throw const BusinessFailure('list_not_found');
      }
      if ((body['importance'] != null && body['importance'] is! bool) ||
          (body['urgency'] != null && body['urgency'] is! bool)) {
        throw const BusinessFailure('invalid_field');
      }
      final due = body['dueDate'] == null
          ? null
          : DateTime.tryParse(text(body['dueDate']));
      if (body['dueDate'] != null && due == null) {
        throw const BusinessFailure('invalid_date');
      }
      final created = await tasks.createTask(
        title: text(body['title'], required: true),
        description: text(body['description'] ?? '', max: 100000),
        listId: list,
        dueDate: due,
        importance: body['importance'] == true,
        urgency: body['urgency'] == true,
      );
      return taskJson((await tasks.readTask(created.id))!);
    }
    if (operation == 'customer.update') {
      final current = id == null ? null : await customers.readCustomer(id);
      if (current == null) {
        throw const BusinessFailure('not_found', status: 404);
      }
      _keys(body, customerJson(current).keys.toSet());
      final value = customerFromJson(body);
      if (value.id != id || value.version != current.version) {
        throw const BusinessFailure('version_conflict', status: 409);
      }
      text(value.name, required: true);
      if (value.createdAt != current.createdAt ||
          value.deletedAt != current.deletedAt) {
        throw const BusinessFailure('protected_field');
      }
      await _references(
        value.categoryId == current.categoryId ? null : value.categoryId,
        value.statusId == current.statusId ? null : value.statusId,
      );
      await customers.saveCustomer(value);
      return customerJson((await customers.readCustomer(id!))!);
    }
    if (operation == 'task.update') {
      final current = id == null ? null : await tasks.readTask(id);
      if (current == null) {
        throw const BusinessFailure('not_found', status: 404);
      }
      _keys(body, taskJson(current).keys.toSet());
      final value = taskFromJson(body);
      if (value.id != id || value.version != current.version) {
        throw const BusinessFailure('version_conflict', status: 409);
      }
      text(value.title, required: true);
      if (value.createdAt != current.createdAt ||
          value.deletedAt != current.deletedAt) {
        throw const BusinessFailure('protected_field');
      }
      if (await (database.select(
                database.taskLists,
              )..where((r) => r.id.equals(value.listId) & r.deletedAt.isNull()))
              .getSingleOrNull() ==
          null) {
        throw const BusinessFailure('list_not_found');
      }
      await tasks.saveTask(value);
      return taskJson((await tasks.readTask(id!))!);
    }
    throw const BusinessFailure('not_found', status: 404);
  }

  Future<void> _references(String? category, String? status) async {
    if (category != null &&
        await (database.select(database.customerCategories)
                  ..where((r) => r.id.equals(category) & r.isActive))
                .getSingleOrNull() ==
            null) {
      throw const BusinessFailure('category_not_found');
    }
    if (status != null &&
        await (database.select(database.customerStatuses)
                  ..where((r) => r.id.equals(status) & r.isActive))
                .getSingleOrNull() ==
            null) {
      throw const BusinessFailure('status_not_found');
    }
  }

  void _keys(Map<String, dynamic> body, Set<String> allowed) {
    if (body.keys.any((key) => !allowed.contains(key))) {
      throw const BusinessFailure('unknown_field');
    }
  }
}
