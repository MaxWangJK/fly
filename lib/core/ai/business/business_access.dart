import 'dart:async';
import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../local_service/business_read_repository.dart';
import '../../local_service/business_service.dart';
import '../ai_repository.dart';
import '../ai_types.dart';
import 'business_tools.dart';

/// Local permission state and short lived, immutable context previews. These
/// methods are reachable only through the authenticated desktop AI API.
class BusinessAccess {
  BusinessAccess(this.repository)
    : service = LocalBusinessService(repository.database);
  final AiRepository repository;
  final LocalBusinessService service;
  final _previews = <String, _Preview>{};
  final _queries = <String, AiCancellation>{};
  int get activeQueries => _queries.length;
  static const version = 'fly-business-context-v1';
  static const maxCalls = 4, maxBytes = 24000;

  Future<void> initialize() async {
    final value = await settings();
    if (value['workspaceId'] == null || value['localUserId'] == null) {
      value['workspaceId'] ??= const Uuid().v4();
      value['localUserId'] ??= const Uuid().v4();
      await repository.execute(
        "INSERT INTO ai_settings(id,json) VALUES('business.v1',?) ON CONFLICT(id) DO UPDATE SET json=excluded.json",
        [jsonEncode(value)],
      );
    }
  }

  Future<Json> settings() async {
    final row = await repository.one(
      "SELECT json FROM ai_settings WHERE id='business.v1'",
    );
    return row == null
        ? {
            'grants': <String, dynamic>{},
            'templates': <String, dynamic>{},
            'retainContext': true,
          }
        : jsonDecode(row['json'] as String) as Json;
  }

  static String target(AiProviderConfig c) =>
      BusinessReadRepository.fingerprint([c.id, c.baseUrl]);
  Future<Json> configuration() async => {
    ...await settings(),
    'permissions': businessPermissions,
    'tools': businessTools.map((t) => t.schema).toList(),
    'templateDefaults': businessAnalysisTemplates,
    'version': version,
    'limits': {
      'calls': maxCalls,
      'recordsPerTool': 50,
      'contextBytes': maxBytes,
      'timeoutMsPerTool': 3000,
    },
  };

  Future<Json> configure(Json body, List<AiProviderConfig> configs) async {
    if (body.keys.any(
      (k) => !{
        'provider',
        'baseUrl',
        'permissions',
        'templates',
        'retainContext',
      }.contains(k),
    )) {
      throw const AiFailure('INVALID_BUSINESS_QUERY');
    }
    final value = await settings();
    if (body.containsKey('permissions')) {
      final config = _config(body, configs);
      if (body['permissions'] is! List ||
          (body['permissions'] as List).any(
            (p) => !businessPermissions.containsKey(p),
          )) {
        throw const AiFailure('INVALID_BUSINESS_QUERY');
      }
      final grants = Map<String, dynamic>.of(value['grants'] as Json? ?? {});
      grants[target(config)] = {
        'provider': config.id,
        'baseUrl': config.baseUrl,
        'permissions': (body['permissions'] as List).toSet().toList()
          ..sort((a, b) => a.toString().compareTo(b.toString())),
        'revision': const Uuid().v4(),
      };
      value['grants'] = grants;
    }
    if (body.containsKey('templates')) {
      if (body['templates'] is! Map) {
        throw const AiFailure('INVALID_BUSINESS_QUERY');
      }
      final t = (body['templates'] as Map).cast<String, dynamic>();
      if (t.entries.any(
        (e) =>
            !businessAnalysisTemplates.containsKey(e.key) ||
            e.value is! String ||
            (e.value as String).length > 8000,
      )) {
        throw const AiFailure('INVALID_BUSINESS_QUERY');
      }
      value['templates'] = t;
      value['templateRevision'] = const Uuid().v4();
    }
    if (body.containsKey('retainContext')) {
      if (body['retainContext'] is! bool) {
        throw const AiFailure('INVALID_BUSINESS_QUERY');
      }
      value['retainContext'] = body['retainContext'];
    }
    await repository.execute(
      "INSERT INTO ai_settings(id,json) VALUES('business.v1',?) ON CONFLICT(id) DO UPDATE SET json=excluded.json",
      [jsonEncode(value)],
    );
    _previews.clear();
    return configuration();
  }

