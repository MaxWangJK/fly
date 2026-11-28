import '../../../l10n/fly_localizations.dart';

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../../core/ai/ai_types.dart';
import '../../../core/ai/business/business_access.dart';
import '../../../core/ai/business/business_tools.dart';
import 'ai_client.dart';
import 'ai_memory_panel.dart';

const _templateLabels = <String, String>{
  'customer': '客户基础分析',
  'intent': '采购意向分析',
  'followup': '客户跟进建议',
  'negotiation': '谈判策略',
  'development': '客户开发情况',
  'tasks': '任务完成情况',
  'priorities': '任务优先级建议',
  'efficiency': '工作效率',
  'work': '工作记录总结',
  'product': '产品资料总结',
  'comparison': '产品参数比较',
  'sales': '销售数据分析',
};
const _choiceLabels = <String, String>{
  'open': '待完成',
  'completed': '已完成',
  'none': '无',
  'low': '低',
  'medium': '中',
  'high': '高',
  'product': '产品主档',
  'cargo': '装柜货物',
  'created_desc': '创建时间倒序',
  'followup_asc': '最近跟进时间升序',
};

const _parameterLabels = <String, String>{
  'dateField': '日期口径',
  'query': '名称或关键词',
  'country': '国家（按已存名称）',
  'status': '状态',
  'category': '客户级别',
  'priority': '优先级',
  'tag': '标签名称',
  'due': '仅到期需跟进',
  'sort': '排序',
  'from': '开始日期（YYYY-MM-DD）',
  'to': '结束日期（含当天）',
  'otherFrom': '对比开始日期',
  'otherTo': '对比结束日期',
  'days': '未跟进天数',
  'id': '记录 ID（可用选择对象填写）',
  'otherId': '另一个产品 ID',
  'customerId': '客户 ID',
  'listId': '清单 ID',
  'limit': '每页数量（1–50）',
  'offset': '跳过记录数',
  'kind': '资料类型',
};

/// Lazy loading keeps ordinary AI settings independent of business access.
class AiBusinessSettings extends StatefulWidget {
  const AiBusinessSettings({
    super.key,
    required this.client,
    required this.providers,
  });
  final AiClient client;
  final List<Json> providers;
  @override
  State<AiBusinessSettings> createState() => _AiBusinessSettingsState();
}

