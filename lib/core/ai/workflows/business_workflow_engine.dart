import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../local_service/business_read_repository.dart';
import '../ai_core.dart';
import '../ai_prompts.dart';
import '../ai_types.dart';
import '../memory/memory_types.dart';
import 'business_fact_check.dart';
import 'workflow_types.dart';
import 'workflow_actions.dart';
import 'workflow_incremental.dart';

/// Orchestration only: the existing core owns providers, jobs, permissions and
/// the sole database executor. Plans are immutable, short-lived and bounded.
class BusinessWorkflowEngine {
  BusinessWorkflowEngine(this.core);
  final AiCore core;
  late final actions = BusinessActionCenter(this);
  final _plans = <String, Json>{};
  List<Json> get catalog => businessWorkflows.map((w) => w.json).toList();

  Json options(Json job) => jsonDecode(job['options_json'] as String) as Json;
  static String day(DateTime value) => BusinessReadRepository.dayKey(value);
  Future<List<AiProviderConfig>> configs() async =>
      ((await core.configuration())['providers'] as List)
          .map((c) => AiProviderConfig.fromJson(c as Json))
          .toList();

  Future<Json> prepare(Json body) async {
    workflowKeys(body, {
      'workflowType',
      'provider',
      'baseUrl',
      'model',
      'question',
      'object',
      'from',
      'to',
      'language',
      'style',
      'replyOnly',
      'useMemory',
      'calls',
      'excludedSources',
      'excludedMemories',
      'availableMinutes',
      'force',
      'communicationMode',
      'productQuery',
    });
    final type = workflowType(body['workflowType']);
    final text = workflowText(body['question']);
    final language = workflowText(body['language'] ?? '中文', max: 80);
    final style = workflowText(body['style'] ?? '礼貌专业', max: 200);
    for (final key in ['replyOnly', 'useMemory', 'force']) {
      if (body[key] != null && body[key] is! bool) {
        throw const AiFailure('INVALID_WORKFLOW');
      }
    }
    final minutes = body['availableMinutes'];
    if (minutes != null && (minutes is! int || minutes < 1 || minutes > 1440)) {
      throw const AiFailure('INVALID_WORKFLOW');
    }
    final configuration = await core.configuration();
    final providers = await configs();
    final config = providers
        .where(
          (c) =>
              c.id == body['provider'] &&
              c.baseUrl == body['baseUrl'] &&
              c.enabled,
        )
        .firstOrNull;
    if (config == null) throw const AiFailure('BUSINESS_TARGET_NOT_AUTHORIZED');
    final model = workflowText(body['model'] ?? config.model, max: 200);
    final now = DateTime.now();
    final period = defaultPeriod(type.id, now);
    final from = workflowDate(body['from'] ?? period['from'])!,
        to = workflowDate(body['to'] ?? period['to'])!;
    if (from.compareTo(to) > 0 ||
        DateTime.parse(to).difference(DateTime.parse(from)).inDays > 3660) {
      throw const AiFailure('INVALID_WORKFLOW');
    }
    Json? object;
    if (body['object'] != null) {
      if (body['object'] is! Json) throw const AiFailure('INVALID_WORKFLOW');
      object = Map<String, dynamic>.of(body['object'] as Json);
      workflowKeys(object, {'type', 'id'});
      if (!{'customer', 'task', 'product'}.contains(object['type'])) {
        throw const AiFailure('INVALID_WORKFLOW');
      }
      workflowText(object['id'], max: 128);
    }
    if (type.customer && object?['type'] != 'customer') {
      throw const AiFailure('WORKFLOW_CUSTOMER_REQUIRED');
    }
    final controls = <String, dynamic>{
      'language': language,
      'style': style,
      'replyOnly': body['replyOnly'] == true,
      'from': from,
      'to': to,
      'communicationMode': workflowText(
        body['communicationMode'] ?? '业务草稿',
        max: 120,
      ),
      'availableMinutes': ?minutes,
    };
    final question =
        '$text\n用户指定范围 $from 至 $to（含首尾）；目标语言：$language；表达：$style。'
        '${minutes == null ? '' : '可用时间$minutes分钟。'}';
    final calls =
        body['calls'] ??
        callsFor(
          type,
          object,
          from,
          to,
          productQuery: body['productQuery'] as String?,
        );
    final inputHash = BusinessReadRepository.fingerprint([
      type.id,
      text,
      controls,
      object,
    ]);
    if (type.customer) {
      await core.memory.subject('customer', object!['id'] as String);
      if (calls is! List ||
          calls.any(
            (call) =>
                call is! Map ||
                call['parameters'] is! Map ||
                !({
                          'get_customer_profile',
                          'get_customer_contacts',
                          'get_customer_notes',
                          'get_customer_activity',
                        }.contains(call['tool']) &&
                        call['parameters']['id'] == object!['id'] ||
                    call['tool'] == 'search_orders' &&
                        call['parameters']['customerId'] == object!['id']),
          )) {
        throw const AiFailure('MEMORY_SUBJECT_INVALID');
      }
    }
    Json? preview, preference, incremental;
    if (type.id == 'business_translation') {
      if (object != null || body['calls'] != null) {
        throw const AiFailure('INVALID_WORKFLOW');
      }
      if (body['useMemory'] == true) {
        preference = await core.memory.preferencesPreview({
          'provider': config.id,
          'baseUrl': config.baseUrl,
          'question': question,
          'excludedMemories': body['excludedMemories'] ?? <String>[],
        }, providers);
      }
    } else {
      preview = await core.prepareBusiness(
        {
          'provider': config.id,
          'baseUrl': config.baseUrl,
          'question': question,
          'template': type.template,
          'calls': calls,
          'object': ?object,
          'useMemory': body['useMemory'] == true,
          'excludedSources': body['excludedSources'] ?? <Json>[],
          'excludedMemories': body['excludedMemories'] ?? <String>[],
        },
        transform: type.customer && body['force'] != true
            ? (base) async {
                final result = await incrementalCustomerPreview(
                  core,
                  base,
                  config,
                  model,
                  inputHash,
                  object!,
                  useMemory: body['useMemory'] == true,
                  excludedMemories: (body['excludedMemories'] as List? ?? [])
                      .cast<String>(),
                );
                incremental = result['incremental'] as Json?;
                return result['preview'] as Json;
              }
            : null,
      );
      if (preview['previewId'] == null) {
        throw const AiFailure('INVALID_WORKFLOW');
      }
    }
    final who = await core.memory.identity();
    final cacheKey = BusinessReadRepository.fingerprint([
      workflowVersion,
      aiPromptVersion,
      type.id,
      text,
      controls,
      object,
      model,
      config.toJson(),
      configuration['prompts'],
      configuration['promptRevision'],
      configuration['routes'],
      configuration['limits'],
      who,
      day(now),
      preview?['queryHashes'],
      preview?['excludedSources'],
      preview?['calls'],
      preview?['memories'],
      preference?['memories'],
      await core.business.settings(),
    ]);
    final metadata = <String, dynamic>{
      ...type.json,
      'workflowId': const Uuid().v4(),
      'workspaceId': who['workspace'],
      'localUserId': who['user'],
      'controls': controls,
      'object': object,
      'model': model,
      'provider': config.toJson(),
      'cacheKey': cacheKey,
      'inputHash': inputHash,
      'forceAnalysis': body['force'] == true,
      'incremental': ?incremental,
      'createdAt': now.toUtc().toIso8601String(),
      'expiresAt': now.add(const Duration(days: 7)).toUtc().toIso8601String(),
      'version': 1,
      'actions': <Json>[],
    };
    final id = const Uuid().v4();
    _plans.removeWhere(
      (_, p) =>
          DateTime.parse(p['createdAt'] as String)
              .isBefore(now.subtract(const Duration(minutes: 5))),
    );
    while (_plans.length >= 16) {
      _plans.remove(_plans.keys.first);
    }
    _plans[id] = {
      'metadata': metadata,
      'question': question,
      'originalInput': text,
      'createdAt': now.toIso8601String(),
      'businessPreview': preview?['previewId'],
      'memoryContext': preference?['memoryContext'],
      'selectedTerms': preference?['memories'] ?? <Json>[],
      'noProducts':
          type.id == 'product_matching' && preview?['recordCount'] == 0,
    };
    Json? cache;
    final activeRow = await core.repository.one(
      "SELECT * FROM ai_jobs WHERE status IN ('queued','running') AND json_extract(options_json,'\$.workflow.cacheKey')=? ORDER BY created_at DESC LIMIT 1",
      [cacheKey],
    );
    if (body['force'] != true) {
      final rows = await core.repository.rows(
        "SELECT * FROM ai_jobs WHERE status='succeeded' AND json_extract(options_json,'\$.workflow.cacheKey')=? ORDER BY created_at DESC LIMIT 5",
        [cacheKey],
      );
      for (final row in rows) {
        if (await valid(row)) {
          cache = core.publicJob(row);
          break;
        }
      }
    }
    return {
      'workflowPreview': id,
      ...metadata,
      'question': question,
      'businessPreview': preview,
      'preferencesPreview': preference,
      'cached': cache,
      'active': activeRow == null ? null : core.publicJob(activeRow),
      'calls': calls,
      'permissions':
          preview?['permissions'] ?? preference?['permissions'] ?? [],
      'modelRequests':
          type.id == 'product_matching' && preview?['recordCount'] == 0
          ? 0
          : cache == null && activeRow == null
          ? 1
          : 0,
      'noProducts':
          type.id == 'product_matching' && preview?['recordCount'] == 0,
      'note': '预览只做本地查询；生成需确认。历史结果不产生模型调用。',
    };
  }