  AiProviderConfig _config(Json body, List<AiProviderConfig> configs) {
    if (body['provider'] == 'local' && body['baseUrl'] == 'local') {
      return const AiProviderConfig(
        id: 'local',
        baseUrl: 'local',
        enabled: true,
      );
    }
    return configs.firstWhere(
      (c) => c.id == body['provider'] && c.baseUrl == body['baseUrl'],
      orElse: () => throw const AiFailure('BUSINESS_TARGET_NOT_AUTHORIZED'),
    );
  }

  Set<String> allowed(Json state, AiProviderConfig c) =>
      (((state['grants'] as Map?)?[target(c)] as Map?)?['permissions']
                  as List? ??
              [])
          .cast<String>()
          .toSet();
  void check(Json state, AiProviderConfig c, Iterable<String> permissions) {
    if (!permissions.every(allowed(state, c).contains)) {
      throw const AiFailure('BUSINESS_PERMISSION_DENIED');
    }
  }

  Future<Json> prepare(Json body, List<AiProviderConfig> configs) async {
    if (body.keys.any(
      (k) => !{
        'queryId',
        'provider',
        'baseUrl',
        'question',
        'calls',
        'template',
        'contextBytes',
        'object',
        'excludedSources',
      }.contains(k),
    )) {
      throw const AiFailure('INVALID_BUSINESS_QUERY');
    }
    final config = _config(body, configs), state = await settings();
    final question = body['question'];
    if (question is! String ||
        question.trim().isEmpty ||
        question.length > 8000) {
      throw const AiFailure('INVALID_BUSINESS_QUERY');
    }
    final template = body['template'] as String? ?? 'customer';
    if (!businessAnalysisTemplates.containsKey(template)) {
      throw const AiFailure('INVALID_BUSINESS_QUERY');
    }
    final now = DateTime.now();
    final intent = resolveBusinessIntent(
      question,
      now,
      object: body['object'] as Json?,
    );
    final raw = body['calls'] ?? intent['calls'];
    if (raw is! List || raw.isEmpty) {
      return {
        'needsScope': true,
        'intent': intent,
        'message': '请选择具体工具、对象或日期范围；没有执行查询或调用模型。',
      };
    }
    if (raw.length > maxCalls || _queries.length >= 2) {
      throw const AiFailure('BUSINESS_QUERY_LIMIT');
    }
    final calls = <Json>[], seen = <String>{}, permissions = <String>{};
    for (final item in raw) {
      if (item is! Map ||
          item.keys.any((k) => !{'tool', 'parameters'}.contains(k)) ||
          item['tool'] is! String ||
          item['parameters'] is! Map) {
        throw const AiFailure('INVALID_BUSINESS_QUERY');
      }
      final tool = businessTool(item['tool'] as String);
      final parameters = tool.validate(
        (item['parameters'] as Map).cast<String, dynamic>(),
      );
      final call = <String, dynamic>{
        'tool': tool.name,
        'parameters': parameters,
      };
      check(state, config, tool.permissions);
      permissions.addAll(tool.permissions);
      if (seen.add(jsonEncode(call))) calls.add(call);
    }
    final budget = body['contextBytes'] ?? maxBytes;
    if (budget is! int || budget < 1000 || budget > maxBytes) {
      throw const AiFailure('INVALID_BUSINESS_QUERY');
    }
    final id = body['queryId'] as String? ?? const Uuid().v4();
    if (!RegExp(r'^[a-f0-9-]{36}$').hasMatch(id) || _queries.containsKey(id)) {
      throw const AiFailure('INVALID_BUSINESS_QUERY');
    }
    final cancel = AiCancellation();
    _queries[id] = cancel;
    final results = <Json>[];
    final watch = Stopwatch()..start();
    try {
      await repository.database.transaction(() async {
        for (final call in calls) {
          cancel.check();
          final result = await service
              .readForAi(
                call['tool'] as String,
                call['parameters'] as Json,
                now,
              )
              .timeout(
                const Duration(seconds: 3),
                onTimeout: () =>
                    throw const AiFailure('BUSINESS_QUERY_TIMEOUT'),
              );
          cancel.check();
          results.add(result);
          if (watch.elapsedMilliseconds > 10000) {
            throw const AiFailure('BUSINESS_QUERY_TIMEOUT');
          }
        }
      });
      cancel.check();
      // Read-side revocation during asynchronous queries is checked again.
      final current = await settings();
      check(current, config, permissions);
      if (jsonEncode(current) != jsonEncode(state)) {
        throw const AiFailure('BUSINESS_CONTEXT_STALE');
      }
      final excluded = body['excludedSources'] ?? <dynamic>[];
      if (excluded is! List ||
          excluded.length > 200 ||
          excluded.any(
            (e) =>
                e is! Map ||
                e.keys.any((k) => !{'module', 'id'}.contains(k)) ||
                e['module'] is! String ||
                e['id'] is! String ||
                (e['module'] as String).length > 40 ||
                (e['id'] as String).length > 128,
          )) {
        throw const AiFailure('INVALID_BUSINESS_QUERY');
      }
      final excludedKeys = {
        for (final e in excluded) '${e['module']}:${e['id']}',
      };
      final selected = <Json>[];
      for (final r in results) {
        final rows = (r['items'] as List).cast<Json>(),
            sources = (r['sources'] as List).cast<Json>();
        final kept = <Json>[], used = <Json>[];
        for (var i = 0; i < rows.length; i++) {
          if (!excludedKeys.contains(
            '${sources[i]['module']}:${sources[i]['id']}',
          )) {
            kept.add(rows[i]);
            used.add(sources[i]);
          }
        }
        selected.add({
          ...r,
          'items': kept,
          'sources': used,
          'returned': kept.length,
          'excludedRecords': rows.length - kept.length,
          'truncated': r['truncated'] == true || kept.length != rows.length,
        });
      }
      final optimized = optimizeBusinessContext(selected, budget);
      _previews.removeWhere(
        (_, p) => now.difference(p.created) > const Duration(minutes: 5),
      );
      while (_previews.length >= 16) {
        _previews.remove(_previews.keys.first);
      }
      final preview = _Preview(
        id: id,
        config: config,
        question: question,
        calls: calls,
        // Cache only bounded context and hashes, not discarded large records.
        results: results
            .map((r) => <String, dynamic>{'snapshotHash': r['snapshotHash']})
            .toList(),
        context: optimized,
        state: state,
        permissions: permissions,
        created: now,
        template: template,
        excludedSources: excluded.cast<Json>(),
        elapsed: watch.elapsedMilliseconds,
      );
      _previews[id] = preview;
      return preview.publicJson();
    } finally {
      _queries.remove(id);
    }
  }

