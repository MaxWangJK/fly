import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../../core/ai/ai_types.dart';
import '../../../core/ai/workflows/workflow_types.dart';
import 'ai_client.dart';
import 'ai_memory_panel.dart';
import 'ai_glossary_panel.dart';

Future<void> showBusinessWorkflow(
  BuildContext context,
  AiClient client, {
  Json? object,
  String initial = 'customer_analysis',
  bool dashboard = false,
  String initialText = '',
}) => showDialog<void>(
  context: context,
  builder: (_) => Dialog(
    insetPadding: const EdgeInsets.all(24),
    child: SizedBox(
      width: 1120,
      height: 850,
      child: AiWorkflowPanel(
        client: client,
        object: object,
        initial: initial,
        dashboard: dashboard,
        initialText: initialText,
      ),
    ),
  ),
);

/// One shared desktop panel for all scenes. Loading it performs local reads only.
class AiWorkflowPanel extends StatefulWidget {
  const AiWorkflowPanel({
    super.key,
    required this.client,
    this.object,
    this.initial = 'customer_analysis',
    this.dashboard = false,
    this.initialText = '',
  });
  final AiClient client;
  final Json? object;
  final String initial;
  final bool dashboard;
  final String initialText;
  @override
  State<AiWorkflowPanel> createState() => _AiWorkflowPanelState();
}

class _AiWorkflowPanelState extends State<AiWorkflowPanel> {
  late String type = widget.initial;
  late Json? object = widget.object;
  final question = TextEditingController();
  final language = TextEditingController(text: 'English');
  final style = TextEditingController(text: '礼貌专业');
  final from = TextEditingController(), to = TextEditingController();
  final minutes = TextEditingController();
  final productQuery = TextEditingController();
  List<Json> providers = [], models = [], history = [];
  Json? provider, preview, job, board;
  String? model, error;
  bool busy = false,
      running = false,
      useMemory = false,
      replyOnly = false,
      force = false;
  bool showHistory = false, polling = false;
  Timer? timer;
  Json linkedTasks = {};
  String? pendingRequestId;
  bool writesEnabled = false;
  int offset = 0;
  final excludedMemories = <String>{};

  @override
  void initState() {
    super.initState();
    question.text = widget.initialText;
    setPeriod(
      type == 'weekly_review'
          ? 'week'
          : type == 'monthly_review'
          ? 'month'
          : 'today',
    );
    load();
  }

  void setPeriod(String preset) {
    final period = workflowPeriod(preset, DateTime.now());
    from.text = period['from'] as String;
    to.text = period['to'] as String;
    preview = null;
  }