  Json plan(String id) {
    final value = _plans[id];
    if (value == null ||
        DateTime.parse(value['createdAt'] as String)
            .isBefore(DateTime.now().subtract(const Duration(minutes: 5)))) {
      throw const AiFailure('WORKFLOW_PREVIEW_EXPIRED');
    }
    return jsonDecode(jsonEncode(value)) as Json;
  }

  Future<Json> authorize(
    String id,
    AiProviderConfig config,
    String question,
    String model,
    String? businessPreview,
    String? memoryContext,
  ) async {
    final value = plan(id), meta = value['metadata'] as Json;
    if (jsonEncode(meta['provider']) != jsonEncode(config.toJson()) ||
        meta['model'] != model ||
        value['question'] != question ||
        value['businessPreview'] != businessPreview ||
        value['memoryContext'] != memoryContext) {
      throw const AiFailure('BUSINESS_CONTEXT_STALE');
    }
    await validatePrior(value, config);
    return meta;
  }

  Future<void> validatePrior(Json value, AiProviderConfig config) =>
      validatePriorAnalysis(
        core,
        (value['metadata'] as Json)['incremental'] as Json?,
        config,
      );

  Future<Json> start(Json body) async {
    workflowKeys(body, {
      'workflowPreview',
      'requestId',
      'confirmed',
      'confirmBudget',
    });
    final id = workflowText(body['requestId'], max: 40);
    validateAiId(id);
    // Preserve core request-id semantics even after the ephemeral preview expires.
    final previous = await core.repository.job(id);
    if (previous != null) {
      if (options(previous)['workflow']?['previewId'] !=
          body['workflowPreview']) {
        throw const AiFailure('REQUEST_ID_REUSED');
      }
      return core.publicJob(previous);
    }
    if (body['confirmed'] != true) {
      throw const AiFailure('WORKFLOW_CONFIRMATION_REQUIRED');
    }
    final p = plan(workflowText(body['workflowPreview'], max: 40));
    if (p['noProducts'] == true) throw const AiFailure('WORKFLOW_NO_PRODUCTS');
    final meta = p['metadata'] as Json, config = meta['provider'] as Json;
    final configuration = await core.configuration();
    final definition = (configuration['models'] as List)
        .cast<Json>()
        .where((m) => m['id'] == meta['model'] && m['provider'] == config['id'])
        .firstOrNull;
    final cap = [
      4096,
      ((configuration['limits'] as Json?)?['maxOutput'] as int? ?? 8192),
      definition?['maxOutput'] as int? ?? 4096,
    ].reduce((a, b) => a < b ? a : b);
    return core.start({
      'requestId': id,
      'task': workflowType(meta['workflowType']).task,
      'provider': config['id'],
      'model': meta['model'],
      'input': p['question'],
      'workflowPreview': body['workflowPreview'],
      if (p['businessPreview'] != null) 'businessPreview': p['businessPreview'],
      if (p['memoryContext'] != null) 'memoryContext': p['memoryContext'],
      'stream': false,
      'options': {'thinking': false, 'maxOutput': cap},
      'confirmBudget': body['confirmBudget'] == true,
      'consent': {
        'provider': config['id'],
        'baseUrl': config['baseUrl'],
        'attachments': [],
      },
    });
  }