  void cancel(String id) {
    _queries[id]?.cancel();
    _previews.remove(id);
  }

  /// Service-owned preview lookup, retaining the user's exact record exclusions.
  Json reframePreparedContext(String id, Json context) {
    final p = _previews[id];
    if (p == null || utf8.encode(jsonEncode(context)).length > maxBytes) {
      throw const AiFailure('BUSINESS_CONTEXT_EXPIRED');
    }
    // Only trusted in-process orchestration calls this method, never JSON API
    // input. The original query hashes/exclusions still govern authorization.
    _previews[id] = _Preview(
      id: p.id,
      config: p.config,
      question: p.question,
      calls: p.calls,
      results: p.results,
      context: context,
      state: p.state,
      permissions: p.permissions,
      created: p.created,
      template: p.template,
      excludedSources: p.excludedSources,
      elapsed: p.elapsed,
    );
    return _previews[id]!.publicJson();
  }

  Json inspectPreview(String id) {
    final p = _previews[id];
    if (p == null ||
        DateTime.now().difference(p.created) > const Duration(minutes: 5)) {
      throw const AiFailure('BUSINESS_CONTEXT_EXPIRED');
    }
    return p.publicJson();
  }

  void close() {
    for (final c in _queries.values) {
      c.cancel();
    }
    _previews.clear();
  }