class _AiBusinessSettingsState extends State<AiBusinessSettings> {
  Json? value;
  String? error;
  bool busy = false;
  Future<void> load() async {
    try {
      final result = await widget.client.call('GET', 'business/configuration');
      if (mounted) {
        setState(() {
          value = result;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    }
  }

  Future<void> save(Json body) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final result = await widget.client.call(
        'PUT',
        'business/configuration',
        body: body,
      );
      if (mounted) setState(() => value = result);
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> editTemplate(String key) async {
    final edit = TextEditingController(
      text:
          ((value?['templates'] as Map?)?[key] ??
                  businessAnalysisTemplates[key])
              as String,
    );
    try {
      final result = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(context.systemCopy('编辑业务分析模板')),
          content: SizedBox(
            width: 580,
            child: TextField(
              controller: edit,
              minLines: 4,
              maxLines: 12,
              maxLength: 8000,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(context.systemCopy('取消')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, edit.text),
              child: Text(context.systemCopy('保存新版本')),
            ),
          ],
        ),
      );
      if (result != null) {
        await save({
          'templates': {...?value?['templates'] as Json?, key: result},
        });
      }
    } finally {
      edit.dispose();
    }
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: Text(context.systemCopy('业务数据权限与分析模板')),
    subtitle: Text(context.systemCopy('默认关闭；按服务商和接口分别授权，家庭财务永不包含')),
    onExpansionChanged: (open) {
      if (open && value == null) load();
    },
    children: [
      if (error != null) Text(context.systemCopy(error!)),
      if (busy) const LinearProgressIndicator(),
      if (value != null) ...[
        Padding(
          padding: EdgeInsets.all(12),
          child: Text(
            context.systemCopy(
              '开启即持续允许此接收方查询并在你主动分析时接收所选类别。备注、跟进和复盘可能含私人信息，请检查预览。撤销不能撤回第三方已接收的数据。',
            ),
          ),
        ),
        for (final c in [
          <String, dynamic>{'id': 'local', 'baseUrl': 'local'},
          ...widget.providers,
        ])
          ExpansionTile(
            title: Text(c['id'] == 'local' ? '仅本地查询（不调用 AI）' : '${c['id']}'),
            subtitle: Text(c['baseUrl'] as String),
            children: [
              for (final permission in businessPermissions.entries)
                CheckboxListTile(
                  dense: true,
                  title: Text(permission.value),
                  value: _granted(c).contains(permission.key),
                  onChanged: busy
                      ? null
                      : (v) async {
                          if (v == true && c['id'] != 'local') {
                            final agreed = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: Text(context.systemCopy('授权此数据类别')),
                                content: Text(
                                  '${permission.value}\n接收方：${c['id']} · ${c['baseUrl']}\n之后可随时关闭；新地址不会继承授权。',
                                ),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.pop(ctx, false),
                                    child: Text(context.systemCopy('取消')),
                                  ),
                                  FilledButton(
                                    onPressed: () => Navigator.pop(ctx, true),
                                    child: Text(context.systemCopy('允许')),
                                  ),
                                ],
                              ),
                            );
                            if (agreed != true) return;
                          }
                          final allowed = _granted(c);
                          if (v == true) {
                            allowed.add(permission.key);
                          } else {
                            allowed.remove(permission.key);
                          }
                          await save({
                            'provider': c['id'],
                            'baseUrl': c['baseUrl'],
                            'permissions': allowed.toList(),
                          });
                        },
                ),
            ],
          ),
        SwitchListTile(
          title: Text(context.systemCopy('保留分析上下文快照')),
          subtitle: Text(
            context.systemCopy('关闭后仍保存来源、指纹、问题与结果；历史正文不会自动用于下一次请求'),
          ),
          value: value!['retainContext'] != false,
          onChanged: busy ? null : (v) => save({'retainContext': v}),
        ),
        ExpansionTile(
          title: Text(context.systemCopy('业务分析模板（固定安全规则不可覆盖）')),
          children: [
            for (final t in businessAnalysisTemplates.entries)
              ListTile(
                title: Text(
                  context.systemCopy(_templateLabels[t.key] ?? t.key),
                ),
                subtitle: Text(
                  ((value!['templates'] as Map?)?[t.key] ?? t.value) as String,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: context.systemCopy('编辑模板'),
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: busy ? null : () => editTemplate(t.key),
                ),
              ),
          ],
        ),
      ],
    ],
  );
  Set<String> _granted(Json c) {
    final key = BusinessAccess.target(
      AiProviderConfig(id: c['id'] as String, baseUrl: c['baseUrl'] as String),
    );
    return (((value?['grants'] as Map?)?[key] as Map?)?['permissions']
                as List? ??
            [])
        .cast<String>()
        .toSet();
  }
}

Future<Json?> selectBusinessObject(
  BuildContext context,
  AiClient client,
  Json target, {
  String? type,
}) => showDialog<Json>(
  context: context,
  builder: (_) => _ObjectPicker(client: client, target: target, type: type),
);

class _ObjectPicker extends StatefulWidget {
  const _ObjectPicker({required this.client, required this.target, this.type});
  final String? type;
  final AiClient client;
  final Json target;
  @override
  State<_ObjectPicker> createState() => _ObjectPickerState();
}

