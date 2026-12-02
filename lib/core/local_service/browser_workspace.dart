import 'package:drift/drift.dart';

import 'browser_bridge.dart';
import 'business_service.dart';

/// Bounded browser projections from the existing Service executor. The browser
/// chooses a view, without passing SQL, table names or AI business tool names.
final class BrowserWorkspace {
  const BrowserWorkspace(this.business, this.bridge);
  final LocalBusinessService business;
  final BrowserBridge bridge;

  void checkScope(Object? view, String extension, String profile) {
    final scope = switch (view) {
      'customers' || 'followups' => 'customers.read',
      'tasks' || 'today' => 'tasks.read',
      'orders' => 'orders.read',
      'files' || 'desktop_files_open' => 'files.list',
      _ => throw const BusinessFailure('invalid_view'),
    };
    bridge.requireScope(extension, profile, scope);
  }

  Future<Map<String, Object?>> read(
    Map<String, dynamic> data,
    String extension,
    String profile,
  ) async {
    final view = data['view'];
    checkScope(view, extension, profile);
    final offset = data['offset'];
    final limit = data['limit'];
    if (data.keys.any(
          (key) => !{'view', 'query', 'offset', 'limit'}.contains(key),
        ) ||
        offset is! int ||
        offset < 0 ||
        offset > 100000 ||
        limit is! int ||
        limit < 1 ||
        limit > 20) {
      throw const BusinessFailure('invalid_page');
    }
    final query = LocalBusinessService.text(
      data['query'] ?? '',
      max: 120,
    ).trim();
    final Map<String, Object?> rows;
    if (view == 'files') {
      rows = await _files(query, offset, limit);
    } else {
      if (view == 'orders' && query.isNotEmpty) {
        throw const BusinessFailure('invalid_query');
      }
      final tool = switch (view) {
        'customers' || 'followups' => 'search_customers',
        'tasks' => 'search_tasks',
        'today' => 'get_today_tasks',
        'orders' => 'search_orders',
        _ => throw const BusinessFailure('invalid_view'),
      };
      final fields = switch (view) {
        'customers' || 'followups' => [
          'id',
          'name',
          'company_name',
          'country',
          'status',
          'next_follow_up_date',
        ],
        'tasks' || 'today' => ['id', 'title', 'status', 'priority', 'due_date'],
        _ => [
          'id',
          'order_number',
          'status',
          'priority',
          'order_date',
          'delivery_date',
        ],
      };
      final result = await business.readForAi(tool, {
        'limit': limit,
        'offset': offset,
        if (view == 'followups') ...{'due': true, 'sort': 'followup_asc'},
        if (query.isNotEmpty) 'query': query,
      }, DateTime.now());
      rows = {
        'items': [
          for (final item in (result['items'] as List).cast<Map>())
            {for (final field in fields) field: _bounded(item[field])},
        ],
        'total': result['total'],
        'nextOffset': result['nextOffset'],
      };
    }
    return rows;
  }

  Object? _bounded(Object? value) =>
      value is String && value.length > 250 ? value.substring(0, 250) : value;

  Future<Map<String, Object?>> _files(
    String query,
    int offset,
    int limit,
  ) async {
    final db = business.database;
    final files = db.attachments;
    final count = countAll();
    Expression<bool> matches() =>
        files.ownerType.equals('library') &
        files.deletedAt.isNull() &
        (query.isEmpty
            ? const Constant(true)
            : files.displayName.contains(query) |
                  (files.displayName.equals('') &
                      files.originalName.contains(query)));
    final countRow =
        await (db.selectOnly(files)
              ..addColumns([count])
              ..where(matches()))
            .getSingle();
    final total = countRow.read(count)!;
    final results =
        await (db.selectOnly(files)
              ..addColumns([
                files.id,
                files.displayName,
                files.originalName,
                files.mimeType,
                files.fileSize,
                files.updatedAt,
              ])
              ..where(matches())
              ..orderBy([
                OrderingTerm.desc(files.updatedAt),
                OrderingTerm.asc(files.id),
              ])
              ..limit(limit, offset: offset))
            .get();
    return {
      'items': [
        for (final row in results)
          {
            'id': row.read(files.id),
            'name': _bounded(
              row.read(files.displayName)!.isEmpty
                  ? row.read(files.originalName)
                  : row.read(files.displayName),
            ),
            'mime_type': _bounded(row.read(files.mimeType)),
            'file_size': row.read(files.fileSize),
            'updated_at': row.read(files.updatedAt)?.toIso8601String(),
          },
      ],
      'total': total,
      'nextOffset': offset + results.length < total
          ? offset + results.length
          : null,
    };
  }
}