  @override
  void dispose() {
    timer?.cancel();
    for (final c in [
      question,
      language,
      style,
      from,
      to,
      minutes,
      productQuery,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> load() async {
    try {
      final c = await widget.client.call('GET', 'configuration');
      final h = await widget.client.call(
        'POST',
        'workflows/history',
        body: {if (object != null) 'objectId': object!['id']},
      );
      final b = widget.dashboard
          ? await widget.client.call('GET', 'workflows/dashboard')
          : null;
      if (!mounted) return;
      setState(() {
        providers = (c['providers'] as List)
            .cast<Json>()
            .where((c) => c['enabled'] == true)
            .toList();
        models = (c['models'] as List).cast<Json>();
        provider = providers.firstOrNull;
        model = provider?['model'] as String?;
        history = (h['items'] as List).cast<Json>();
        board = b;
        if (widget.dashboard && (b?['plans'] as List?)?.isNotEmpty == true) {
          job = (b!['plans'] as List).cast<Json>().first;
          running = ['queued', 'running'].contains(job!['status']);
        }
      });
      if (running) {
        timer?.cancel();
        timer = Timer.periodic(
          const Duration(milliseconds: 800),
          (_) => poll(),
        );
      } else if (widget.dashboard && job != null) {
        await openResult(job!['id'] as String);
      }
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    }
  }

  Future<void> selectObject() async {
    final search = TextEditingController();
    final kind = type == 'product_matching' ? 'product' : 'customer';
    try {
      var items =
          (await widget.client.call(
                'POST',
                'memory/subjects',
                body: {'kind': kind, 'query': ''},
              ))['items']
              as List;
      if (!mounted) return;
      final selected = await showDialog<Json>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
            title: Text(kind == 'customer' ? '选择客户' : '选择产品'),
            content: SizedBox(
              width: 460,
              height: 380,
              child: Column(
                children: [
                  TextField(
                    controller: search,
                    decoration: const InputDecoration(labelText: '查找'),
                    onSubmitted: (text) async {
                      final r = await widget.client.call(
                        'POST',
                        'memory/subjects',
                        body: {'kind': kind, 'query': text},
                      );
                      if (ctx.mounted) update(() => items = r['items'] as List);
                    },
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final item in items)
                          ListTile(
                            title: Text(item['name'] as String),
                            onTap: () => Navigator.pop(ctx, <String, dynamic>{
                              'type': kind,
                              'id': item['id'],
                              'name': item['name'],
                            }),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('取消'),
              ),
            ],
          ),
        ),
      );
      if (selected != null && mounted) {
        setState(() {
          object = selected;
          preview = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      search.dispose();
    }
  }

  Future<void> prepare() async {
    if (busy || running || pendingRequestId != null) return;
    setState(() {
      busy = true;
      error = null;
      preview = null;
    });
    try {
      final value = await widget.client.call(
        'POST',
        'workflows/preview',
        body: {
          'workflowType': type,
          'provider': provider?['id'],
          'baseUrl': provider?['baseUrl'],
          'model': model,
          'question': question.text,
          'language': language.text,
          'style': style.text,
          'replyOnly': replyOnly,
          'useMemory': useMemory,
          'force': force,
          'excludedMemories': excludedMemories.toList(),
          if (object != null && type != 'business_translation')
            'object': {'type': object!['type'], 'id': object!['id']},
          if (from.text.trim().isNotEmpty) 'from': from.text.trim(),
          if (to.text.trim().isNotEmpty) 'to': to.text.trim(),
          if (minutes.text.trim().isNotEmpty)
            'availableMinutes': int.tryParse(minutes.text),
          if (productQuery.text.trim().isNotEmpty)
            'productQuery': productQuery.text.trim(),
        },
      );
      if (mounted) {
        setState(() {
          preview = value;
          if (value['cached'] != null) job = value['cached'] as Json;
          if (value['active'] != null) {
            job = value['active'] as Json;
            running = true;
            timer?.cancel();
            timer = Timer.periodic(
              const Duration(milliseconds: 800),
              (_) => poll(),
            );
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> generate() async {
    if (preview == null || busy || running) return;
    final okay = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认生成业务草稿'),
        content: Text(
          '发送当前已预览资料至 ${provider?['id']} / $model，一次模型请求。价格未配置时费用未知；停止或断网仍可能计费。不会自动执行建议。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('同意并生成'),
          ),
        ],
      ),
    );
    if (okay != true || !mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      pendingRequestId ??= const Uuid().v4();
      final value = await widget.client.call(
        'POST',
        'workflows/start',
        body: {
          'workflowPreview': preview!['workflowPreview'],
          'requestId': pendingRequestId,
          'confirmed': true,
          'confirmBudget': true,
        },
      );
      if (!mounted) return;
      setState(() {
        pendingRequestId = null;
        job = value;
        running = ['queued', 'running'].contains(value['status']);
      });
      timer?.cancel();
      if (running) {
        timer = Timer.periodic(
          const Duration(milliseconds: 800),
          (_) => poll(),
        );
      }
    } catch (e) {
      // These are definitive preflight rejections, before a paid job exists.
      // Keep the same ID only for uncertain transport/storage outcomes.
      if (const {
        'INVALID_API_KEY',
        'WORKFLOW_PREVIEW_EXPIRED',
        'BUSINESS_CONTEXT_STALE',
        'BUSINESS_CONTEXT_EXPIRED',
        'BUSINESS_TARGET_NOT_AUTHORIZED',
        'BUSINESS_PERMISSION_DENIED',
        'MEMORY_CONTEXT_STALE',
        'MEMORY_DISABLED',
        'MODEL_NOT_SUPPORTED',
        'MODEL_NOT_FOUND',
        'CONCURRENCY_LIMIT',
        'WORKFLOW_ALREADY_RUNNING',
        'CONTEXT_TOO_LONG',
        'OUTPUT_LIMIT',
      }.any((code) => e.toString().contains(code))) {
        pendingRequestId = null;
      }
      if (mounted) setState(() => error = aiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> poll() async {
    if (polling || !mounted || job == null) return;
    polling = true;
    try {
      final value = await widget.client.call('GET', 'requests/${job!['id']}');
      if (!mounted) return;
      setState(() {
        job = value;
        running = ['queued', 'running'].contains(value['status']);
      });
      if (!running) {
        timer?.cancel();
      }
    } catch (e) {
      timer?.cancel();
      if (mounted) {
        setState(() {
          error = aiError(e);
          running = false;
        });
      }
    } finally {
      polling = false;
    }
  }

  Future<void> openResult(String id) async {
    final result = await widget.client.call('GET', 'workflows/results/$id');
    if (mounted) {
      setState(() {
        job = result['job'] as Json;
        linkedTasks = result['linkedTasks'] as Json? ?? {};
        writesEnabled = result['writes']?['taskWritesEnabled'] == true;
        error = null;
        if (result['validForUse'] != true) {
          error = '这是历史结果；来源或权限已变化，不能直接执行。请重新查询。';
        }
      });
    }
  }

  Future<void> act(Json action, String operation) async {
    if (busy || job == null) return;
    Json? approval;
    if (operation == 'execute') {
      final draft = Map<String, dynamic>.of(action['draft'] as Json);
      final editors = <String, TextEditingController>{
        for (final key in [
          'title',
          'description',
          'expectedOutcome',
          'completionCriteria',
          'dueDate',
        ])
          key: TextEditingController(text: draft[key] as String? ?? ''),
      };
      const labels = {
        'title': '任务标题',
        'description': '执行说明',
        'expectedOutcome': '预期成果',
        'completionCriteria': '完成标准',
        'dueDate': '截止日期 YYYY-MM-DD（可空）',
      };
      bool? approved;
      try {
        approved = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('编辑任务草稿'),
            content: SizedBox(
              width: 540,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final key in editors.keys)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextField(
                          controller: editors[key],
                          maxLines: key == 'description' ? 3 : 1,
                          decoration: InputDecoration(labelText: labels[key]),
                        ),
                      ),
                    DropdownButtonFormField<String>(
                      initialValue: draft['priority'] as String,
                      decoration: const InputDecoration(labelText: '优先级'),
                      items: const [
                        DropdownMenuItem(value: 'low', child: Text('低')),
                        DropdownMenuItem(value: 'medium', child: Text('中')),
                        DropdownMenuItem(value: 'high', child: Text('高')),
                      ],
                      onChanged: (v) => draft['priority'] = v,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('预览创建'),
              ),
            ],
          ),
        );
        if (approved != true || !mounted) return;
        for (final entry in editors.entries) {
          draft[entry.key] = entry.value.text;
        }
        if (draft['dueDate'] == '') draft['dueDate'] = null;
      } finally {
        for (final c in editors.values) {
          c.dispose();
        }
      }
      setState(() {
        busy = true;
        error = null;
      });
      try {
        approval = await widget.client.call(
          'POST',
          'workflows/actions/preview',
          body: {
            'jobId': job!['id'],
            'actionId': action['id'],
            'expectedVersion': action['version'],
            'draft': draft,
          },
        );
      } catch (e) {
        if (mounted) setState(() => error = aiError(e));
        return;
      } finally {
        if (mounted) setState(() => busy = false);
      }
      if (!mounted) return;
      var allow = approval['writesEnabled'] == true;
      approved = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
            title: const Text('确认创建真实任务'),
            content: SizedBox(
              width: 540,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SelectableText(
                      '${draft['title']}\n${draft['description']}\n成果：${draft['expectedOutcome']}\n完成标准：${draft['completionCriteria']}\n日期：${draft['dueDate'] ?? '未设置'}\n优先级：${draft['priority']}\n位置：收集箱\n关联客户：${approval!['customerId'] ?? '无'}\n来源分析：${job!['id']}',
                    ),
                    CheckboxListTile(
                      value: allow,
                      title: const Text('允许本机在我逐项确认后创建任务'),
                      subtitle: const Text('可在此关闭；AI 本身仍没有写入权限。'),
                      onChanged: (v) => update(() => allow = v == true),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: allow ? () => Navigator.pop(ctx, true) : null,
                child: const Text('确认创建任务'),
              ),
            ],
          ),
        ),
      );
      if (approved != true || !mounted) return;
      if (approval['writesEnabled'] != true) {
        try {
          await widget.client.call(
            'PUT',
            'workflows/configuration',
            body: {'taskWritesEnabled': true},
          );
          // Changing permission invalidates prior approval previews; obtain a fresh one.
          approval = await widget.client.call(
            'POST',
            'workflows/actions/preview',
            body: {
              'jobId': job!['id'],
              'actionId': action['id'],
              'expectedVersion': action['version'],
              'draft': draft,
            },
          );
        } catch (e) {
          if (mounted) setState(() => error = aiError(e));
          return;
        }
      }
    }
    if (!mounted) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.client.call(
        'POST',
        'workflows/actions/mutate',
        body: {
          'commandId': const Uuid().v4(),
          'jobId': job!['id'],
          'actionId': action['id'],
          'expectedVersion': action['version'],
          'operation': operation,
          'confirmed': true,
          if (approval != null) 'approvalPreview': approval['approvalPreview'],
        },
      );
      await openResult(job!['id'] as String);
      if (mounted && result['error'] != null) {
        setState(() => error = '创建任务失败：${result['error']}。草稿保留，可修正后重试。');
      }
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> editPriorityRules() async {
    final rules = board?['rules'] as Json? ?? {};
    final labels = {
      'inactiveDays': '重新激活间隔（天）',
      'dueWeight': '约定跟进到期权重',
      'priorityWeight': '人工高优先级权重',
      'inactiveWeight': '长期未联系权重',
    };
    final fields = {
      for (final key in labels.keys)
        key: TextEditingController(
          text: '${rules[key] ?? (key == 'inactiveDays' ? 30 : 10)}',
        ),
    };
    try {
      final okay = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('本地客户优先级规则'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final key in fields.keys)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextField(
                      controller: fields[key],
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: labels[key]),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('保存规则'),
            ),
          ],
        ),
      );
      if (okay != true) return;
      final body = <String, dynamic>{};
      for (final e in fields.entries) {
        final n = int.tryParse(e.value.text);
        if (n == null) throw const AiFailure('INVALID_WORKFLOW');
        body[e.key] = n;
      }
      await widget.client.call('PUT', 'workflows/configuration', body: body);
      final value = await widget.client.call('GET', 'workflows/dashboard');
      if (mounted) setState(() => board = value);
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      for (final field in fields.values) {
        field.dispose();
      }
    }
  }

  Future<void> saveText(String action, String initial, {Json? item}) async {
    if (busy || job == null) return;
    final controller = TextEditingController(text: initial);
    var historical = false;
    try {
      final okay = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
            title: Text(
              action == 'review'
                  ? '确认人工复盘'
                  : action == 'feedback'
                  ? '记录执行反馈'
                  : '保存待验证经验',
            ),
            content: SizedBox(
              width: 600,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      action == 'feedback'
                          ? '记录采纳原因、实际做法、客户反馈、业务结果及有效或无效的原因。完成任务不代表成交或策略有效。'
                          : action == 'review'
                          ? '保存到本次分析的人工复盘，原基础复盘与卡片保持原样。'
                          : '这里只保存候选，仍需到长期记忆中审核。建议和任务完成不能自动成为成功经验。',
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: controller,
                      minLines: 6,
                      maxLines: 14,
                      maxLength: 4000,
                    ),
                    if (action == 'review')
                      CheckboxListTile(
                        value: historical,
                        title: const Text('允许作为历史记录保存；来源变化时不称为最新结论'),
                        onChanged: (v) => update(() => historical = v == true),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('确认保存'),
              ),
            ],
          ),
        ),
      );
      if (okay != true || !mounted) return;
      setState(() {
        busy = true;
        error = null;
      });
      final workflow =
          (jsonDecode(job!['options_json'] as String) as Json)['workflow']
              as Json;
      if (item != null) {
        await widget.client.call(
          'POST',
          'workflows/actions/mutate',
          body: {
            'commandId': const Uuid().v4(),
            'jobId': job!['id'],
            'actionId': item['id'],
            'expectedVersion': item['version'],
            'operation': action,
            'confirmed': true,
            action == 'feedback' ? 'feedback' : 'experience': controller.text,
          },
        );
      } else {
        await widget.client.call(
          'POST',
          'workflows/annotate',
          body: {
            'commandId': const Uuid().v4(),
            'jobId': job!['id'],
            'expectedVersion': workflow['version'],
            'action': action,
            'text': controller.text,
            'confirmed': true,
            'acknowledgeHistorical': historical,
          },
        );
      }
      await openResult(job!['id'] as String);
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      controller.dispose();
      if (mounted) setState(() => busy = false);
    }
  }

  Widget field(
    String title,
    TextEditingController controller, {
    int lines = 1,
  }) => TextField(
    controller: controller,
    minLines: lines,
    maxLines: lines == 1 ? 1 : 8,
    decoration: InputDecoration(labelText: title),
    onChanged: (_) {
      if (preview != null) setState(() => preview = null);
    },
  );

  @override
  Widget build(BuildContext context) {
    Json? workflow;
    if (job != null) {
      workflow =
          (jsonDecode(job!['options_json'] as String? ?? '{}')
                  as Json)['workflow']
              as Json?;
    }
    final result = workflow?['result'] as Json?;
    return Material(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.dashboard ? '今日业务 · AI 工作台' : 'AI 业务工作流',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton.icon(
                  onPressed: () => setState(() => showHistory = !showHistory),
                  icon: const Icon(Icons.history),
                  label: const Text('行动与历史'),
                ),
                TextButton(
                  onPressed: () =>
                      showFlyMemory(context, client: widget.client),
                  child: const Text('长期记忆 / 术语'),
                ),
                TextButton(
                  onPressed: () => showBusinessGlossary(context, widget.client),
                  child: const Text('商务术语'),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          if (busy || running) const LinearProgressIndicator(),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: SelectableText(
                        error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  if (pendingRequestId != null)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () async {
                              try {
                                final value = await widget.client.call(
                                  'GET',
                                  'requests/$pendingRequestId',
                                );
                                if (!mounted) return;
                                setState(() {
                                  job = value;
                                  pendingRequestId = null;
                                  running = [
                                    'queued',
                                    'running',
                                  ].contains(value['status']);
                                });
                                if (running) {
                                  timer = Timer.periodic(
                                    const Duration(milliseconds: 800),
                                    (_) => poll(),
                                  );
                                }
                              } catch (e) {
                                if (mounted) {
                                  setState(
                                    () => error =
                                        '${aiError(e)}；生成结果尚未确认。请用原请求重试查询或提交，不要另建付费请求。',
                                  );
                                }
                              }
                            },
                      child: const Text('查询刚才的请求（避免重复计费）'),
                    ),
                  if (board != null)
                    ExpansionTile(
                      initiallyExpanded: true,
                      title: Text(
                        '今日任务 ${board!['today']['total']} · 逾期 ${board!['overdue']['total']} · 本地查询 ${board!['elapsedMs']}ms',
                      ),
                      subtitle: const Text('打开不调用 AI。优先级来自本地记录，数据缺失单独提示。'),
                      children: [
                        TextButton(
                          onPressed: busy ? null : editPriorityRules,
                          child: const Text('调整本地优先级规则'),
                        ),
                        for (final c
                            in (board!['customers'] as List).cast<Json>())
                          ListTile(
                            dense: true,
                            title: Text(c['name'] as String),
                            subtitle: Text(
                              '${c['classification']} · ${(c['reasons'] as List).join(' · ')}',
                            ),
                            onTap: () => setState(() {
                              object = {
                                'type': 'customer',
                                'id': c['id'],
                                'name': c['name'],
                              };
                              type = 'customer_followup';
                              preview = null;
                            }),
                          ),
                        Text('${board!['customerScope']['note']}'),
                      ],
                    ),
                  if (showHistory) ...[
                    for (final item in history)
                      ListTile(
                        title: Text(
                          '${item['task']} · ${aiStatusLabel(item['status'])}',
                        ),
                        subtitle: Text(
                          '${item['created_at']} · ${item['model']}',
                        ),
                        onTap: running
                            ? null
                            : () async {
                                try {
                                  await openResult(item['id'] as String);
                                } catch (e) {
                                  if (mounted) {
                                    setState(() => error = aiError(e));
                                  }
                                }
                              },
                      ),
                    TextButton(
                      onPressed: () async {
                        offset += 20;
                        final h = await widget.client.call(
                          'POST',
                          'workflows/history',
                          body: {
                            'offset': offset,
                            if (object != null) 'objectId': object!['id'],
                          },
                        );
                        if (mounted) {
                          setState(
                            () => history = (h['items'] as List).cast<Json>(),
                          );
                        }
                      },
                      child: const Text('下一页历史'),
                    ),
                    const Divider(),
                  ],
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 230,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: type,
                          key: ValueKey(type),
                          decoration: const InputDecoration(labelText: '业务场景'),
                          items: businessWorkflows
                              .map(
                                (w) => DropdownMenuItem(
                                  value: w.id,
                                  child: Text(w.label),
                                ),
                              )
                              .toList(),
                          onChanged: running
                              ? null
                              : (v) => setState(() {
                                  type = v!;
                                  setPeriod(
                                    type == 'weekly_review'
                                        ? 'week'
                                        : type == 'monthly_review'
                                        ? 'month'
                                        : 'today',
                                  );
                                  preview = null;
                                  excludedMemories.clear();
                                }),
                        ),
                      ),
                      SizedBox(
                        width: 200,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue: provider?['id'] as String?,
                          key: ValueKey('provider-${provider?['id']}'),
                          decoration: const InputDecoration(labelText: '服务商'),
                          items: providers
                              .map(
                                (p) => DropdownMenuItem(
                                  value: p['id'] as String,
                                  child: Text(p['id'] as String),
                                ),
                              )
                              .toList(),
                          onChanged: running
                              ? null
                              : (id) => setState(() {
                                  provider = providers.firstWhere(
                                    (p) => p['id'] == id,
                                  );
                                  model = provider!['model'] as String?;
                                  preview = null;
                                }),
                        ),
                      ),
                      OutlinedButton(
                        onPressed: running ? null : selectObject,
                        child: Text(
                          object?['name'] as String? ??
                              object?['id'] as String? ??
                              '选择客户 / 产品',
                        ),
                      ),
                      if (object != null && !workflowType(type).customer)
                        TextButton(
                          onPressed: () => setState(() {
                            object = null;
                            preview = null;
                          }),
                          child: const Text('清除对象'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (providers.isEmpty)
                    const Text('请先在设置 → AI 中配置服务商。历史草稿和基础业务仍可使用。'),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(
                        width: 260,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          initialValue:
                              models.any(
                                (m) =>
                                    m['id'] == model &&
                                    m['provider'] == provider?['id'],
                              )
                              ? model
                              : null,
                          key: ValueKey('model-$model-${provider?['id']}'),
                          decoration: const InputDecoration(labelText: '模型'),
                          items: models
                              .where(
                                (m) =>
                                    m['provider'] == provider?['id'] &&
                                    (m['capabilities'] as List).contains(
                                      'textGeneration',
                                    ),
                              )
                              .map(
                                (m) => DropdownMenuItem(
                                  value: m['id'] as String,
                                  child: Text(m['id'] as String),
                                ),
                              )
                              .toList(),
                          onChanged: running
                              ? null
                              : (v) => setState(() {
                                  model = v;
                                  preview = null;
                                }),
                        ),
                      ),
                      SizedBox(width: 150, child: field('目标语言', language)),
                      SizedBox(width: 240, child: field('表达风格 / 沟通模式', style)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  field('目标、客户最新消息或待翻译原文（主动输入）', question, lines: 3),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      SizedBox(width: 180, child: field('开始 YYYY-MM-DD', from)),
                      SizedBox(width: 180, child: field('结束（含当天）', to)),
                      if (type == 'daily_plan')
                        SizedBox(width: 160, child: field('可用分钟（可选）', minutes)),
                      if (type == 'product_matching')
                        SizedBox(
                          width: 230,
                          child: field('本地产品关键词（可选）', productQuery),
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final preset in const {
                        'today': '今天',
                        'week': '本周',
                        'lastWeek': '上周',
                        'month': '本月',
                        'lastMonth': '上月',
                        '30days': '最近30天',
                      }.entries)
                        ActionChip(
                          label: Text(preset.value),
                          onPressed: running
                              ? null
                              : () => setState(() => setPeriod(preset.key)),
                        ),
                      FilterChip(
                        label: const Text('主动使用相关记忆'),
                        selected: useMemory,
                        onSelected: running
                            ? null
                            : (v) => setState(() {
                                useMemory = v;
                                preview = null;
                              }),
                      ),
                      FilterChip(
                        label: const Text('仅客户回复 / 译文'),
                        selected: replyOnly,
                        onSelected: running
                            ? null
                            : (v) => setState(() {
                                replyOnly = v;
                                preview = null;
                              }),
                      ),
                      FilterChip(
                        label: const Text('强制重新生成'),
                        selected: force,
                        onSelected: running
                            ? null
                            : (v) => setState(() {
                                force = v;
                                preview = null;
                              }),
                      ),
                    ],
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      onPressed: busy || running || provider == null
                          ? null
                          : prepare,
                      icon: const Icon(Icons.preview_outlined),
                      label: const Text('查询并预览（不收费）'),
                    ),
                  ),
                  if (preview != null) ...[
                    if (preview!['incremental'] != null)
                      Text(
                        '增量预览：新增 ${preview!['incremental']['newFollowups']} 条跟进；复用 ${preview!['incremental']['unchangedRecordsReused']} 条未变记录的历史摘要。选择“强制重新生成”可使用完整范围。',
                      ),
                    ExpansionTile(
                      title: Text(
                        '发送预览 · ${(preview!['businessPreview'] as Json?)?['recordCount'] ?? 0} 条记录',
                      ),
                      subtitle: Text(
                        '接收方 ${provider?['id']} / $model · 最多一次模型请求',
                      ),
                      children: [
                        SelectableText(
                          const JsonEncoder.withIndent('  ').convert(
                            preview!['businessPreview']?['preview'] ??
                                preview!['preferencesPreview'] ??
                                {},
                          ),
                        ),
                      ],
                    ),
                    for (final m
                        in ((preview!['businessPreview']?['memories'] ??
                                preview!['preferencesPreview']?['memories'] ??
                                [])
                            as List))
                      CheckboxListTile(
                        value: !excludedMemories.contains(m['id']),
                        title: Text(m['title'] as String),
                        subtitle: Text(m['content'] as String),
                        onChanged: (v) {
                          setState(() {
                            if (v == true) {
                              excludedMemories.remove(m['id']);
                            } else {
                              excludedMemories.add(m['id'] as String);
                            }
                          });
                          prepare();
                        },
                      ),
                    if (preview!['active'] != null)
                      const Text('同范围的请求正在生成，已连接该请求，不会重复付费提交。')
                    else if (preview!['noProducts'] == true)
                      const Text('本地没有找到匹配产品，请修改关键词或补充产品资料；不会调用模型或编造产品。')
                    else if (preview!['cached'] != null)
                      const Text('已打开适用的已有分析，没有调用模型；强制重做需重新预览。')
                    else
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton(
                          onPressed: busy || running ? null : generate,
                          child: const Text('确认并生成草稿'),
                        ),
                      ),
                  ],
                  if (job != null) ...[
                    const Divider(height: 32),
                    Text(
                      '${aiStatusLabel(job!['status'])} · ${job!['provider']} / ${job!['model']}',
                    ),
                    Text(
                      '${aiUsageLabel(job!['usage_json'])} · 费用 ${job!['cost'] ?? '未知'} ${job!['currency'] ?? ''}',
                    ),
                    if (job!['error'] != null) Text(aiError(job!['error']!)),
                    if (running)
                      TextButton(
                        onPressed: () => widget.client.call(
                          'POST',
                          'requests/${job!['id']}/cancel',
                        ),
                        child: const Text('停止生成'),
                      ),
                    if (result != null) ...[
                      if (result['summary'] != '')
                        SelectableText(result['summary'] as String),
                      if (workflow?['review'] != null)
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: SelectableText(
                              '已确认人工复盘 · ${workflow!['review']['confirmedAt']}\n${workflow['review']['text']}',
                            ),
                          ),
                        ),
                      if ([
                        'daily_review',
                        'weekly_review',
                        'monthly_review',
                        'sales_goal_review',
                        'sales_coach',
                      ].contains(workflow?['workflowType']))
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            onPressed: busy
                                ? null
                                : () => saveText(
                                    'review',
                                    workflow?['review']?['text'] as String? ??
                                        '${result['summary']}\n${(result['sections'] as List).map((s) => '${s['title']}：${s['content']}').join('\n')}',
                                  ),
                            icon: const Icon(Icons.edit_note),
                            label: const Text('编辑并确认复盘'),
                          ),
                        ),
                      for (final section
                          in (result['sections'] as List).cast<Json>())
                        ExpansionTile(
                          initiallyExpanded: true,
                          title: Text(
                            '${section['title']} · ${section['kind']}',
                          ),
                          children: [
                            SelectableText(section['content'] as String),
                          ],
                        ),
                      if (result['reply'] != '')
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  '对外回复草稿',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                SelectableText(result['reply'] as String),
                                for (final check
                                    in workflow?['checks'] as List? ?? [])
                                  Text(
                                    check['message'] as String,
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .error,
                                    ),
                                  ),
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: TextButton.icon(
                                    onPressed: () => Clipboard.setData(
                                      ClipboardData(
                                        text: result['reply'] as String,
                                      ),
                                    ),
                                    icon: const Icon(Icons.copy),
                                    label: const Text('复制对外草稿'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      buildActions(workflow!),
                      for (final text in result['experience'] as List? ?? [])
                        ListTile(
                          title: Text('经验建议：$text'),
                          subtitle: const Text('尚未证明有效，不自动确认'),
                          trailing: TextButton(
                            onPressed: busy
                                ? null
                                : () => saveText('experience', text as String),
                            child: const Text('审核后存为候选'),
                          ),
                        ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget buildActions(Json workflow) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SwitchListTile(
        value: writesEnabled,
        title: const Text('允许本机在逐项确认后创建任务'),
        subtitle: const Text('关闭后仍可查看草稿、拒绝建议和使用原任务管理。'),
        onChanged: busy
            ? null
            : (v) async {
                try {
                  await widget.client.call(
                    'PUT',
                    'workflows/configuration',
                    body: {'taskWritesEnabled': v},
                  );
                  if (mounted) setState(() => writesEnabled = v);
                } catch (e) {
                  if (mounted) setState(() => error = aiError(e));
                }
              },
      ),
      for (final action in (workflow['actions'] as List? ?? []).cast<Json>())
        Card(
          child: ListTile(
            title: Text(action['draft']['title'] as String),
            subtitle: Text(
              '${action['draft']['expectedOutcome']} · ${action['state']}',
            ),
            trailing: Wrap(
              children: [
                if (['proposed', 'failed'].contains(action['state'])) ...[
                  TextButton(
                    onPressed: busy || running
                        ? null
                        : () => act(action, 'reject'),
                    child: const Text('拒绝'),
                  ),
                  FilledButton(
                    onPressed: busy || running
                        ? null
                        : () => act(action, 'execute'),
                    child: const Text('编辑并采纳'),
                  ),
                ],
                if (action['taskId'] != null)
                  Text(
                    '任务：${(linkedTasks[action['id']] as Json?)?['status'] ?? action['taskId']}',
                  ),
                if (action['taskId'] != null)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => saveText(
                            'feedback',
                            action['feedback'] as String? ?? '',
                            item: action,
                          ),
                    child: const Text('执行反馈'),
                  ),
                if (action['feedback'] != null)
                  TextButton(
                    onPressed: busy || action['memoryId'] != null
                        ? null
                        : () => saveText(
                            'experience',
                            '${action['draft']['title']}\n实际反馈：${action['feedback']}\n尚需验证：',
                            item: action,
                          ),
                    child: const Text('经验候选'),
                  ),
              ],
            ),
          ),
        ),
    ],
  );
}