  Future<void> commit(
    String previewId,
    String jobId,
    String text,
    AiProviderConfig config,
    String? finish,
  ) async {
    if (finish == 'length') throw const AiFailure('INVALID_WORKFLOW_OUTPUT');
    final p = plan(previewId), meta = p['metadata'] as Json;
    await validatePrior(p, config);
    final parsed = validateWorkflowOutput(
      text,
      replyOnly: (meta['controls'] as Json)['replyOnly'] == true,
    );
    if ({
          'business_reply',
          'business_translation',
        }.contains(meta['workflowType']) &&
        (parsed['reply'] as String).isEmpty) {
      throw const AiFailure('INVALID_WORKFLOW_OUTPUT');
    }
    if (p['businessPreview'] != null) {
      await core.business.authorize(
        p['businessPreview'] as String,
        config,
        p['question'] as String,
      );
      await core.memory.authorizeAugmentation(
        p['businessPreview'] as String,
        config,
        p['question'] as String,
      );
    }
    if (p['memoryContext'] != null) {
      await core.memory.authorizePreferences(
        p['memoryContext'] as String,
        config,
        p['question'] as String,
      );
    }
    final job = (await core.repository.job(jobId))!;
    final opts = options(job), data = opts['workflow'] as Json;
    data['result'] = parsed..remove('actions');
    data['actions'] =
        (validateWorkflowOutput(text, replyOnly: false)['actions'] as List)
            .map(
              (a) => {
                'id': const Uuid().v4(),
                'draft': a,
                'state': 'proposed',
                'version': 1,
                'taskId': null,
                'confirmedAt': null,
                'result': null,
                'customerId': (meta['object'] as Json?)?['type'] == 'customer'
                    ? (meta['object'] as Json)['id']
                    : null,
              },
            )
            .toList();
    data['checks'] = checkBusinessFacts(
      p['originalInput'] as String,
      parsed['reply'] as String,
      (meta['controls'] as Json)['language'] as String,
      translation: meta['workflowType'] == 'business_translation',
    );
    (data['checks'] as List).addAll(
      checkGlossaryTerms(
        p['originalInput'] as String,
        parsed['reply'] as String,
        (meta['controls'] as Json)['language'] as String,
        (p['selectedTerms'] as List).cast<Json>(),
      ),
    );
    if (p['businessPreview'] != null) {
      (data['checks'] as List).addAll(
        checkBusinessHistory(
          core.business.inspectPreview(
                p['businessPreview'] as String,
              )['preview']
              as Json,
          parsed['reply'] as String,
        ),
      );
    }
    await core.repository.execute(
      'UPDATE ai_jobs SET options_json=? WHERE id=?',
      [jsonEncode(opts), jobId],
    );
  }