  /// Called before a paid job is persisted and again immediately before send.
  Future<Json> authorize(
    String id,
    AiProviderConfig config,
    String question,
  ) async {
    final p = _previews[id];
    if (p == null ||
        DateTime.now().difference(p.created) > const Duration(minutes: 5)) {
      throw const AiFailure('BUSINESS_CONTEXT_EXPIRED');
    }
    if (target(p.config) != target(config) ||
        p.question != question ||
        config.id == 'local') {
      throw const AiFailure('BUSINESS_TARGET_NOT_AUTHORIZED');
    }
    final state = await settings();
    check(state, config, p.permissions);
    if (jsonEncode(state) != jsonEncode(p.state)) {
      throw const AiFailure('BUSINESS_CONTEXT_STALE');
    }
    final current = await _queryHashes(p.calls, p.created);
    if (jsonEncode(current) !=
        jsonEncode(p.results.map((r) => r['snapshotHash']).toList())) {
      throw const AiFailure('BUSINESS_CONTEXT_STALE');
    }
    return p.metadata();
  }

  Future<List<dynamic>> _queryHashes(List<Json> calls, DateTime asOf) =>
      repository.database.transaction(() async {
        final hashes = <dynamic>[];
        for (final c in calls) {
          hashes.add(
            (await service
                .readForAi(c['tool'] as String, c['parameters'] as Json, asOf)
                .timeout(
                  const Duration(seconds: 3),
                  onTimeout: () =>
                      throw const AiFailure('BUSINESS_QUERY_TIMEOUT'),
                ))['snapshotHash'],
          );
        }
        return hashes;
      });

  Future<bool> reusable(Json meta, AiProviderConfig config) async {
    try {
      if (meta['provider'] != config.id || meta['baseUrl'] != config.baseUrl) {
        return false;
      }
      final currentSettings = await settings();
      if ((currentSettings['templateRevision'] ?? 'builtin-v1') !=
          meta['templateRevision']) {
        return false;
      }
      check(
        currentSettings,
        config,
        (meta['permissions'] as List).cast<String>(),
      );
      final hashes = await _queryHashes(
        (meta['calls'] as List).cast<Json>(),
        DateTime.parse(meta['asOf'] as String),
      );
      return jsonEncode(hashes) == jsonEncode(meta['queryHashes']);
    } on Object {
      return false;
    }
  }

  Future<Json> annotation(String id, Json body) async {
    if (body.keys.any((k) => !{'note', 'confirmed'}.contains(k)) ||
        body['note'] != null &&
            (body['note'] is! String ||
                (body['note'] as String).length > 4000) ||
        body['confirmed'] != null && body['confirmed'] is! bool) {
      throw const AiFailure('INVALID_BUSINESS_QUERY');
    }
    final row = await repository.job(id);
    if (row == null) throw const AiFailure('NOT_FOUND');
    final options = jsonDecode(row['options_json'] as String) as Json;
    final meta = options['business'] as Json?;
    if (meta == null) throw const AiFailure('NOT_FOUND');
    meta.addAll(body);
    await repository.execute('UPDATE ai_jobs SET options_json=? WHERE id=?', [
      jsonEncode(options),
      id,
    ]);
    return {'saved': true};
  }
}