class _ObjectPickerState extends State<_ObjectPicker> {
  final search = TextEditingController();
  String type = 'customer';
  List<Json> items = [];
  String? error;
  bool busy = false;
  int offset = 0;
  bool more = false;
  @override
  void initState() {
    super.initState();
    type = widget.type ?? 'customer';
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> query({bool next = false}) async {
    setState(() {
      busy = true;
      error = null;
      if (!next) offset = 0;
    });
    try {
      final tool = {
        'customer': 'search_customers',
        'task': 'search_tasks',
        'product': 'search_products',
      }[type]!;
      final result = await widget.client.call(
        'POST',
        'business/preview',
        body: {
          ...widget.target,
          'question': '选择分析对象',
          'template': 'customer',
          'calls': [
            {
              'tool': tool,
              'parameters': {
                if (search.text.trim().isNotEmpty) 'query': search.text.trim(),
                'limit': 20,
                'offset': offset,
              },
            },
          ],
        },
      );
      if (!mounted) return;
      final section = ((result['preview'] as Json)['results'] as List)
          .cast<Json>()
          .firstOrNull;
      setState(() {
        items = (section?['items'] as List? ?? []).cast<Json>();
        more = section?['nextOffset'] != null;
      });
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.systemCopy('选择业务对象')),
    content: SizedBox(
      width: 580,
      height: 480,
      child: Column(
        children: [
          if (widget.type == null)
            DropdownButton<String>(
              value: type,
              items: [
                DropdownMenuItem(
                  value: 'customer',
                  child: Text(context.systemCopy('客户')),
                ),
                DropdownMenuItem(
                  value: 'task',
                  child: Text(context.systemCopy('任务')),
                ),
                DropdownMenuItem(
                  value: 'product',
                  child: Text(context.systemCopy('产品与装柜货物')),
                ),
              ],
              onChanged: busy
                  ? null
                  : (v) => setState(() {
                      type = v!;
                      items = [];
                      offset = 0;
                    }),
            ),
          TextField(
            controller: search,
            decoration: InputDecoration(
              labelText: context.systemCopy('输入名称；只在授权类别内查找'),
            ),
            onSubmitted: (_) => query(),
          ),
          TextButton(
            onPressed: busy ? null : query,
            child: Text(context.systemCopy('查找')),
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(context.systemCopy(error!)),
          Expanded(
            child: ListView(
              children: [
                for (final item in items)
                  ListTile(
                    title: Text(
                      (item['name'] ?? item['title'] ?? item['id']) as String,
                    ),
                    subtitle: Text(
                      '${item['country'] ?? item['kind'] ?? ''} · ${item['id']}',
                    ),
                    onTap: busy
                        ? null
                        : () => Navigator.pop(context, <String, dynamic>{
                            'type': type,
                            'id': item['id'],
                            if (type == 'product') 'kind': item['kind'],
                          }),
                  ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: busy || offset == 0
                    ? null
                    : () {
                        offset = (offset - 20).clamp(0, 100000);
                        query(next: true);
                      },
                child: Text(context.systemCopy('上一页')),
              ),
              TextButton(
                onPressed: busy || !more
                    ? null
                    : () {
                        offset += 20;
                        query(next: true);
                      },
                child: Text(context.systemCopy('下一页')),
              ),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.systemCopy('关闭')),
      ),
    ],
  );
}

Future<Json?> prepareBusinessScope(
  BuildContext context,
  AiClient client,
  Json target,
  String question, {
  Json? object,
  int contextBytes = BusinessAccess.maxBytes,
  String? model,
}) => showDialog<Json>(
  context: context,
  builder: (_) => _ScopeDialog(
    client: client,
    target: target,
    question: question,
    object: object,
    contextBytes: contextBytes,
    model: model,
  ),
);

class _ScopeDialog extends StatefulWidget {
  const _ScopeDialog({
    required this.client,
    required this.target,
    required this.question,
    this.object,
    required this.contextBytes,
    this.model,
  });
  final AiClient client;
  final Json target;
  final String question;
  final Json? object;
  final int contextBytes;
  final String? model;
  @override
  State<_ScopeDialog> createState() => _ScopeDialogState();
}

class _ScopeDialogState extends State<_ScopeDialog> {
  bool useMemory = false;
  final excludedMemories = <String>{};
  final calls = <_CallForm>[];
  String template = 'customer';
  Json? preview;
  bool previewDirty = false;
  final excludedSources = <String, Json>{};
  String? error, queryId;
  bool busy = false;
  String? intentRequest;
  @override
  void initState() {
    super.initState();
    final intent = resolveBusinessIntent(
      widget.question,
      DateTime.now(),
      object: widget.object,
    );
    for (final c in (intent['calls'] as List).cast<Json>()) {
      calls.add(
        _CallForm(businessTool(c['tool'] as String), c['parameters'] as Json),
      );
    }
    if (calls.isEmpty) {
      calls.add(_CallForm(businessTools.first, {}, selected: false));
    }
    final name = calls.first.tool.name;
    template = name.contains('task')
        ? 'tasks'
        : name.contains('product')
        ? 'product'
        : name.contains('work')
        ? 'work'
        : name.contains('sales')
        ? 'sales'
        : 'customer';
  }

  @override
  void dispose() {
    if (intentRequest != null) {
      widget.client.call('POST', 'requests/$intentRequest/cancel').ignore();
    }
    for (final c in calls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> query() async {
    setState(() {
      busy = true;
      error = null;
      preview = null;
      queryId = const Uuid().v4();
    });
    try {
      final p = await widget.client.call(
        'POST',
        'business/preview',
        body: {
          ...widget.target,
          'queryId': queryId,
          'question': widget.question,
          'template': template,
          'contextBytes': widget.contextBytes,
          'calls': calls.map((c) => c.value()).toList(),
          'excludedSources': excludedSources.values.toList(),
          if (useMemory) 'useMemory': true,
          if (useMemory) 'excludedMemories': excludedMemories.toList(),
          if (useMemory && widget.object != null) 'object': widget.object,
        },
      );
      if (mounted) {
        setState(() {
          preview = p;
          previewDirty = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> planWithModel({bool recover = false}) async {
    if (!recover) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(context.systemCopy('让模型辅助理解问题')),
          content: Text(
            '仅发送本次问题和已授权的工具定义至 ${widget.target['provider']} · ${widget.target['baseUrl']}，不发送业务记录。最多生成 1024 Token，可能计费。结果经本机校验并由你预览，不直接执行。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.systemCopy('取消')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.systemCopy('解析问题')),
            ),
          ],
        ),
      );
      if (yes != true || !mounted) return;
    }
    setState(() {
      busy = true;
      error = null;
      preview = null;
    });
    try {
      Json job;
      if (!recover) {
        intentRequest = const Uuid().v4();
        job = await widget.client.call(
          'POST',
          'requests',
          body: {
            'requestId': intentRequest,
            'provider': widget.target['provider'],
            'model': widget.model,
            'task': 'business_intent',
            'input': widget.question,
            'stream': false,
            'options': {'timeoutSeconds': 60},
            'consent': {...widget.target, 'attachments': [], 'history': false},
          },
        );
      } else {
        job = await widget.client.call('GET', 'requests/$intentRequest');
      }
      final deadline = DateTime.now().add(const Duration(seconds: 75));
      while (mounted &&
          ['queued', 'running'].contains(job['status']) &&
          DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        if (!mounted) return;
        job = await widget.client.call('GET', 'requests/$intentRequest');
      }
      if (!mounted) return;
      if (job['status'] != 'succeeded') {
        if (!['queued', 'running'].contains(job['status'])) {
          intentRequest = null;
        }
        throw AiFailure(job['error'] as String? ?? 'TIMEOUT');
      }
      final parsed = await widget.client.call(
        'GET',
        'business/intents/$intentRequest',
      );
      intentRequest = null;
      if (!mounted) return;
      final proposed = (parsed['calls'] as List).cast<Json>();
      if (proposed.isEmpty) {
        setState(() => error = '请补充范围：${parsed['clarification']}');
        return;
      }
      setState(() {
        for (final c in calls) {
          c.dispose();
        }
        calls
          ..clear()
          ..addAll(
            proposed.map(
              (c) => _CallForm(
                businessTool(c['tool'] as String),
                c['parameters'] as Json,
              ),
            ),
          );
      });
    } catch (e) {
      if (e is AiFailure ||
          e.toString().contains('BUDGET_CONFIRMATION_REQUIRED')) {
        intentRequest = null;
      }
      if (mounted) setState(() => error = '${aiError(e)} 请手动选择范围；不会自动重试。');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.systemCopy('本次业务范围')),
    content: SizedBox(
      width: 780,
      height: 560,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '查询接收方：${widget.target['provider']} · ${widget.target['baseUrl']}\n查询在本机执行；此步骤不调用 AI。可移除整个查询，再重新预览。',
            ),
            const SizedBox(height: 12),
            if (widget.target['provider'] != 'local')
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.systemCopy('使用相关长期记忆')),
                subtitle: Text(
                  context.systemCopy('仅使用已确认且来源有效的记忆，需要接收方的记忆及来源类别权限。'),
                ),
                value: useMemory,
                onChanged: busy
                    ? null
                    : (v) => setState(() {
                        useMemory = v ?? false;
                        preview = null;
                        excludedMemories.clear();
                      }),
              ),
            if (widget.target['provider'] == 'deepseek' &&
                widget.model != null &&
                intentRequest == null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: busy ? null : planWithModel,
                  icon: const Icon(Icons.auto_awesome_outlined),
                  label: Text(context.systemCopy('AI 辅助选择范围（可选，可能计费）')),
                ),
              ),
            if (intentRequest != null)
              TextButton(
                onPressed: busy ? null : () => planWithModel(recover: true),
                child: Text(context.systemCopy('查询上次解析状态，避免重复计费')),
              ),
            for (var i = 0; i < calls.length; i++) _callEditor(i),
            if (calls.length < BusinessAccess.maxCalls)
              TextButton.icon(
                onPressed: busy
                    ? null
                    : () => setState(() {
                        calls.add(
                          _CallForm(businessTools.first, {}, selected: false),
                        );
                        preview = null;
                      }),
                icon: const Icon(Icons.add),
                label: Text(context.systemCopy('增加一个数据范围')),
              ),
            DropdownButtonFormField<String>(
              initialValue: template,
              decoration: InputDecoration(
                labelText: context.systemCopy('分析方向'),
              ),
              items: [
                for (final t in businessAnalysisTemplates.keys)
                  DropdownMenuItem(
                    value: t,
                    child: Text(context.systemCopy(_templateLabels[t] ?? t)),
                  ),
              ],
              onChanged: busy
                  ? null
                  : (v) => setState(() {
                      template = v!;
                      preview = null;
                    }),
            ),
            if (busy) const LinearProgressIndicator(),
            if (error != null)
              Text(
                context.systemCopy(error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (preview != null) ...[
              if (preview!['memoryUpdateCheck'] != null)
                TextButton(
                  onPressed: () => showFlyMemory(
                    context,
                    client: widget.client,
                    subject: widget.object,
                  ),
                  child: Text(
                    context.systemCopy('已检查本地变化：查看记忆状态并选择更新（此处不自动调用AI）'),
                  ),
                ),
              if (preview!['memories'] is List) ...[
                Text(
                  context.l10n.systemFormat('本次使用 {count} 条长期记忆', {
                    'count': (preview!['memories'] as List).length,
                  }),
                ),
                for (final memory
                    in (preview!['memories'] as List).cast<Json>())
                  CheckboxListTile(
                    title: Text(memory['title'] as String),
                    subtitle: Text(
                      '${memory['content']}\n${memory['knowledgeType'] == 'inference' ? '人工确认的推断，非已证实事实' : '已人工确认'}',
                    ),
                    value: !excludedMemories.contains(memory['id']),
                    onChanged: busy
                        ? null
                        : (v) => setState(() {
                            if (v == true) {
                              excludedMemories.remove(memory['id']);
                            } else {
                              excludedMemories.add(memory['id'] as String);
                            }
                            previewDirty = true;
                          }),
                  ),
                if (preview!['combinedPreview'] != null)
                  ExpansionTile(
                    title: Text(context.systemCopy('查看业务与记忆的合并内容')),
                    children: [
                      SelectableText(
                        const JsonEncoder.withIndent('  ')
                            .convert(preview!['combinedPreview']),
                      ),
                    ],
                  ),
              ],
              Text(
                '${preview!['recordCount']} 条记录 · ${preview!['bytes']} 字节（Token预算采用保守字节上界）\n${preview!['truncated'] == true ? '已省略部分结果，请缩小范围或翻页。' : '当前返回记录已完整保留。'}\n敏感类别：${preview!['sensitive'] == true ? '包含，请核对' : '未选'} · 附件正文：无',
              ),
              ExpansionTile(
                title: Text(context.systemCopy('选择本次使用的记录')),
                children: [
                  for (final section
                      in ((preview!['preview'] as Json)['results'] as List)
                          .cast<Json>())
                    for (final source
                        in (section['sources'] as List).cast<Json>())
                      CheckboxListTile(
                        dense: true,
                        title: Text('${source['module']} · ${source['id']}'),
                        value: !excludedSources.containsKey(
                          '${source['module']}:${source['id']}',
                        ),
                        onChanged: busy
                            ? null
                            : (v) => setState(() {
                                final key =
                                    '${source['module']}:${source['id']}';
                                if (v == true) {
                                  excludedSources.remove(key);
                                } else {
                                  excludedSources[key] = {
                                    'module': source['module'],
                                    'id': source['id'],
                                  };
                                }
                                previewDirty = true;
                              }),
                      ),
                  for (final e in excludedSources.entries)
                    ListTile(
                      dense: true,
                      title: Text(
                        context.l10n.systemFormat('已排除：{name}', {
                          'name': e.key,
                        }),
                      ),
                      trailing: TextButton(
                        onPressed: busy
                            ? null
                            : () => setState(() {
                                excludedSources.remove(e.key);
                                previewDirty = true;
                              }),
                        child: Text(context.systemCopy('恢复')),
                      ),
                    ),
                  if (previewDirty)
                    Text(context.systemCopy('范围已修改，请重新查询并预览，确认排除后的实际内容。')),
                ],
              ),
              ExpansionTile(
                title: Text(context.systemCopy('查看将使用的完整业务内容与来源')),
                children: [
                  SelectableText(
                    const JsonEncoder.withIndent('  ')
                        .convert(preview!['preview']),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () {
          if (queryId != null) {
            widget.client.call('DELETE', 'business/queries/$queryId').ignore();
          }
          Navigator.pop(context);
        },
        child: Text(context.systemCopy('取消')),
      ),
      TextButton(
        onPressed: busy || calls.any((c) => !c.selected) ? null : query,
        child: Text(context.systemCopy('查询并预览')),
      ),
      FilledButton(
        onPressed: busy || preview == null || previewDirty
            ? null
            : () => Navigator.pop(context, preview),
        child: Text(context.systemCopy('使用此范围')),
      ),
    ],
  );
  Widget _callEditor(int index) {
    final form = calls[index];
    return Card(
      key: ObjectKey(form),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: form.selected ? form.tool.name : null,
                    hint: Text(context.systemCopy('请选择本次业务范围')),
                    items: [
                      for (final t in businessTools)
                        DropdownMenuItem(value: t.name, child: Text(t.label)),
                    ],
                    onChanged: busy
                        ? null
                        : (v) => setState(() {
                            form.dispose();
                            calls[index] = _CallForm(businessTool(v!), {});
                            preview = null;
                          }),
                  ),
                ),
                IconButton(
                  tooltip: context.systemCopy('移除此数据范围'),
                  onPressed: busy || calls.length == 1
                      ? null
                      : () => setState(() {
                          calls.removeAt(index).dispose();
                          preview = null;
                        }),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
              ],
            ),
            if (form.selected &&
                form.controllers.containsKey('id') &&
                !form.tool.name.contains('orders'))
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.search),
                  label: Text(context.systemCopy('查找并选择记录')),
                  onPressed: busy
                      ? null
                      : () async {
                          final type = form.tool.name.contains('product')
                              ? 'product'
                              : form.tool.name.contains('task')
                              ? 'task'
                              : 'customer';
                          final o = await selectBusinessObject(
                            context,
                            widget.client,
                            widget.target,
                            type: type,
                          );
                          if (mounted && o != null) {
                            setState(() {
                              form.controllers['id']!.text = o['id'] as String;
                              if (form.tool.parameters.containsKey('kind')) {
                                form.enums['kind'] = o['kind'] as String?;
                              }
                              preview = null;
                            });
                          }
                        },
                ),
              ),
            if (form.selected && form.tool.note.isNotEmpty)
              Text(
                form.tool.note,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (form.selected)
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  for (final p in form.tool.parameters.entries)
                    SizedBox(
                      width: 220,
                      child: p.value == 'bool'
                          ? CheckboxListTile(
                              title: Text(
                                context.systemCopy(
                                  _parameterLabels[p.key] ?? p.key,
                                ),
                              ),
                              value: form.booleans[p.key] == true,
                              onChanged: busy
                                  ? null
                                  : (v) => setState(() {
                                      form.booleans[p.key] = v == true;
                                      preview = null;
                                    }),
                            )
                          : p.value.contains('|')
                          ? DropdownButtonFormField<String>(
                              initialValue: form.enums[p.key],
                              decoration: InputDecoration(
                                labelText: _parameterLabels[p.key] ?? p.key,
                              ),
                              items: [
                                DropdownMenuItem(
                                  value: '',
                                  child: Text(context.systemCopy('不限')),
                                ),
                                for (final v in p.value.split('|'))
                                  DropdownMenuItem(
                                    value: v,
                                    child: Text(
                                      context.systemCopy(_choiceLabels[v] ?? v),
                                    ),
                                  ),
                              ],
                              onChanged: busy
                                  ? null
                                  : (v) => setState(() {
                                      form.enums[p.key] = v;
                                      preview = null;
                                    }),
                            )
                          : TextField(
                              controller: form.controllers[p.key],
                              enabled: !busy,
                              decoration: InputDecoration(
                                labelText:
                                    '${_parameterLabels[p.key] ?? p.key}${form.tool.required.contains(p.key) ? ' *' : ''}',
                              ),
                              keyboardType:
                                  ['int', 'offset', 'days'].contains(p.value)
                                  ? TextInputType.number
                                  : TextInputType.text,
                              onChanged: (_) {
                                if (preview != null) {
                                  setState(() => preview = null);
                                }
                              },
                            ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _CallForm {
  _CallForm(this.tool, Json parameters, {this.selected = true}) {
    for (final p in tool.parameters.entries) {
      if (p.value == 'bool') {
        booleans[p.key] = parameters[p.key] == true;
      } else if (p.value.contains('|')) {
        enums[p.key] = parameters[p.key] as String?;
      } else {
        controllers[p.key] = TextEditingController(
          text: parameters[p.key]?.toString() ?? '',
        );
      }
    }
  }
  final BusinessTool tool;
  final bool selected;
  final controllers = <String, TextEditingController>{};
  final booleans = <String, bool>{};
  final enums = <String, String?>{};
  Json value() => {
    'tool': tool.name,
    'parameters': {
      for (final p in controllers.entries)
        if (p.value.text.trim().isNotEmpty)
          p.key: ['int', 'offset', 'days'].contains(tool.parameters[p.key])
              ? int.parse(p.value.text.trim())
              : p.value.text.trim(),
      for (final p in booleans.entries)
        if (p.value) p.key: p.value,
      for (final p in enums.entries)
        if (p.value?.isNotEmpty == true) p.key: p.value,
    },
  };
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
  }
}

Future<void> showBusinessAnalysis(
  BuildContext context,
  AiClient client,
  String id, {
  ValueChanged<Json>? onOpenSource,
}) async {
  try {
    final result = await client.call('GET', 'business/analyses/$id');
    if (!context.mounted) return;
    final job = result['job'] as Json, meta = result['business'] as Json;
    final note = TextEditingController(text: meta['note'] as String? ?? '');
    var confirmed = meta['confirmed'] == true;
    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setState) => AlertDialog(
            title: Text(context.systemCopy('本地业务分析与来源')),
            content: SizedBox(
              width: 780,
              height: 570,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${job['provider']} · ${job['model']} · ${aiStatusLabel(job['status'], localize: context.systemCopy)}\n来源${result['validForReuse'] == true ? '与当前数据一致' : '已变更、已删除或权限已撤销，仅供历史参考'}；打开历史不调用 AI。',
                    ),
                    Text(
                      '${context.systemCopy('用量：')}${aiUsageLabel(job['usage_json'], localize: context.systemCopy)} · 费用：${job['cost'] ?? '未知'} ${job['currency'] ?? ''}',
                    ),
                    SelectableText(job['content'] as String? ?? ''),
                    if (onOpenSource != null)
                      Wrap(
                        children: [
                          for (final source
                              in (meta['sources'] as List? ?? []).cast<Json>())
                            if (source['aggregate'] != true &&
                                (source['customerId'] != null ||
                                    {
                                      'customers',
                                      'tasks',
                                    }.contains(source['module'])))
                              TextButton.icon(
                                icon: const Icon(Icons.open_in_new, size: 14),
                                label: Text(
                                  '${source['module']} · ${source['id']}',
                                ),
                                onPressed: result['validForReuse'] != true
                                    ? null
                                    : () {
                                        Navigator.pop(ctx);
                                        onOpenSource(source);
                                      },
                              ),
                        ],
                      ),
                    ExpansionTile(
                      title: Text(context.systemCopy('来源、范围与快照')),
                      children: [
                        SelectableText(
                          const JsonEncoder.withIndent('  ').convert(meta),
                        ),
                      ],
                    ),
                    TextField(
                      controller: note,
                      maxLength: 4000,
                      decoration: InputDecoration(
                        labelText: context.systemCopy('人工备注'),
                      ),
                    ),
                    CheckboxListTile(
                      title: Text(context.systemCopy('我已核对这份分析')),
                      value: confirmed,
                      onChanged: (v) => setState(() => confirmed = v == true),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Clipboard.setData(
                  ClipboardData(text: job['content'] as String? ?? ''),
                ),
                child: Text(context.systemCopy('复制内容')),
              ),
              TextButton(
                onPressed: () =>
                    showFlyMemory(ctx, client: client, analysisId: id),
                child: Text(context.systemCopy('从此分析提取记忆')),
              ),
              TextButton(
                onPressed: () async {
                  final yes = await showDialog<bool>(
                    context: ctx,
                    builder: (confirm) => AlertDialog(
                      title: Text(context.systemCopy('删除此分析？')),
                      content: Text(
                        context.systemCopy('仅删除本地分析及对应消息，保留无正文的用量凭证。'),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(confirm, false),
                          child: Text(context.systemCopy('取消')),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(confirm, true),
                          child: Text(context.systemCopy('删除')),
                        ),
                      ],
                    ),
                  );
                  if (yes != true) return;
                  try {
                    await client.call('DELETE', 'business/analyses/$id');
                    if (ctx.mounted) Navigator.pop(ctx);
                  } catch (e) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text(context.systemCopy(aiError(e)))),
                      );
                    }
                  }
                },
                child: Text(context.systemCopy('删除分析')),
              ),
              FilledButton(
                onPressed: () async {
                  try {
                    await client.call(
                      'PUT',
                      'business/analyses/$id',
                      body: {'note': note.text, 'confirmed': confirmed},
                    );
                    if (ctx.mounted) Navigator.pop(ctx);
                  } catch (e) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text(context.systemCopy(aiError(e)))),
                      );
                    }
                  }
                },
                child: Text(context.systemCopy('保存并关闭')),
              ),
            ],
          ),
        ),
      );
    } finally {
      note.dispose();
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.systemCopy(aiError(e)))));
    }
  }
}