  Future<bool> valid(Json row, {bool forAction = false, DateTime? asOf}) async {
    final opts = options(row), meta = opts['workflow'] as Json?;
    if (meta == null ||
        meta['workflowVersion'] != workflowVersion ||
        row['status'] != 'succeeded') {
      return false;
    }
    final who = await core.memory.identity();
    if (meta['workspaceId'] != who['workspace'] ||
        meta['localUserId'] != who['user']) {
      return false;
    }
    final c = (await configs())
        .where((c) => jsonEncode(c.toJson()) == jsonEncode(meta['provider']))
        .firstOrNull;
    if (c == null) return false;
    try {
      await validatePriorAnalysis(core, meta['incremental'] as Json?, c);
    } on AiFailure {
      return false;
    }
    final businessMeta = opts['business'] as Json?;
    if (businessMeta != null &&
        !await core.business.reusable({
          ...businessMeta,
          'asOf': (asOf ?? DateTime.now()).toIso8601String(),
          if (forAction && meta['localExecutionBaseline'] != null)
            'queryHashes': meta['localExecutionBaseline'],
        }, c)) {
      return false;
    }
    if (opts['memory'] != null &&
        !await core.memory.reusable(
          opts['memory'] as Json,
          c,
          ignoreTime: true,
        )) {
      return false;
    }
    return true;
  }