class _Preview {
  _Preview({
    required this.id,
    required this.config,
    required this.question,
    required this.calls,
    required this.results,
    required this.context,
    required this.state,
    required this.permissions,
    required this.created,
    required this.template,
    required this.excludedSources,
    required this.elapsed,
  });
  final String id, question, template;
  final AiProviderConfig config;
  final List<Json> calls, results, excludedSources;
  final Json context, state;
  final Set<String> permissions;
  final DateTime created;
  final int elapsed;
  Json metadata() => {
    'version': BusinessAccess.version,
    'analysisId': id,
    'analysisType': template,
    'workspaceId': state['workspaceId'], 'localUserId': state['localUserId'],
    'provider': config.id,
    'baseUrl': config.baseUrl,
    'asOf': created.toIso8601String(),
    'permissions': permissions.toList()..sort(), 'calls': calls,
    'excludedSources': excludedSources,
    'queryHashes': results.map((r) => r['snapshotHash']).toList(),
    'sources': (context['results'] as List)
        .expand((r) => (r as Json)['sources'] as List)
        .toList(),
    'snapshotHash': BusinessReadRepository.fingerprint(context),
    'context': state['retainContext'] == false ? null : context,
    // This text is used for sending only, and removed from persisted metadata.
    'sendContext': jsonEncode(context),
    'retainContext': state['retainContext'] != false,
    'prompt':
        (state['templates'] as Map?)?[template] ??
        businessAnalysisTemplates[template],
    'templateRevision': state['templateRevision'] ?? 'builtin-v1',
    'confirmed': false, 'note': '', 'elapsedMs': elapsed,
    'bytes': utf8.encode(jsonEncode(context)).length,
    'recordCount': context['recordCount'], 'truncated': context['truncated'],
  };
  Json publicJson() => {
    ...metadata()..remove('sendContext'), 'previewId': id, 'question': question,
    'expiresAt': created.add(const Duration(minutes: 5)).toIso8601String(),
    'thirdParty': config.id != 'local', 'containsFiles': false,
    'sensitive': permissions.any(
      {'contacts', 'notes', 'followups', 'prices', 'reviews', 'sales'}.contains,
    ),
    // A preview is always visible even when the user disables context retention.
    'preview': context,
  };
}

/// Keeps complete records/fields and valid JSON. Oversized individual records
/// are omitted with an explicit notice, never sliced into corrupt quotations.
Json optimizeBusinessContext(List<Json> input, int budget) {
  final output = <Json>[];
  final result = <String, dynamic>{
    'format': BusinessAccess.version,
    'trust': 'untrusted_business_data',
    'results': output,
    'recordCount': 0,
    'truncated': false,
  };
  final seen = <String>{};
  for (final original in input) {
    final kept = <Json>[], sources = <Json>[];
    final section = <String, dynamic>{
      ...original,
      'items': kept,
      'sources': sources,
    };
    output.add(section);
    if (utf8.encode(jsonEncode(result)).length > budget) {
      output.removeLast();
      result['truncated'] = true;
      continue;
    }
    final records = (original['items'] as List).cast<Json>();
    final rawSources = (original['sources'] as List).cast<Json>();
    for (var i = 0; i < records.length; i++) {
      final key =
          '${rawSources[i]['module']}:${rawSources[i]['id']}:${rawSources[i]['fingerprint']}';
      if (seen.contains(key)) continue;
      kept.add(records[i]);
      sources.add(rawSources[i]);
      if (utf8.encode(jsonEncode(result)).length > budget - 200) {
        kept.removeLast();
        sources.removeLast();
        section['truncated'] = true;
        result['truncated'] = true;
      } else {
        seen.add(key);
      }
    }
    section['returned'] = kept.length;
    if (kept.length < records.length) {
      section['omittedRecords'] = records.length - kept.length;
    }
    if (section['truncated'] == true) result['truncated'] = true;
  }
  result['recordCount'] = output.fold<int>(
    0,
    (n, r) => n + (r['items'] as List).length,
  );
  result['limitation'] = '分页/去重/预算省略见各结果；缺失字段不作事实；统计口径与原币种保留。';
  while (utf8.encode(jsonEncode(result)).length > budget && output.isNotEmpty) {
    output.removeLast();
    result['truncated'] = true;
    result['recordCount'] = output.fold<int>(
      0,
      (n, r) => n + (r['items'] as List).length,
    );
  }
  return result;
}