Future<void> showBusinessAnalysisHistory(
  BuildContext context,
  AiClient client, {
  ValueChanged<Json>? onOpenSource,
}) => showDialog<void>(
  context: context,
  builder: (_) => _AnalysisHistory(client: client, onOpenSource: onOpenSource),
);

class _AnalysisHistory extends StatefulWidget {
  const _AnalysisHistory({required this.client, this.onOpenSource});
  final AiClient client;
  final ValueChanged<Json>? onOpenSource;
  @override
  State<_AnalysisHistory> createState() => _AnalysisHistoryState();
}

class _AnalysisHistoryState extends State<_AnalysisHistory> {
  List<Json> items = [];
  int offset = 0;
  bool more = false, busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    Future.microtask(load);
  }

  Future<void> load() async {
    setState(() => busy = true);
    try {
      final r = await widget.client.call(
        'POST',
        'business/analyses',
        body: {'offset': offset, 'limit': 20},
      );
      if (mounted) {
        setState(() {
          items = (r['items'] as List).cast<Json>();
          more = r['nextOffset'] != null;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.systemCopy('业务分析历史（仅本机）')),
    content: SizedBox(
      width: 680,
      height: 480,
      child: Column(
        children: [
          Text(context.systemCopy('打开历史不调用模型；重新分析需主动选择范围并发送。')),
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(context.systemCopy(error!)),
          Expanded(
            child: items.isEmpty && !busy
                ? Center(child: Text(context.systemCopy('还没有业务分析')))
                : ListView(
                    children: [
                      for (final item in items)
                        ListTile(
                          title: Text(
                            '${item['provider']} · ${item['model']} · ${aiStatusLabel(item['status'], localize: context.systemCopy)}',
                          ),
                          subtitle: Text(item['created_at'] as String),
                          onTap: busy
                              ? null
                              : () async {
                                  await showBusinessAnalysis(
                                    context,
                                    widget.client,
                                    item['id'] as String,
                                    onOpenSource: widget.onOpenSource == null
                                        ? null
                                        : (s) {
                                            Navigator.pop(context);
                                            widget.onOpenSource!(s);
                                          },
                                  );
                                  if (mounted) await load();
                                },
                        ),
                    ],
                  ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: busy || offset == 0
                    ? null
                    : () {
                        offset = (offset - 20).clamp(0, 100000);
                        load();
                      },
                child: Text(context.systemCopy('上一页')),
              ),
              TextButton(
                onPressed: busy || !more
                    ? null
                    : () {
                        offset += 20;
                        load();
                      },
                child: Text(context.systemCopy('下一页')),
              ),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.systemCopy('关闭')),
      ),
    ],
  );
}
