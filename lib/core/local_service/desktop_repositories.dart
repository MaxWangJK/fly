import '../../features/customers/data/drift_customer_repository.dart';
import '../../features/customers/domain/customer.dart';
import '../../features/tasks/data/drift_task_repository.dart';
import '../../features/tasks/domain/task.dart';
import 'model_codec.dart';
import 'service_client.dart';
import 'business_service.dart';
import '../../features/customers/domain/customer_name.dart';
import '../database/app_database.dart';

/// Ancillary legacy operations share the service-owned executor; primary writes
/// use the validated business API. No second native SQLite connection is opened.
final class DesktopCustomerRepository extends DriftCustomerRepository {
  DesktopCustomerRepository(this.database, this.client) : super(database);
  final AppDatabase database;
  final ServiceClient client;
  @override
  Stream<List<Customer>> watchCustomers(CustomerQuery query) => client
      .watchView(
        database,
        'customers',
        {
          'projection': query.projection.name,
          'categoryId': query.categoryId,
          'categoryTagId': query.categoryTagId,
          'search': query.search,
          'tagIds': query.tagIds.toList(),
          'sort': query.sort.name,
          'today': query.today?.toIso8601String(),
        },
        {
          'customers',
          'customer_categories',
          'customer_statuses',
          'customer_sources',
          'customer_tag_links',
          'tags',
          'customer_contacts',
          'customer_follow_ups',
        },
      )
      .map((rows) => rows.map(customerFromJson).toList());
  Future<T> _withDuplicateRule<T>(
    String name,
    Future<T> Function() action,
  ) async {
    try {
      return await action();
    } on BusinessFailure catch (error) {
      if (error.code == 'customer_name_exists') {
        // Keep the existing UI's duplicate-navigation behavior and error type.
        final values = await super
            .watchCustomers(
              const CustomerQuery(projection: CustomerProjection.all),
            )
            .first;
        // The caller compares the exact normalized name below.
        final match = values
            .where(
              (c) =>
                  normalizeCustomerName(c.name) == normalizeCustomerName(name),
            )
            .firstOrNull;
        if (match != null) throw DuplicateCustomerName(match);
      }
      rethrow;
    }
  }

  @override
  Future<Customer> createCustomer({
    required String name,
    String? categoryId,
    String country = '',
    String? statusId,
    String source = '',
  }) async {
    return _withDuplicateRule(
      name,
      () async => customerFromJson(
        await client.command('customers', {
          'name': name,
          'categoryId': categoryId,
          'country': country,
          'statusId': statusId,
          'source': source,
        }),
      ),
    );
  }

  @override
  Future<void> saveCustomer(Customer customer) async {
    await _withDuplicateRule(
      customer.name,
      () =>
          client.command('customers', customerJson(customer), id: customer.id),
    );
  }

  @override
  Stream<Customer?> watchCustomer(String customerId) => super
      .watchCustomer(customerId)
      .asyncMap(
        (value) async => value == null
            ? null
            : customerFromJson(
                await client.request(
                  'GET',
                  '/v1/customers/${Uri.encodeComponent(customerId)}',
                ),
              ),
      );
}

final class DesktopTaskRepository extends DriftTaskRepository {
  DesktopTaskRepository(this.database, this.client) : super(database);
  final AppDatabase database;
  final ServiceClient client;
  Stream<List<FlyTask>> _view(
    String view, [
    Map<String, Object?> options = const {},
  ]) => client
      .watchView(
        database,
        'tasks',
        {'view': view, ...options},
        {'tasks', 'task_lists', 'task_tags', 'tags'},
      )
      .map((rows) => rows.map(taskFromJson).toList());
  @override
  Stream<List<FlyTask>> watchAllTasks() => _view('all');
  @override
  Stream<List<FlyTask>> watchCompletedTasks() => _view('completed');
  @override
  Stream<List<FlyTask>> watchDeletedTasks() => _view('deleted');
  @override
  Stream<List<FlyTask>> watchInboxTasks() => _view('inbox');
  @override
  Stream<List<FlyTask>> watchTodayTasks(DateTime day) =>
      _view('today', {'date': day.toIso8601String()});
  @override
  Stream<List<FlyTask>> watchUpcomingTasks(DateTime from) =>
      _view('upcoming', {'date': from.toIso8601String()});
  @override
  Stream<List<FlyTask>> watchTasksForList(String listId) =>
      _view('list', {'listId': listId});
  @override
  Stream<List<FlyTask>> watchTasksForRange(DateTime start, DateTime end) =>
      _view('range', {
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
      });
  @override
  Future<FlyTask> createTask({
    required String title,
    String description = '',
    String listId = 'inbox',
    DateTime? dueDate,
    bool importance = false,
    bool urgency = false,
  }) async => taskFromJson(
    await client.command('tasks', {
      'title': title,
      'description': description,
      'listId': listId,
      'dueDate': dueDate?.toIso8601String(),
      'importance': importance,
      'urgency': urgency,
    }),
  );
  @override
  Future<void> saveTask(FlyTask task) async {
    await client.command('tasks', taskJson(task), id: task.id);
  }

  @override
  Stream<FlyTask?> watchTask(String id) => super
      .watchTask(id)
      .asyncMap(
        (value) async => value == null
            ? null
            : taskFromJson(
                await client.request(
                  'GET',
                  '/v1/tasks/${Uri.encodeComponent(id)}',
                ),
              ),
      );
}