  Future<Json> history(Json body) async {
    workflowKeys(body, {'offset', 'workflowType', 'objectId'});
    final offset = body['offset'] ?? 0;
    if (offset is! int || offset < 0 || offset > 100000) {
      throw const AiFailure('INVALID_WORKFLOW');
    }
    final where = <String>["json_type(options_json,'\$.workflow')='object'"],
        args = <String>[];
    if (body['workflowType'] != null) {
      workflowType(body['workflowType']);
      where.add("json_extract(options_json,'\$.workflow.workflowType')=?");
      args.add(body['workflowType'] as String);
    }
    if (body['objectId'] != null) {
      where.add("json_extract(options_json,'\$.workflow.object.id')=?");
      args.add(workflowText(body['objectId'], max: 128));
    }
    final rows = await core.repository.rows(
      'SELECT * FROM ai_jobs WHERE ${where.join(' AND ')} ORDER BY created_at DESC LIMIT 20 OFFSET ?',
      [...args, '$offset'],
    );
    return {
      'items': rows.map(core.publicJob).toList(),
      'nextOffset': rows.length == 20 ? offset + 20 : null,
    };
  }

  Future<Json> annotate(Json body) async {
    workflowKeys(body, {
      'commandId',
      'jobId',
      'expectedVersion',
      'action',
      'text',
      'confirmed',
      'acknowledgeHistorical',
    });
    final command = workflowText(body['commandId'], max: 40),
        id = workflowText(body['jobId'], max: 40);
    validateAiId(command);
    validateAiId(id);
    final action = body['action'];
    if (!{'review', 'reply', 'experience'}.contains(action)) {
      throw const AiFailure('INVALID_WORKFLOW');
    }
    if (body['confirmed'] != true) {
      throw const AiFailure('WORKFLOW_CONFIRMATION_REQUIRED');
    }
    final text = memoryText(body['text']);
    final hash = BusinessReadRepository.fingerprint([
      id,
      action,
      text,
      body['expectedVersion'],
      body['acknowledgeHistorical'],
    ]);
    final repo = core.repository;
    return repo.database.transaction(() async {
      final receipt = await repo.one(
        'SELECT request_hash,result_json FROM service_commands WHERE command_id=?',
        [command],
      );
      if (receipt != null) {
        if (receipt['request_hash'] != hash) {
          throw const AiFailure('REQUEST_ID_REUSED');
        }
        return jsonDecode(receipt['result_json'] as String) as Json;
      }
      final row = await repo.job(id);
      if (row == null || row['status'] != 'succeeded') {
        throw const AiFailure('NOT_FOUND');
      }
      final opts = options(row), meta = opts['workflow'] as Json?;
      final who = await core.memory.identity();
      if (meta == null ||
          meta['workspaceId'] != who['workspace'] ||
          meta['localUserId'] != who['user']) {
        throw const AiFailure('NOT_FOUND');
      }
      if (meta['version'] != body['expectedVersion']) {
        throw const AiFailure('WORKFLOW_ACTION_VERSION_CONFLICT');
      }
      final current = await valid(row);
      Json result;
      if (action == 'review' || action == 'reply') {
        if (!current && body['acknowledgeHistorical'] != true) {
          throw const AiFailure('WORKFLOW_ACTION_STALE');
        }
        final field = action == 'reply' ? 'replyDraft' : 'review';
        final revisionField = '${field}Revisions';
        final previous = (meta[revisionField] as List? ?? []).toList();
        if (meta[field] != null) previous.add(meta[field]);
        if (previous.length > 20) previous.removeAt(0);
        meta[revisionField] = previous;
        meta[field] = {
          'text': text,
          'confirmedAt': DateTime.now().toUtc().toIso8601String(),
          'sourceCurrentAtConfirmation': current,
          'userConfirmed': true,
        };
        if (action == 'reply') {
          final input = await repo.one(
            "SELECT content FROM ai_messages WHERE request_id=? AND role='user' ORDER BY created_at,rowid LIMIT 1",
            [id],
          );
          final raw = input?['content'] as String? ?? '';
          final marker = raw.lastIndexOf('\n用户指定范围 ');
          final controls = meta['controls'] as Json;
          final checks = checkBusinessFacts(
            marker < 0 ? raw : raw.substring(0, marker),
            text,
            controls['language'] as String,
            translation: meta['workflowType'] == 'business_translation',
          );
          final context = (opts['business'] as Json?)?['context'] as Json?;
          if (context != null) {
            checks.addAll(checkBusinessHistory(context, text));
          }
          (meta[field] as Json)['checks'] = checks;
        }
        result = {'saved': true, 'jobId': id, 'historical': !current};
      } else {
        if (!current) throw const AiFailure('WORKFLOW_ACTION_STALE');
        await core.memory.requireEnabled();
        final business = opts['business'] as Json?;
        if (business == null) throw const AiFailure('MEMORY_NO_EVIDENCE');
        final refs = <Json>[];
        final known = (business['sources'] as List).cast<Json>();
        for (final call in (business['calls'] as List).cast<Json>()) {
          final evidence = await core.business.service.readForAi(
            call['tool'] as String,
            call['parameters'] as Json,
            DateTime.parse(business['asOf'] as String),
          );
          for (final source in (evidence['sources'] as List).cast<Json>()) {
            if (known.any(
              (s) =>
                  s['module'] == source['module'] &&
                  s['id'] == source['id'] &&
                  s['fingerprint'] == source['fingerprint'],
            )) {
              refs.add({
                'call': call,
                'source': source,
                'permissions': business['permissions'],
              });
            }
          }
        }
        if (refs.isEmpty) throw const AiFailure('MEMORY_NO_EVIDENCE');
        final semanticKey =
            'workflow.$id.${BusinessReadRepository.fingerprint(text).substring(0, 12)}';
        final existing = await repo.one(
          'SELECT id FROM memory_items WHERE workspace_id=? AND user_id=? AND semantic_key=? LIMIT 1',
          [who['workspace'] as String, who['user'] as String, semanticKey],
        );
        final memory = existing != null
            ? await core.memory.item(existing['id'] as String)
            : await core.memory.insert(
                memoryDraft({
                  'type': 'experience',
                  'subjectType': 'user',
                  'subjectId': who['user'],
                  'semanticKey': semanticKey,
                  'title': '复盘经验（待验证）',
                  'content': text,
                  'knowledgeType': 'suggestion',
                  'validUntil': null,
                  'permissions': ['memory', ...business['permissions'] as List],
                }),
                confirmation: 'proposed',
                refs: refs,
                origin: {
                  'manual': false,
                  'userSubmitted': true,
                  'workflowJob': id,
                  'notVerifiedOutcome': true,
                  'memoryRefs':
                      (opts['memory'] as Json?)?['usedMemoryIds'] ?? [],
                },
              );
        result = {
          'memoryId': memory['id'],
          'jobId': id,
          'confirmation': 'proposed',
        };
      }
      meta['version'] = (meta['version'] as int) + 1;
      await repo.execute('UPDATE ai_jobs SET options_json=? WHERE id=?', [
        jsonEncode(opts),
        id,
      ]);
      await repo.execute(
        'INSERT INTO service_commands(command_id,request_hash,operation,result_json,created_at) VALUES(?,?,?,?,?)',
        [
          command,
          hash,
          'workflow.$action',
          jsonEncode(result),
          DateTime.now().millisecondsSinceEpoch,
        ],
      );
      return result;
    });
  }