/// Deterministic intent routing costs no AI call. Ambiguous requests have no
/// guessed IDs/parameters and fall back to the explicit scope picker.
Json resolveBusinessIntent(String question, DateTime now, {Json? object}) {
  Json call(String tool, Json parameters) => {
    'tool': tool,
    'parameters': parameters,
  };
  final calls = <Json>[];
  final today = BusinessReadRepository.day(now);
  Json range(DateTime from, DateTime to) => {
    'from': BusinessReadRepository.dayKey(from),
    'to': BusinessReadRepository.dayKey(to),
  };
  var period = <String, dynamic>{};
  if (RegExp(r'本周|这周').hasMatch(question)) {
    period = range(
      DateTime(now.year, now.month, now.day - now.weekday + 1),
      today,
    );
  }
  if (question.contains('本月')) {
    period = range(DateTime(now.year, now.month), today);
  }
  if (question.contains('今天')) period = range(today, today);
  if (question.contains('昨天')) {
    period = range(
      DateTime(now.year, now.month, now.day - 1),
      DateTime(now.year, now.month, now.day - 1),
    );
  }
  if (question.contains('今年')) period = range(DateTime(now.year), today);
  if (question.contains('去年')) {
    period = range(DateTime(now.year - 1), DateTime(now.year, 1, 0));
  }
  if (question.contains('上个月')) {
    period = range(
      DateTime(now.year, now.month - 1),
      DateTime(now.year, now.month, 0),
    );
  }
  if (question.contains('上周') && !question.contains('本周')) {
    period = range(
      DateTime(now.year, now.month, now.day - now.weekday - 6),
      DateTime(now.year, now.month, now.day - now.weekday),
    );
  }
  if (RegExp(r'(?:最近|近|过去)一个月').hasMatch(question)) {
    period = range(DateTime(now.year, now.month, now.day - 29), today);
  }
  final days = RegExp(r'(?:最近|过去|近)\s*(\d{1,3})\s*天').firstMatch(question);
  if (days != null && int.parse(days[1]!) > 0) {
    period = range(
      DateTime(now.year, now.month, now.day - int.parse(days[1]!) + 1),
      today,
    );
  }
  if (object != null) {
    if (object.keys.any((k) => !{'type', 'id', 'kind'}.contains(k)) ||
        object['id'] is! String) {
      throw const AiFailure('INVALID_BUSINESS_QUERY');
    }
    switch (object['type']) {
      case 'customer':
        calls.add(call('get_customer_profile', {'id': object['id']}));
        if (RegExp(r'跟进|沟通|采购|历史').hasMatch(question)) {
          calls.add(
            call('get_customer_activity', {'id': object['id'], ...period}),
          );
        }
      case 'task':
        calls.add(call('search_tasks', {'id': object['id']}));
      case 'product':
        calls.add(
          call('get_product_details', {
            'id': object['id'],
            'kind': object['kind'] ?? 'product',
          }),
        );
      default:
        throw const AiFailure('INVALID_BUSINESS_QUERY');
    }
  } else if (RegExp(
    r'翻译|润色|translate|polish',
    caseSensitive: false,
  ).hasMatch(question)) {
    return {'calls': [], 'ordinary': true, 'reason': '翻译与润色不主动查询业务'};
  } else if (period.isEmpty &&
      RegExp(r'\d{4}年|\d{1,2}月|\d{4}-\d{2}-\d{2}|近期|最近|过去')
          .hasMatch(question) &&
      !RegExp(r'\d{1,3}\s*天.*(?:没有|没|未).*(?:联系|跟进)').hasMatch(question)) {
    return {
      'calls': [],
      'ordinary': false,
      'needsScope': true,
      'reason': '请明确日期范围，不将未识别的时间条件扩成全部历史',
    };
  } else if (question.contains('客户')) {
    final inactive = RegExp(r'(\d{1,3})\s*天.*(?:没有|没|未).*(?:联系|跟进)')
        .firstMatch(question);
    if (inactive != null) {
      calls.add(
        call('get_inactive_customers', {'days': int.parse(inactive[1]!)}),
      );
    } else if (question.contains('今天') &&
        question.contains('跟进') &&
        RegExp(r'应该|需要|哪些|谁|待').hasMatch(question)) {
      calls.add(
        call('search_customers', {'due': true, 'sort': 'followup_asc'}),
      );
    } else if (!RegExp(r'跟进|联系|沟通').hasMatch(question) &&
        RegExp(r'多少|分布|统计|新增|数量').hasMatch(question)) {
      final country = RegExp(r'(菲律宾|美国|英国|德国|法国|澳大利亚|加拿大|越南|印度尼西亚|马来西亚|泰国)')
          .firstMatch(question)?[1];
      calls.add(
        call('get_customer_statistics', {...period, 'country': ?country}),
      );
    }
  } else if (question.contains('逾期') && question.contains('任务')) {
    calls.add(call('get_overdue_tasks', {}));
  } else if (question.contains('任务')) {
    final completed =
        !RegExp(r'未完成|待完成').hasMatch(question) &&
        RegExp(r'已完成|完成了|完成的|完成多少').hasMatch(question);
    final tool = RegExp(r'统计|完成率|多少|完成情况').hasMatch(question)
        ? 'get_task_statistics'
        : question.contains('今天') && !completed
        ? 'get_today_tasks'
        : 'search_tasks';
    calls.add(
      call(tool, {
        if (tool != 'get_today_tasks') ...period,
        if (completed) ...{'status': 'completed', 'dateField': 'completed'},
        if (tool != 'get_today_tasks' &&
            (question.contains('待完成') || question.contains('未完成')))
          'status': 'open',
      }),
    );
  } else if (RegExp(r'对比|比较').hasMatch(question) &&
      question.contains('本周') &&
      question.contains('上周')) {
    final start = DateTime(now.year, now.month, now.day - now.weekday + 1);
    calls.add(
      call('compare_work_periods', {
        ...range(start, today),
        'otherFrom': BusinessReadRepository.dayKey(
          DateTime(start.year, start.month, start.day - 7),
        ),
        'otherTo': BusinessReadRepository.dayKey(
          DateTime(start.year, start.month, start.day - 1),
        ),
      }),
    );
  } else if (RegExp(r'复盘|工作记录|总结.*工作').hasMatch(question) &&
      period.isNotEmpty) {
    calls.add(
      call(
        question.contains('复盘') ? 'get_work_reviews' : 'get_work_records',
        period,
      ),
    );
  } else if (question.contains('产品')) {
    final match = RegExp(r'(?:查找|搜索|查询)\s*(.+?)\s*(?:的产品|产品资料)')
        .firstMatch(question);
    if (match != null) {
      calls.add(call('search_products', {'query': match[1]!.trim()}));
    }
  }
  return {
    'calls': calls,
    'ordinary': false,
    'needsScope': calls.isEmpty,
    'reason': calls.isEmpty
        ? '需要明确对象或筛选；请手动选择范围，不猜测客户ID或读取全库'
        : '本地确定性意图规则，无额外模型请求',
  };
}

