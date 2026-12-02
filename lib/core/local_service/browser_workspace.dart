import 'dart:convert';

import 'package:drift/drift.dart';

import 'browser_bridge.dart';
import 'business_service.dart';
import '../../features/orders/domain/order_lifecycle.dart';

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
          (key) => !{
            'view',
            'query',
            'offset',
            'limit',
            if (view == 'orders') 'status',
          }.contains(key),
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
    if (view == 'orders') {
      final status = data['status'];
      if (status != null && !OrderLifecycle.stages.any((s) => s.$1 == status)) {
        throw const BusinessFailure('invalid_query');
      }
      final escaped = query
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      final where =
          "o.deleted_at IS NULL AND (o.customer_id IS NULL OR c.deleted_at IS NULL) AND o.order_number LIKE ? ESCAPE '\\'${status == null ? '' : ' AND o.status_id=?'}";
      final parameters = <Variable>[
        Variable('%$escaped%'),
        if (status != null) Variable(status as String),
      ];
      final total = await business.database
          .customSelect(
            'SELECT COUNT(*) AS n FROM orders o LEFT JOIN customers c ON c.id=o.customer_id WHERE $where',
            variables: parameters,
          )
          .getSingle();
      final values = await business.database
          .customSelect(
            'SELECT o.id,o.order_number,s.name AS status,o.priority,o.order_date,o.delivery_date FROM orders o LEFT JOIN customers c ON c.id=o.customer_id LEFT JOIN order_statuses s ON s.id=o.status_id WHERE $where ORDER BY o.created_at DESC,o.id LIMIT ? OFFSET ?',
            variables: [...parameters, Variable(limit), Variable(offset)],
          )
          .get();
      rows = {
        'items': [
          for (final value in values)
            {
              for (final e in value.data.entries)
                e.key: e.key == 'id' ? e.value : _bounded(e.value),
            },
        ],
        'total': total.read<int>('n'),
        'nextOffset': offset + values.length < total.read<int>('n')
            ? offset + values.length
            : null,
      };
    } else if (view == 'files') {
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
            {
              for (final field in fields)
                field: field == 'id' ? item[field] : _bounded(item[field]),
            },
        ],
        'total': result['total'],
        'nextOffset': result['nextOffset'],
      };
    }
    return rows;
  }

  Object? _bounded(Object? value) {
    if (value is! String || utf8.encode(value).length <= 200) return value;
    final output = StringBuffer();
    var bytes = 0;
    for (final rune in value.runes) {
      final text = String.fromCharCode(rune), length = utf8.encode(text).length;
      if (bytes + length > 197) break;
      output.write(text);
      bytes += length;
    }
    return '$output…';
  }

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