  static Json defaultPeriod(String type, DateTime now) {
    return workflowPeriod(
      type == 'weekly_review'
          ? 'week'
          : type == 'monthly_review'
          ? 'month'
          : 'today',
      now,
    );
  }

  static List<Json> callsFor(
    BusinessWorkflow type,
    Json? object,
    String from,
    String to, {
    String? productQuery,
  }) {
    Json call(String tool, [Json p = const {}]) => {
      'tool': tool,
      'parameters': p,
    };
    final period = {'from': from, 'to': to};
    if (type.customer) {
      return [
        call('get_customer_profile', {'id': object!['id']}),
        call('get_customer_activity', {'id': object['id'], 'limit': 20}),
        call('search_orders', {'customerId': object['id'], 'limit': 10}),
      ];
    }
    switch (type.id) {
      case 'business_translation':
        return [];
      case 'daily_plan':
        return [
          call('get_today_tasks'),
          call('get_overdue_tasks'),
          call('search_customers', {'due': true, 'limit': 10}),
          call('get_business_goals'),
        ];
      case 'task_breakdown':
        return [
          call('search_tasks', {
            if (object?['type'] == 'task') 'id': object!['id'],
            'limit': 20,
          }),
          call('get_business_goals'),
        ];
      case 'sales_goal_review':
        return [
          call('get_business_goals'),
          call('get_sales_statistics', period),
          call('get_work_statistics', period),
        ];
      case 'product_matching':
        return [
          if (object?['type'] == 'product')
            call('get_product_details', {
              'id': object!['id'],
              'kind': 'product',
            })
          else
            call('search_products', {
              'kind': 'product',
              'limit': 20,
              if (productQuery != null && productQuery.trim().isNotEmpty)
                'query': workflowText(productQuery, max: 200),
            }),
        ];
      default:
        final compare = workflowComparisonPeriod(type.id, from, to);
        return [
          call('get_work_statistics', period),
          call('get_work_records', {...period, 'limit': 20}),
          call('get_work_reviews', {...period, 'limit': 10}),
          call('compare_work_periods', {
            ...period,
            'otherFrom': compare['from'],
            'otherTo': compare['to'],
          }),
        ];
    }
  }

