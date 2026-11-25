import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

import '../ai/ai_types.dart';
import '../ai/business/business_tools.dart';
import '../database/app_database.dart';

/// Service-owned, bounded read projections. SQL identifiers never come from
/// request parameters. Shares the existing authoritative executor.
class BusinessReadRepository {
  BusinessReadRepository(this.database);
  final AppDatabase database;

  Future<List<Json>> _rows(String sql, [List<Object> args = const []]) async =>
      (await database
              .customSelect(
                sql,
                variables: [
                  for (final a in args)
                    switch (a) {
                      int() => Variable<int>(a),
                      String() => Variable<String>(a),
                      _ => throw const AiFailure('INVALID_BUSINESS_QUERY'),
                    },
                ],
              )
              .get())
          .map((r) => Map<String, dynamic>.of(r.data))
          .toList();

  static int _seconds(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;
  static DateTime day(DateTime time) =>
      DateTime(time.year, time.month, time.day);
  static String dayKey(DateTime time) =>
      '${time.year.toString().padLeft(4, '0')}-${time.month.toString().padLeft(2, '0')}-${time.day.toString().padLeft(2, '0')}';
  static String fingerprint(Object value) =>
      sha256.convert(utf8.encode(jsonEncode(value))).toString();

  void _range(List<String> where, List<Object> args, Json p, String field) {
    if (p['from'] != null) {
      where.add('$field >= ?');
      args.add(_seconds(DateTime.parse(p['from'] as String)));
    }
    if (p['to'] != null) {
      final t = DateTime.parse(p['to'] as String);
      where.add('$field < ?');
      args.add(_seconds(DateTime(t.year, t.month, t.day + 1)));
    }
  }

  String _like(String value) =>
      '%${value.replaceAll('\\', '\\\\').replaceAll('%', '\\%').replaceAll('_', '\\_')}%';

  Future<Json> _page(
    String tool,
    String module,
    String sql,
    List<Object> args,
    Json p, {
    List<String> missing = const [],
    String? order,
  }) async {
    final total =
        (await _rows('SELECT COUNT(*) AS n FROM ($sql)', args)).single['n']
            as int;
    final offset = p['offset'] as int? ?? 0, limit = p['limit'] as int? ?? 20;
    final items = await _rows(
      '$sql ${order == null ? '' : 'ORDER BY $order'} LIMIT ? OFFSET ?',
      [...args, limit, offset],
    );
    return result(
      tool,
      module,
      items,
      total: total,
      offset: offset,
      missing: missing,
      criteria: p,
    );
  }

  Json result(
    String tool,
    String module,
    List<Json> items, {
    int? total,
    int offset = 0,
    List<String> missing = const [],
    Json criteria = const {},
  }) {
    // SQL projections exclude paths, credentials and deleted rows.
    final sources = <Json>[];
    for (final row in items) {
      sources.add({
        'module': row['source_module'] ?? module,
        'id': row['id']?.toString() ?? 'aggregate:${sources.length}',
        if (row['customer_id'] != null) 'customerId': row['customer_id'],
        if (row['product_id'] != null) 'productId': row['product_id'],
        'updatedAt': row['updated_at'],
        'version': row['version'] ?? row['revision'],
        'fingerprint': fingerprint(row),
        'aggregate': row['id'] == null,
      });
    }
    final count = total ?? items.length;
    return {
      'tool': tool,
      'toolVersion': 1,
      'module': module,
      'items': items,
      'total': count,
      'returned': items.length,
      'nextOffset': offset + items.length < count
          ? offset + items.length
          : null,
      'truncated': offset > 0 || offset + items.length < count,
      'missing': missing,
      'sources': sources,
      'criteria': criteria,
      'snapshotHash': fingerprint([items, count, missing, criteria]),
    };
  }

  static const _customerColumns =
      '''c.id,c.name,c.company_name,c.country,c.city,c.website,
    c.category_id,cc.name AS category,c.status_id,cs.name AS status,c.priority,
    c.next_follow_up_date,c.last_follow_up_at,c.created_at,c.updated_at,c.version''';
  static const _customerFrom = '''customers c
    LEFT JOIN customer_categories cc ON cc.id=c.category_id AND cc.deleted_at IS NULL
    LEFT JOIN customer_statuses cs ON cs.id=c.status_id AND cs.deleted_at IS NULL''';
  static const _taskColumns =
      '''t.id,t.title,t.description,t.status,t.priority,t.importance,t.urgency,
    t.list_id,l.name AS list_name,t.start_date,t.due_date,t.is_all_day,
    t.completed_at,t.created_at,t.updated_at,t.version''';
  static const _taskFrom =
      'tasks t LEFT JOIN task_lists l ON l.id=t.list_id AND l.deleted_at IS NULL';

  void _customerFilters(List<String> w, List<Object> a, Json p, DateTime now) {
    if (p['query'] != null) {
      w.add("(c.name LIKE ? ESCAPE '\\' OR c.company_name LIKE ? ESCAPE '\\')");
      a.addAll([_like(p['query'] as String), _like(p['query'] as String)]);
    }
    for (final entry in {
      'country': 'c.country',
      'status': 'cs.name',
      'category': 'cc.name',
      'priority': 'c.priority',
    }.entries) {
      if (p[entry.key] != null) {
        w.add('${entry.value}=?');
        a.add(p[entry.key] as String);
      }
    }
    if (p['tag'] != null) {
      w.add(
        '''EXISTS(SELECT 1 FROM customer_tag_links ctl JOIN tags tag ON tag.id=ctl.tag_id
        WHERE ctl.customer_id=c.id AND tag.deleted_at IS NULL AND tag.name=?)''',
      );
      a.add(p['tag'] as String);
    }
    if (p['due'] == true) {
      w.add('c.next_follow_up_date IS NOT NULL AND c.next_follow_up_date < ?');
      a.add(_seconds(DateTime(now.year, now.month, now.day + 1)));
    }
    _range(w, a, p, 'c.created_at');
  }

  void _taskFilters(List<String> w, List<Object> a, Json p) {
    for (final entry in {
      'id': 't.id',
      'status': 't.status',
      'priority': 't.priority',
      'listId': 't.list_id',
    }.entries) {
      if (p[entry.key] != null) {
        w.add('${entry.value}=?');
        a.add(p[entry.key] as String);
      }
    }
    if (p['query'] != null) {
      w.add("t.title LIKE ? ESCAPE '\\'");
      a.add(_like(p['query'] as String));
    }
    _range(w, a, p, switch (p['dateField']) {
      'created' => 't.created_at',
      'completed' => 't.completed_at',
      _ => 'COALESCE(t.due_date,t.start_date)',
    });
  }

  Future<Json> query(String name, Json input, DateTime now) async {
    final p = businessTool(name).validate(input);
    final w = <String>[], a = <Object>[];
    if (name == 'search_customers' ||
        name == 'get_customer_profile' ||
        name == 'get_inactive_customers' ||
        name == 'get_customer_statistics') {
      w.add('c.deleted_at IS NULL');
      _customerFilters(w, a, p, now);
      if (name == 'get_customer_profile') {
        w.add('c.id=?');
        a.add(p['id'] as String);
      }
      if (name == 'get_inactive_customers') {
        // Null time is unknown, never silently classified as inactive.
        w.add('c.last_follow_up_at IS NOT NULL AND c.last_follow_up_at < ?');
        a.add(
          _seconds(
            DateTime(
              now.year,
              now.month,
              now.day - (p['days'] as int? ?? 30) + 1,
            ),
          ),
        );
      }
      if (name == 'get_customer_statistics') {
        final count = await _rows(
          '''SELECT COUNT(*) AS total,
          COALESCE(SUM(CASE WHEN c.last_follow_up_at IS NULL THEN 1 ELSE 0 END),0) AS unknownLastContact,
          COALESCE(SUM(CASE WHEN c.last_follow_up_at IS NOT NULL AND c.last_follow_up_at < ? THEN 1 ELSE 0 END),0) AS inactive,
          COALESCE(SUM(CASE WHEN c.next_follow_up_date IS NOT NULL AND c.next_follow_up_date < ? THEN 1 ELSE 0 END),0) AS due
          FROM $_customerFrom WHERE ${w.join(' AND ')}''',
          [
            _seconds(
              DateTime(
                now.year,
                now.month,
                now.day - (p['days'] as int? ?? 30) + 1,
              ),
            ),
            _seconds(DateTime(now.year, now.month, now.day + 1)),
            ...a,
          ],
        );
        for (final column in ['country', 'status']) {
          final field = column == 'country' ? 'c.country' : 'cs.name';
          final groups = await _rows(
            'SELECT $field AS label,COUNT(*) AS count FROM $_customerFrom WHERE ${w.join(' AND ')} GROUP BY $field ORDER BY count DESC,label LIMIT 51',
            a,
          );
          count.single[column] = groups.take(50).toList();
          count.single['${column}Truncated'] = groups.length > 50;
        }
        final trend = await _rows(
          "SELECT strftime('%Y-%m',c.created_at,'unixepoch','localtime') AS month,COUNT(*) AS count FROM $_customerFrom WHERE ${w.join(' AND ')} GROUP BY month ORDER BY month DESC LIMIT 37",
          a,
        );
        count.single['monthlyNew'] = trend.take(36).toList();
        count.single['trendTruncated'] = trend.length > 36;
        count.single['newInRange'] = p['from'] != null || p['to'] != null
            ? count.single['total']
            : null;
        count.single['inactiveThresholdDays'] = p['days'] ?? 30;
        final stats = result(
          name,
          'customers',
          count,
          criteria: p,
          missing: ['NULL联系时间为unknown，不代表长期未联系；阶段取现有客户状态；无单独销售阶段或结构化采购意向'],
        );
        stats['truncated'] = [
          'countryTruncated',
          'statusTruncated',
          'trendTruncated',
        ].any((k) => count.single[k] == true);
        return stats;
      }
      final sql =
          'SELECT $_customerColumns FROM $_customerFrom WHERE ${w.join(' AND ')}';
      final r = await _page(
        name,
        'customers',
        sql,
        a,
        p,
        order: p['sort'] == 'followup_asc'
            ? 'c.last_follow_up_at,c.id'
            : 'c.created_at DESC,c.id',
        missing: ['客户任务没有外键关联；无独立报价/采购需求表；未授权的联系方式与备注不返回'],
      );
      if (name == 'get_inactive_customers') {
        for (final row in r['items'] as List<Json>) {
          final last = DateTime.fromMillisecondsSinceEpoch(
            (row['last_follow_up_at'] as int) * 1000,
          ).toLocal();
          row['daysSinceContact'] = _calendarDays(day(now), day(last));
        }
        r['unknownLastContact'] = (await _rows(
          'SELECT COUNT(*) AS n FROM customers WHERE deleted_at IS NULL AND last_follow_up_at IS NULL',
        )).single['n'];
        r['snapshotHash'] = fingerprint([
          r['items'],
          r['total'],
          r['unknownLastContact'],
          p,
        ]);
      }
      return r;
    }
    if (name == 'get_customer_contacts' ||
        name == 'get_customer_notes' ||
        name == 'get_customer_activity') {
      final id = p['id'] as String;
      if (name == 'get_customer_contacts') {
        return _page(
          name,
          'contacts',
          '''SELECT id,name,email,phone,whatsapp,facebook,linked_in,updated_at,version,id AS customer_id,'customers' AS source_module FROM customers WHERE id=? AND deleted_at IS NULL
          UNION ALL SELECT k.id,k.name,k.email,k.phone,k.whatsapp,k.facebook,k.linked_in,k.updated_at,k.version,k.customer_id,'contacts' AS source_module FROM customer_contacts k JOIN customers c ON c.id=k.customer_id WHERE k.customer_id=? AND k.deleted_at IS NULL AND c.deleted_at IS NULL''',
          [id, id],
          p,
        );
      }
      if (name == 'get_customer_notes') {
        return _page(
          name,
          'notes',
          '''SELECT id,notes AS content,updated_at,version,id AS customer_id,'customers' AS source_module FROM customers WHERE id=? AND deleted_at IS NULL AND TRIM(notes)<>''
          UNION ALL SELECT n.id,n.content,n.updated_at,n.version,n.customer_id,'notes' AS source_module FROM customer_notes n JOIN customers c ON c.id=n.customer_id WHERE n.customer_id=? AND n.deleted_at IS NULL AND c.deleted_at IS NULL''',
          [id, id],
          p,
        );
      }
      w.addAll([
        'f.deleted_at IS NULL',
        'c.deleted_at IS NULL',
        'f.customer_id=?',
      ]);
      a.add(id);
      _range(w, a, p, 'f.followed_up_at');
      return _page(
        name,
        'followups',
        '''SELECT f.id,f.customer_id,f.followed_up_at,f.channel,f.content,f.next_action,f.next_follow_up_date,f.updated_at,f.version
        FROM customer_follow_ups f JOIN customers c ON c.id=f.customer_id WHERE ${w.join(' AND ')}''',
        a,
        p,
        order: 'f.followed_up_at DESC,f.id',
        missing: ['此工具仅跟进记录；备注/订单分别查询，任务无客户外键，未保存订单状态变更历史'],
      );
    }
    if ([
      'search_tasks',
      'get_today_tasks',
      'get_overdue_tasks',
      'get_task_statistics',
      'get_work_schedule',
    ].contains(name)) {
      w.add('t.deleted_at IS NULL');
      _taskFilters(w, a, p);
      if (name == 'get_today_tasks') {
        w.add(
          't.status=? AND COALESCE(t.due_date,t.start_date)>=? AND COALESCE(t.due_date,t.start_date)<?',
        );
        a.addAll([
          'open',
          _seconds(day(now)),
          _seconds(DateTime(now.year, now.month, now.day + 1)),
        ]);
      }
      if (name == 'get_overdue_tasks') {
        w.add(
          't.status=? AND t.due_date IS NOT NULL AND (CASE WHEN t.is_all_day=1 THEN t.due_date<? ELSE t.due_date<? END)',
        );
        a.addAll(['open', _seconds(day(now)), _seconds(now)]);
      }
      if (name == 'get_task_statistics') {
        final r = await _rows(
          '''SELECT COUNT(*) AS total,
          COALESCE(SUM(t.status='completed'),0) AS completed,COALESCE(SUM(t.status='open'),0) AS open,
          COALESCE(SUM(t.status='open' AND t.due_date IS NOT NULL AND (CASE WHEN t.is_all_day=1 THEN t.due_date<? ELSE t.due_date<? END)),0) AS overdue
          FROM $_taskFrom WHERE ${w.join(' AND ')}''',
          [_seconds(day(now)), _seconds(now), ...a],
        );
        final total = r.single['total'] as int;
        r.single['completionRate'] = total == 0
            ? null
            : (r.single['completed'] as int) / total;
        r.single['denominator'] =
            '全部匹配且未删除任务（包含status筛选）；日期口径${p['dateField'] ?? 'due'}：due取到期日或开始日，created取创建日，completed取完成日';
        final groups = await _rows(
          'SELECT t.list_id,l.name,COUNT(*) AS count FROM $_taskFrom WHERE ${w.join(' AND ')} GROUP BY t.list_id ORDER BY count DESC,t.list_id LIMIT 51',
          a,
        );
        r.single['byList'] = groups.take(50).toList();
        r.single['listGroupsTruncated'] = groups.length > 50;
        return result(name, 'tasks', r, criteria: p)
          ..['truncated'] = groups.length > 50;
      }
      final r = await _page(
        name,
        'tasks',
        'SELECT $_taskColumns FROM $_taskFrom WHERE ${w.join(' AND ')}',
        a,
        p,
        order: 't.due_date,t.id',
      );
      if (name == 'get_overdue_tasks') {
        for (final row in r['items'] as List<Json>) {
          final due = DateTime.fromMillisecondsSinceEpoch(
            (row['due_date'] as int) * 1000,
          ).toLocal();
          row['overdueDays'] = _calendarDays(day(now), day(due));
        }
        r['snapshotHash'] = fingerprint([r['items'], r['total'], p]);
      }
      return r;
    }
    if ([
      'search_products',
      'get_product_details',
      'compare_products',
    ].contains(name)) {
      final kind = p['kind'] as String?;
      final master =
          "SELECT id,name,unit,note,NULL AS length_mm,NULL AS width_mm,NULL AS height_mm,NULL AS weight_grams,created_at,updated_at,'product' AS kind,'products' AS source_module FROM products WHERE deleted_at IS NULL";
      final cargo =
          "SELECT id,name,NULL AS unit,NULL AS note,length_mm,width_mm,height_mm,weight_grams,created_at,updated_at,'cargo' AS kind,'cargo' AS source_module FROM cargo_packages WHERE deleted_at IS NULL";
      final union = kind == 'product'
          ? master
          : kind == 'cargo'
          ? cargo
          : '$master UNION ALL $cargo';
      if (p['query'] != null) {
        w.add("name LIKE ? ESCAPE '\\'");
        a.add(_like(p['query'] as String));
      }
      if (p['id'] != null) {
        w.add(name == 'compare_products' ? 'id IN (?,?)' : 'id=?');
        a.add(p['id'] as String);
        if (name == 'compare_products') a.add(p['otherId'] as String);
      }
      return _page(
        name,
        'products',
        'SELECT * FROM ($union) ${w.isEmpty ? '' : 'WHERE ${w.join(' AND ')}'}',
        a,
        {...p, if (name == 'compare_products') 'limit': 2},
        order: 'name,id',
        missing: [
          '产品主档无规格/编号/材质/颜色/MOQ/认证/标准价格/包装字段；cargo尺寸重量属于装柜包装，无产品关联；装柜数量须另算，不能编造',
        ],
      );
    }
    if (name == 'get_product_assets') {
      return _page(
        name,
        'assets',
        '''SELECT a.id,a.owner_id AS product_id,a.display_name,a.original_name,a.mime_type,a.file_size,a.updated_at
        FROM attachments a JOIN products p ON p.id=a.owner_id WHERE a.owner_type='product' AND a.owner_id=? AND a.deleted_at IS NULL AND p.deleted_at IS NULL''',
        [p['id'] as String],
        p,
        missing: ['仅返回确有product外键语义的owner索引；不按同名文件猜关联，不读取或上传文件，无目录/视频内容访问'],
      );
    }
    if (name == 'get_product_prices') {
      w.addAll([
        'i.product_id=?',
        'p.deleted_at IS NULL',
        'i.deleted_at IS NULL',
        'o.deleted_at IS NULL',
        '(c.id IS NULL OR c.deleted_at IS NULL)',
      ]);
      a.add(p['id'] as String);
      _range(w, a, p, 'COALESCE(o.order_date,o.created_at)');
      return _page(
        name,
        'prices',
        '''SELECT i.id,i.product_id,i.order_id,i.unit_price AS unit_price_minor,i.unit,o.currency,i.updated_at
        FROM order_production_items i JOIN products p ON p.id=i.product_id JOIN orders o ON o.id=i.order_id LEFT JOIN customers c ON c.id=o.customer_id WHERE ${w.join(' AND ')}''',
        a,
        p,
        missing: ['这是历史订单行价格，不是产品标准报价；数量单位与币种必须保留，不返回工厂成本'],
      );
    }
    if (name == 'get_work_records') {
      w.add("t.deleted_at IS NULL AND t.status='completed'");
      _range(w, a, p, 't.completed_at');
      final taskSql =
          "SELECT t.id,t.title AS content,t.completed_at AS occurred_at,t.updated_at,'tasks' AS source_module FROM tasks t WHERE ${w.join(' AND ')}";
      final dw = <String>[], da = <Object>[];
      if (p['from'] != null) {
        dw.add('day_key>=?');
        da.add(p['from'] as String);
      }
      if (p['to'] != null) {
        dw.add('day_key<=?');
        da.add(p['to'] as String);
      }
      final dailySql =
          "SELECT day_key AS id,content,day_key AS occurred_at,updated_at,'daily_focus' AS source_module FROM dashboard_daily_focuses WHERE TRIM(content)<>'' ${dw.isEmpty ? '' : 'AND ${dw.join(' AND ')}'}";
      return _page(
        name,
        'records',
        '$taskSql UNION ALL $dailySql',
        [...a, ...da],
        p,
        order: 'updated_at DESC,id',
        missing: ['没有独立工时记录，不推算小时数；仅已完成任务和每日聚焦，不等于全部工作'],
      );
    }
    if (name == 'get_work_reviews') {
      if (p['from'] != null) {
        w.add('day_key>=?');
        a.add(p['from'] as String);
      }
      if (p['to'] != null) {
        w.add('day_key<=?');
        a.add(p['to'] as String);
      }
      return _page(
        name,
        'reviews',
        "SELECT day_key AS id,answers_json,updated_at,revision FROM daily_reviews ${w.isEmpty ? '' : 'WHERE ${w.join(' AND ')}'}",
        a,
        p,
        order: 'day_key DESC',
        missing: ['经典q1-q11与flight.v1引导答案原样保留；周复盘位于引导字段，无独立月复盘表'],
      );
    }
    if (name == 'get_work_statistics' || name == 'compare_work_periods') {
      final first = await _workCounts(p);
      if (name == 'compare_work_periods') {
        final other = businessTool('get_work_statistics')
            .validate({'from': p['otherFrom'], 'to': p['otherTo']});
        final second = await _workCounts(other);
        return result(
          name,
          'work_statistics',
          [
            {
              'current': first,
              'previous': second,
              'delta': {
                for (final k in first.keys)
                  if (first[k] is int && second[k] is int)
                    k: (first[k] as int) - (second[k] as int),
              },
            },
          ],
          criteria: p,
          missing: ['没有工时/成交率/KPI完成率，禁止推断；比较按各业务事件日期而非统一更新时间'],
        );
      }
      return result(
        name,
        'work_statistics',
        [first],
        criteria: p,
        missing: ['工时与数值销售目标不可用；工作记录只统计已完成任务和每日聚焦'],
      );
    }
    if (name == 'get_business_goals') {
      return _page(
        name,
        'goals',
        "SELECT id,focus_type,content,updated_at FROM dashboard_focuses WHERE focus_type IN ('mainMission','monthlyFocus','weeklyFocus') AND TRIM(content)<>''",
        [],
        p,
        missing: ['只有人工工作聚焦文本，没有结构化销售额目标和可计算完成率；不读取座右铭/任意设置'],
      );
    }
    if (name == 'search_orders') {
      w.add('o.deleted_at IS NULL AND (c.id IS NULL OR c.deleted_at IS NULL)');
      for (final entry in {
        'id': 'o.id',
        'customerId': 'o.customer_id',
        'status': 's.name',
      }.entries) {
        if (p[entry.key] != null) {
          w.add('${entry.value}=?');
          a.add(p[entry.key] as String);
        }
      }
      _range(w, a, p, 'COALESCE(o.order_date,o.created_at)');
      return _page(
        name,
        'orders',
        '''SELECT o.id,o.order_number,o.customer_id,s.name AS status,o.priority,o.order_date,o.delivery_date,o.updated_at,o.version
        FROM orders o LEFT JOIN customers c ON c.id=o.customer_id LEFT JOIN order_statuses s ON s.id=o.status_id WHERE ${w.join(' AND ')}''',
        a,
        p,
        order: 'o.created_at DESC,o.id',
        missing: ['未授权的客户名称、金额、成本、银行、付款附件与订单备注不返回'],
      );
    }
    if (name == 'get_sales_statistics') {
      w.add('o.deleted_at IS NULL AND (c.id IS NULL OR c.deleted_at IS NULL)');
      _range(w, a, p, 'COALESCE(o.order_date,o.created_at)');
      final sql =
          '''SELECT o.currency,s.name AS order_status,COUNT(*) AS order_count,SUM(o.sales_amount) AS order_amount_minor
        FROM orders o LEFT JOIN customers c ON c.id=o.customer_id LEFT JOIN order_statuses s ON s.id=o.status_id WHERE ${w.join(' AND ')} GROUP BY o.currency,s.name''';
      final r = await _page(
        name,
        'sales',
        sql,
        a,
        p,
        order: 'o.currency,s.name',
      );
      final pw = <String>[
            'p.deleted_at IS NULL',
            'o.deleted_at IS NULL',
            '(c.id IS NULL OR c.deleted_at IS NULL)',
          ],
          pa = <Object>[];
      _range(pw, pa, p, 'p.paid_at');
      final receipts = await _rows(
        '''SELECT p.currency,SUM(p.amount) AS received_minor,COUNT(*) AS receipt_count FROM order_payments p JOIN orders o ON o.id=p.order_id LEFT JOIN customers c ON c.id=o.customer_id WHERE ${pw.join(' AND ')} GROUP BY p.currency ORDER BY p.currency LIMIT 51''',
        pa,
      );
      r['receipts'] = receipts.take(50).toList();
      r['receiptsTruncated'] = receipts.length > 50;
      r['truncated'] = r['truncated'] == true || receipts.length > 50;
      r['missing'] = ['金额均为最小币种单位；按币种和状态分组，订单金额不等于成交或回款；无确认利润字段；不读取银行/成本/付款附件'];
      r['snapshotHash'] = fingerprint([
        r['items'],
        r['receipts'],
        r['total'],
        p,
      ]);
      return r;
    }
    throw const AiFailure('BUSINESS_TOOL_NOT_FOUND');
  }

  int _calendarDays(DateTime end, DateTime start) => DateTime.utc(
    end.year,
    end.month,
    end.day,
  ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;

  Future<Json> _workCounts(Json p) async {
    Future<int> count(String table, String field, String where) async {
      final w = <String>[where], a = <Object>[];
      _range(w, a, p, field);
      return (await _rows(
            'SELECT COUNT(*) AS n FROM $table WHERE ${w.join(' AND ')}',
            a,
          )).single['n']
          as int;
    }

    final completed = await count(
      'tasks',
      'completed_at',
      "deleted_at IS NULL AND status='completed'",
    );
    final created = await count('tasks', 'created_at', 'deleted_at IS NULL');
    final customers = await count(
      'customers',
      'created_at',
      'deleted_at IS NULL',
    );
    final followups = await count(
      'customer_follow_ups f JOIN customers c ON c.id=f.customer_id',
      'f.followed_up_at',
      'f.deleted_at IS NULL AND c.deleted_at IS NULL',
    );
    final w = <String>["TRIM(content)<>''"], a = <Object>[];
    if (p['from'] != null) {
      w.add('day_key>=?');
      a.add(p['from'] as String);
    }
    if (p['to'] != null) {
      w.add('day_key<=?');
      a.add(p['to'] as String);
    }
    final focus =
        (await _rows(
              'SELECT COUNT(*) AS n FROM dashboard_daily_focuses WHERE ${w.join(' AND ')}',
              a,
            )).single['n']
            as int;
    return {
      'createdTasks': created,
      'completedTasks': completed,
      'newCustomers': customers,
      'followups': followups,
      'dailyFocusRecords': focus,
      'workRecords': completed + focus,
      'recordedHours': null,
      'confirmedProfit': null,
    };
  }
}