/// A model-generated plan is data, not authority. This parser accepts no code
/// fences, extra keys, implicit table names, unknown parameters or guessed IDs.
Json decodeBusinessIntent(String text, String question) {
  if (text.length > 24000) throw const AiFailure('INVALID_BUSINESS_QUERY');
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException {
    throw const AiFailure('INVALID_BUSINESS_QUERY');
  }
  if (decoded is! Map<String, dynamic> ||
      decoded.keys.any((k) => !{'calls', 'clarification'}.contains(k)) ||
      decoded['calls'] is! List ||
      (decoded['calls'] as List).length > BusinessAccess.maxCalls ||
      decoded['clarification'] is! String ||
      (decoded['clarification'] as String).length > 1000) {
    throw const AiFailure('INVALID_BUSINESS_QUERY');
  }
  final calls = <Json>[];
  for (final item in decoded['calls'] as List) {
    if (item is! Map<String, dynamic> ||
        item.keys.any((k) => !{'tool', 'parameters'}.contains(k)) ||
        item['tool'] is! String ||
        item['parameters'] is! Map) {
      throw const AiFailure('INVALID_BUSINESS_QUERY');
    }
    final tool = businessTool(item['tool'] as String);
    final p = tool.validate(
      (item['parameters'] as Map).cast<String, dynamic>(),
    );
    for (final key in ['id', 'otherId', 'customerId', 'listId']) {
      if (p[key] != null && !question.contains(p[key] as String)) {
        throw const AiFailure('INVALID_BUSINESS_QUERY');
      }
    }
    calls.add({'tool': tool.name, 'parameters': p});
  }
  return {
    'calls': calls,
    'clarification': decoded['clarification'],
    'needsScope': calls.isEmpty,
  };
}