  Future<Json> dashboard() async {
    final now = DateTime.now();
    final rules = await actions.configuration();
    final watch = Stopwatch()..start();
    final today = await core.business.service.readForAi('get_today_tasks', {
      'limit': 20,
    }, now);
    final overdue = await core.business.service.readForAi('get_overdue_tasks', {
      'limit': 20,
    }, now);
    final customers = await core.business.service.readForAi(
      'search_customers',
      {'limit': 50, 'sort': 'followup_asc'},
      now,
    );
    final goals = await core.business.service.readForAi(
      'get_business_goals',
      {},
      now,
    );
    final ranked = <Json>[];
    for (final c in (customers['items'] as List).cast<Json>()) {
      final due = c['next_follow_up_date'] as int?,
          last = c['last_follow_up_at'] as int?;
      final reasons = <String>[];
      var score = 0;
      if (due != null &&
          due <
              DateTime(
                    now.year,
                    now.month,
                    now.day + 1,
                  ).millisecondsSinceEpoch ~/
                  1000) {
        score += rules['dueWeight'] as int;
        reasons.add('约定跟进已到期');
      }
      if (c['priority'] == 'high') {
        score += rules['priorityWeight'] as int;
        reasons.add('用户设为高优先级');
      }
      if (last == null) {
        reasons.add('联系时间缺失，需了解');
      } else if (now
              .difference(DateTime.fromMillisecondsSinceEpoch(last * 1000))
              .inDays >=
          (rules['inactiveDays'] as int)) {
        score += rules['inactiveWeight'] as int;
        reasons.add('至少${rules['inactiveDays']}天未联系');
      }
      if (reasons.isEmpty) reasons.add('日常维护；依据有限');
      ranked.add({
        ...c,
        'score': score,
        'reasons': reasons,
        'classification': last == null
            ? '信息不足，需要了解'
            : reasons.contains('约定跟进已到期')
            ? '今日优先处理'
            : RegExp(
                '等待|待回复|waiting|awaiting',
                caseSensitive: false,
              ).hasMatch(c['status']?.toString() ?? '')
            ? '等待客户反馈'
            : reasons.any((r) => r.endsWith('天未联系'))
            ? '适合重新激活'
            : c['priority'] == 'high'
            ? '正在推进'
            : '低频维护',
      });
    }
    ranked.sort((a, b) => (b['score'] as int).compareTo(a['score'] as int));
    final history = await this.history({'workflowType': 'daily_plan'});
    return {
      'today': today,
      'overdue': overdue,
      'customers': ranked.take(10).toList(),
      'customerScope': {
        'total': customers['total'],
        'examined': ranked.length,
        'truncated': customers['truncated'],
        'note': '按最近跟进时间的最多50位候选，仅本地规则，不是成交概率',
      },
      'goals': goals,
      'plans': (history['items'] as List).cast<Json>().where((row) {
        final controls = (options(row)['workflow'] as Json)['controls'] as Json;
        return controls['from'] == day(now) &&
            controls['to'] == day(now) &&
            {'queued', 'running', 'succeeded'}.contains(row['status']);
      }).toList(),
      'elapsedMs': watch.elapsedMilliseconds,
      'modelRequests': 0,
      'rules': rules,
    };
  }
}
