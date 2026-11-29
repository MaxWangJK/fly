import '../../../l10n/fly_localizations.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';

import '../../../core/ai/ai_types.dart';
import 'ai_business_panel.dart';
import 'ai_client.dart';

const memoryTypeLabels = {
  'user': '我的业务画像',
  'enterprise': '企业知识',
  'customer': '客户记忆',
  'product': '产品知识',
  'work': '工作记忆',
  'experience': '业务经验',
};
const _knowledgeLabels = {
  'user_fact': '人工事实',
  'source_fact': '来源支持的事实',
  'preference': '偏好',
  'policy': '业务原则',
  'inference': '推断',
  'suggestion': '建议',
  'experience': '业务经验',
};
const _statusLabels = {
  'proposed': '待确认',
  'confirmed': '已确认',
  'rejected': '已拒绝',
  'disputed': '待处理冲突',
  'superseded': '已替代',
  'active': '有效',
  'stale': '已标记过时',
  'archived': '已归档',
  'deleted': '已删除',
  'current': '来源有效',
  'source_changed': '来源已变化',
  'source_deleted': '对象已删除',
  'source_missing': '缺少来源',
  'source_unverified': '来源暂未核实',
  'expired': '已到期',
};

Future<void> showFlyMemory(
  BuildContext context, {
  required AiClient client,
  Json? subject,
  String? initialText,
  String? analysisId,
}) => showDialog<void>(
  context: context,
  builder: (_) => AiMemoryPanel(
    client: client,
    subject: subject,
    initialText: initialText,
    analysisId: analysisId,
  ),
);

class AiMemoryPanel extends StatefulWidget {
  const AiMemoryPanel({
    super.key,
    required this.client,
    this.subject,
    this.initialText,
    this.analysisId,
  });
  final AiClient client;
  final Json? subject;
  final String? initialText, analysisId;
  @override
  State<AiMemoryPanel> createState() => _AiMemoryPanelState();
}

class _AiMemoryPanelState extends State<AiMemoryPanel> {
  final search = TextEditingController();
  Json? configuration, preferences, status;
  List<Json> rows = [];
  String? error;
  String type = 'user', filter = 'all';
  int offset = 0, total = 0;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    type = widget.subject?['type'] == 'customer'
        ? 'customer'
        : widget.subject?['type'] == 'product'
        ? 'product'
        : 'user';
    load(initial: true);
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> load({bool initial = false}) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      configuration ??= await widget.client.call('GET', 'configuration');
      preferences = await widget.client.call('GET', 'memory/configuration');
      final result = await widget.client.call(
        'POST',
        'memory/list',
        body: {
          'type': type,
          'query': search.text,
          'offset': offset,
          'limit': 20,
          if (widget.subject != null) 'subjectType': widget.subject!['type'],
          if (widget.subject != null) 'subjectId': widget.subject!['id'],
          if ({
            'proposed',
            'confirmed',
            'disputed',
            'rejected',
          }.contains(filter))
            'confirmation': filter,
          if ({'stale', 'archived', 'deleted'}.contains(filter))
            'lifecycle': filter,
        },
      );
      Json? state;
      if (widget.subject != null) {
        state = await widget.client.call(
          'POST',
          'memory/state',
          body: {
            'subjectType': widget.subject!['type'],
            'subjectId': widget.subject!['id'],
          },
        );
      }
      if (!mounted) return;
      setState(() {
        rows = (result['items'] as List).cast<Json>();
        total = result['total'] as int;
        status = state;
      });
      if (initial && widget.initialText != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) edit(initial: widget.initialText);
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Json get identity => preferences!['identity'] as Json;
  Json defaultSubject(String category) =>
      widget.subject ??
      {
        'type': category == 'enterprise' ? 'enterprise' : 'user',
        'id': category == 'enterprise'
            ? identity['workspace']
            : identity['user'],
      };
  Future<bool> confirm(String title, String content) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(context.systemCopy(title)),
          content: Text(context.systemCopy(content)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.systemCopy('取消')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.systemCopy('确认')),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> action(
    Json row,
    String action, {
    bool permanent = false,
    List<Json>? replaces,
  }) async {
    if (action == 'delete' &&
        !await confirm(
          permanent ? '永久删除记忆？' : '删除记忆？',
          '仅删除长期记忆，不删除客户或业务记录。永久删除会清理记忆正文、修订和来源；独立AI分析和历史备份仍可能包含相关内容，可分别清理。',
        )) {
      return;
    }
    if (action == 'resolve' &&
        !await confirm(
          '采用这条记忆并归档冲突项？',
          '将保留这条内容，其他列出的同类记忆进入历史归档。请核对双方来源和时间；锁定项也只有本次人工操作会改变其状态。',
        )) {
      return;
    }
    setState(() => busy = true);
    try {
      await widget.client.call(
        'POST',
        'memory/mutate',
        body: {
          'commandId': const Uuid().v4(),
          'action': action,
          'id': row['id'],
          'expectedVersion': row['version'],
          if (action == 'delete') 'permanent': permanent,
          if ({'delete', 'resolve'}.contains(action)) 'confirmed': true,
          'replaces': ?replaces,
        },
      );
      await load();
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit({Json? row, String? initial}) async {
    final draft = await showDialog<Json>(
      context: context,
      builder: (_) => _MemoryEditor(
        client: widget.client,
        type: row?['type'] as String? ?? type,
        subject: row == null
            ? defaultSubject(type)
            : {'type': row['subject_type'], 'id': row['subject_id']},
        initial: initial,
        row: row,
      ),
    );
    if (draft == null || !mounted) return;
    setState(() => busy = true);
    try {
      await widget.client.call(
        'POST',
        'memory/mutate',
        body: {
          'commandId': const Uuid().v4(),
          'action': row == null ? 'create' : 'edit',
          'draft': draft,
          if (row != null) ...{
            'id': row['id'],
            'expectedVersion': row['version'],
          },
        },
      );
      await load();
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> details(Json row) async {
    try {
      final detail = await widget.client.call(
        'GET',
        'memory/items/${row['id']}',
      );
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(row['title'] as String),
          content: SizedBox(
            width: 680,
            height: 460,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(detail['content'] as String),
                  const SizedBox(height: 12),
                  Text(
                    '${context.systemCopy('当前依据：')}${context.systemCopy((_statusLabels[detail['freshness']] ?? detail['freshness']).toString())}',
                  ),
                  Text(
                    context.systemCopy(
                      (detail['origin'] as Json)['manual'] == true
                          ? '来源：用户主动填写或重述'
                          : '来源：AI候选；人工确认不等于统计验证',
                    ),
                  ),
                  ExpansionTile(
                    title: Text(context.systemCopy('业务来源')),
                    children: [
                      for (final ref
                          in (detail['sources'] as List).cast<Json>())
                        ListTile(
                          dense: true,
                          leading: const Icon(Icons.link),
                          title: Text(
                            '${(ref['source'] as Json)['module']} · ${(ref['source'] as Json)['id']}',
                          ),
                          subtitle: Text(
                            context.l10n.systemFormat(
                              '记录版本：{version}{analysis}',
                              {
                                'version':
                                    (ref['source'] as Json)['version'] ??
                                    context.systemCopy('内容指纹核验'),
                                'analysis': ref['analysisId'] == null
                                    ? ''
                                    : '\n${context.l10n.systemFormat('提取分析：{id}', {'id': ref['analysisId']})}',
                              },
                            ),
                          ),
                        ),
                      if ((detail['sources'] as List).isEmpty)
                        ListTile(
                          dense: true,
                          title: Text(context.systemCopy('无业务记录来源；由用户主动填写')),
                        ),
                      ExpansionTile(
                        title: Text(context.systemCopy('核验信息')),
                        children: [
                          SelectableText(
                            const JsonEncoder.withIndent('  ')
                                .convert(detail['sources']),
                          ),
                        ],
                      ),
                    ],
                  ),
                  for (final revision
                      in (detail['revisions'] as List).cast<Json>())
                    ExpansionTile(
                      title: Text(
                        context.l10n.systemFormat('版本 {version} · {date}', {
                          'version': revision['version'],
                          'date': revision['created_at'],
                        }),
                      ),
                      subtitle: Text(
                        context.systemCopy(
                          revision['actor'] == 'user' ? '人工操作' : '模型候选',
                        ),
                      ),
                      children: [
                        SelectableText(
                          (jsonDecode(revision['snapshot_json'] as String)
                                  as Json)['content']
                              as String,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(context.systemCopy('关闭')),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    }
  }

  Future<void> analyse({bool force = false, bool summary = false}) async {
    final subject = defaultSubject(type);
    if ({'customer', 'product'}.contains(type) && widget.subject == null) {
      final picked = await _pickSubject(context, widget.client, type);
      if (picked == null || !mounted) return;
      subject['type'] = type;
      subject['id'] = picked['id'];
    }
    await showDialog<void>(
      context: context,
      builder: (_) => _MemoryAnalysis(
        client: widget.client,
        configuration: configuration!,
        subject: subject,
        type: type,
        force: force,
        summary: summary,
        analysisId: widget.analysisId,
      ),
    );
    if (mounted) await load();
  }

  Future<void> clear() async {
    final subject = defaultSubject(type);
    if ({'customer', 'product'}.contains(type) && widget.subject == null) {
      if (mounted) setState(() => error = '请从客户详情或选定的对象进入，再清空该对象记忆。');
      return;
    }
    if (!await confirm(
      '清空这一类记忆？',
      context.l10n.systemFormat(
        '将永久清理当前对象的“{type}”、来源及记忆版本。客户资料和AI分析历史保留。历史备份仍可能含有这些内容。',
        {'type': context.systemCopy(memoryTypeLabels[type]!)},
      ),
    )) {
      return;
    }
    setState(() => busy = true);
    try {
      Json result;
      do {
        result = await widget.client.call(
          'POST',
          'memory/clear',
          body: {
            'commandId': const Uuid().v4(),
            'subjectType': subject['type'],
            'subjectId': subject['id'],
            'type': type,
            'confirmed': true,
          },
        );
      } while ((result['remaining'] as int) > 0);
      await load();
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Row(
      children: [
        Expanded(
          child: Text(
            context.systemCopy(
              widget.subject == null ? 'Fly Memory' : '客户与业务长期记忆',
            ),
          ),
        ),
        if (preferences != null)
          PopupMenuButton<String>(
            tooltip: context.systemCopy('记忆设置'),
            onSelected: (value) async {
              if (value == 'update') {
                await widget.client.call(
                  'PUT',
                  'memory/configuration',
                  body: {'updateOnUse': preferences!['updateOnUse'] != true},
                );
                await load();
              }
              if (value == 'usage') {
                try {
                  final metrics = await widget.client.call(
                    'GET',
                    'memory/metrics',
                  );
                  if (!context.mounted) return;
                  await showDialog<void>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: Text(context.systemCopy('记忆用量')),
                      content: SizedBox(
                        width: 580,
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                context.l10n.systemFormat(
                                  '本机检索 {reads} 次 · 缓存命中 {hits} 次',
                                  {
                                    'reads':
                                        (metrics['local']
                                            as Json)['localReads'] ??
                                        0,
                                    'hits':
                                        (metrics['local']
                                            as Json)['cacheHits'] ??
                                        0,
                                  },
                                ),
                              ),
                              for (final j
                                  in (metrics['jobs'] as List).cast<Json>())
                                ListTile(
                                  title: Text(
                                    '${aiTaskLabel(j['task'] as String, localize: context.systemCopy)} · ${aiStatusLabel(j['status'], localize: context.systemCopy)}',
                                  ),
                                  subtitle: Text(
                                    context.l10n.systemFormat(
                                      '{requests} 次 · 输入 {input} Token · 输出 {output} Token',
                                      {
                                        'requests': j['requests'],
                                        'input':
                                            j['inputTokens'] ??
                                            context.systemCopy('未知'),
                                        'output':
                                            j['outputTokens'] ??
                                            context.systemCopy('未知'),
                                      },
                                    ),
                                  ),
                                ),
                              Text(
                                context.systemCopy(
                                  '费用以AI用量账本的价格快照为准，缺少价格时保持未知。',
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: Text(context.systemCopy('关闭')),
                        ),
                      ],
                    ),
                  );
                } catch (e) {
                  if (mounted) setState(() => error = aiError(e));
                }
              }
            },
            itemBuilder: (_) => [
              CheckedPopupMenuItem(
                value: 'update',
                checked: preferences!['updateOnUse'] == true,
                child: Text(context.systemCopy('使用时检查变化（仍需确认AI费用）')),
              ),
              PopupMenuItem(
                value: 'usage',
                child: Text(context.systemCopy('记忆用量')),
              ),
            ],
          ),
        if (preferences != null)
          Switch(
            value: preferences!['enabled'] == true,
            onChanged: busy
                ? null
                : (v) async {
                    try {
                      await widget.client.call(
                        'PUT',
                        'memory/configuration',
                        body: {'enabled': v},
                      );
                      await load();
                    } catch (e) {
                      if (mounted) setState(() => error = aiError(e));
                    }
                  },
          ),
      ],
    ),
    content: SizedBox(
      width: 980,
      height: 610,
      child: LayoutBuilder(
        builder: (context, bounds) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: bounds.maxHeight * .60),
              child: SingleChildScrollView(
                primary: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      context.systemCopy(
                        '本机保存 · 手动更新 · 打开页面不调用AI。事实、推断和建议分别保留；过时或冲突记忆不会自动发给模型。',
                      ),
                    ),
                    if (preferences?['enabled'] == false)
                      Text(context.systemCopy('长期记忆已停用，既有记录仍可查看、编辑和导出。')),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final e in memoryTypeLabels.entries)
                          if (widget.subject == null ||
                              e.key == widget.subject!['type'] ||
                              e.key == 'experience')
                            ChoiceChip(
                              label: Text(context.systemCopy(e.value)),
                              selected: type == e.key,
                              onSelected: busy
                                  ? null
                                  : (_) {
                                      setState(() {
                                        type = e.key;
                                        offset = 0;
                                      });
                                      load();
                                    },
                            ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: search,
                            decoration: InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              hintText: context.systemCopy('搜索记忆内容'),
                            ),
                            onSubmitted: (_) {
                              offset = 0;
                              load();
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        DropdownButton<String>(
                          value: filter,
                          items: [
                            for (final f in [
                              'all',
                              'proposed',
                              'confirmed',
                              'disputed',
                              'stale',
                              'archived',
                              'rejected',
                              'deleted',
                            ])
                              DropdownMenuItem(
                                value: f,
                                child: Text(
                                  context.systemCopy(
                                    f == 'all' ? '全部状态' : _statusLabels[f]!,
                                  ),
                                ),
                              ),
                          ],
                          onChanged: busy
                              ? null
                              : (v) {
                                  setState(() {
                                    filter = v!;
                                    offset = 0;
                                  });
                                  load();
                                },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        FilledButton.icon(
                          onPressed: busy || preferences?['enabled'] != true
                              ? null
                              : () => edit(),
                          icon: const Icon(Icons.add),
                          label: Text(context.systemCopy('人工记忆')),
                        ),
                        OutlinedButton(
                          onPressed: busy || preferences?['enabled'] != true
                              ? null
                              : () => analyse(),
                          child: Text(context.systemCopy('智能更新 / 提取')),
                        ),
                        OutlinedButton(
                          onPressed: busy || preferences?['enabled'] != true
                              ? null
                              : () => analyse(force: true),
                          child: Text(context.systemCopy('强制重新分析')),
                        ),
                        if (widget.subject?['type'] == 'customer')
                          OutlinedButton(
                            onPressed: busy
                                ? null
                                : () => analyse(summary: true),
                            child: Text(context.systemCopy('整理长期摘要')),
                          ),
                        TextButton(
                          onPressed: busy ? null : clear,
                          child: Text(context.systemCopy('清空此类')),
                        ),
                        TextButton(
                          onPressed: busy
                              ? null
                              : () async {
                                  await Clipboard.setData(
                                    ClipboardData(
                                      text: const JsonEncoder.withIndent('  ')
                                          .convert({
                                            'format': 'Fly Memory',
                                            'items': rows,
                                          }),
                                    ),
                                  );
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          context.systemCopy(
                                            '当前页已复制，可继续翻页导出；完整迁移请使用业务备份。',
                                          ),
                                        ),
                                      ),
                                    );
                                  }
                                },
                          child: Text(context.systemCopy('复制当前页')),
                        ),
                      ],
                    ),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text(
                          context.systemCopy(error!),
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    if (status != null)
                      ExpansionTile(
                        title: Text(context.systemCopy('分析更新状态与最近任务')),
                        children: [
                          SizedBox(
                            height: 160,
                            child: ListView(
                              children: [
                                for (final state
                                    in (status!['states'] as List).cast<Json>())
                                  ListTile(
                                    dense: true,
                                    title: Text(
                                      context.l10n.systemFormat('最近成功：{date}', {
                                        'date':
                                            state['lastSuccessfulAt'] ??
                                            context.systemCopy('尚无'),
                                      }),
                                    ),
                                    subtitle: Text(
                                      context.l10n.systemFormat(
                                        '待处理新增/修改 {pending} · 缺失或移出分页 {missing}\n{check}{history}{error}',
                                        {
                                          'pending':
                                              state['pendingNewOrChanged'] ??
                                              context.systemCopy('未核实'),
                                          'missing':
                                              state['missingOrOutsidePage'] ??
                                              context.systemCopy('未核实'),
                                          'check': state['checkError'] == null
                                              ? ''
                                              : context.systemCopy(
                                                  '本地核验超时，请缩小范围后重试。',
                                                ),
                                          'history': state['truncated'] == true
                                              ? context.systemCopy(
                                                  '历史尚未完整处理；可在范围中继续分页。',
                                                )
                                              : '',
                                          'error': state['lastError'] == null
                                              ? ''
                                              : context.l10n.systemFormat(
                                                  '最近错误：{error}',
                                                  {
                                                    'error': context.systemCopy(
                                                      aiError(
                                                        state['lastError']!,
                                                      ),
                                                    ),
                                                  },
                                                ),
                                        },
                                      ),
                                    ),
                                  ),
                                for (final saved
                                    in (status!['jobs'] as List).cast<Json>())
                                  ListTile(
                                    dense: true,
                                    title: Text(
                                      '${context.systemCopy('读取已有分析')} · ${aiStatusLabel(saved['status'], localize: context.systemCopy)}',
                                    ),
                                    subtitle: Text(
                                      saved['created_at'] as String,
                                    ),
                                    onTap: () async {
                                      try {
                                        final result = await widget.client.call(
                                          'GET',
                                          'requests/${saved['id']}',
                                        );
                                        if (!context.mounted) return;
                                        String content =
                                            result['content'] as String? ?? '';
                                        try {
                                          content =
                                              (jsonDecode(content)
                                                      as Json)['summary']
                                                  as String? ??
                                              content;
                                        } catch (_) {}
                                        await showDialog<void>(
                                          context: context,
                                          builder: (ctx) => AlertDialog(
                                            title: Text(
                                              context.systemCopy('已有分析（不调用AI）'),
                                            ),
                                            content: SizedBox(
                                              width: 650,
                                              child: SingleChildScrollView(
                                                child: SelectableText(content),
                                              ),
                                            ),
                                            actions: [
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(ctx),
                                                child: Text(
                                                  context.systemCopy('关闭'),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      } catch (e) {
                                        if (mounted) {
                                          setState(() => error = aiError(e));
                                        }
                                      }
                                    },
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (busy) const LinearProgressIndicator(),
            Expanded(
              child: rows.isEmpty
                  ? Center(
                      child: Text(
                        context.systemCopy(
                          busy ? '正在读取本机记忆…' : '还没有这类记忆。可以先记下一条业务原则，或主动选择资料提取。',
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: rows.length,
                      itemBuilder: (context, index) {
                        final row = rows[index];
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if ({
                                  'customer',
                                  'product',
                                }.contains(row['subject_type']))
                                  Text(
                                    context.l10n.systemFormat('{type}：{name}', {
                                      'type': context.systemCopy(
                                        row['subject_type'] == 'customer'
                                            ? '客户'
                                            : '产品',
                                      ),
                                      'name':
                                          row['subjectName'] ??
                                          row['subject_id'],
                                    }),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                Row(
                                  children: [
                                    if (row['locked'] == 1)
                                      const Icon(Icons.lock_outline, size: 16),
                                    Expanded(
                                      child: Text(
                                        row['title'] as String,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                    ),
                                    PopupMenuButton<String>(
                                      tooltip: context.systemCopy('记忆操作'),
                                      onSelected: (v) {
                                        if (v == 'edit') {
                                          edit(row: row);
                                        } else if (v == 'detail') {
                                          details(row);
                                        } else if (v == 'permanent') {
                                          action(
                                            row,
                                            'delete',
                                            permanent: true,
                                          );
                                        } else {
                                          action(row, v);
                                        }
                                      },
                                      itemBuilder: (_) => [
                                        PopupMenuItem(
                                          value: 'edit',
                                          child: Text(context.systemCopy('编辑')),
                                        ),
                                        PopupMenuItem(
                                          value: 'detail',
                                          child: Text(
                                            context.systemCopy('来源与历史版本'),
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: row['locked'] == 1
                                              ? 'unlock'
                                              : 'lock',
                                          child: Text(
                                            row['locked'] == 1 ? '取消锁定' : '锁定',
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: row['pinned'] == 1
                                              ? 'unpin'
                                              : 'pin',
                                          child: Text(
                                            row['pinned'] == 1 ? '取消置顶' : '置顶',
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'stale',
                                          child: Text(
                                            context.systemCopy('标记过时'),
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'archive',
                                          child: Text(context.systemCopy('归档')),
                                        ),
                                        PopupMenuItem(
                                          value: 'restore',
                                          child: Text(
                                            context.systemCopy('恢复为有效（仍校验来源）'),
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: 'delete',
                                          child: Text(context.systemCopy('删除')),
                                        ),
                                        PopupMenuItem(
                                          value: 'permanent',
                                          child: Text(
                                            context.systemCopy('永久删除'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                Text(
                                  '${context.systemCopy((_knowledgeLabels[row['knowledge_type']] ?? row['knowledge_type']).toString())} · ${context.systemCopy((_statusLabels[row['confirmation']] ?? row['confirmation']).toString())} · ${context.systemCopy((_statusLabels[row['freshness']] ?? row['freshness']).toString())}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 6),
                                SelectableText(row['content'] as String),
                                if (row['confirmation'] == 'proposed')
                                  Wrap(
                                    spacing: 8,
                                    children: [
                                      TextButton(
                                        onPressed: busy
                                            ? null
                                            : () => action(row, 'confirm'),
                                        child: Text(context.systemCopy('确认')),
                                      ),
                                      TextButton(
                                        onPressed: busy
                                            ? null
                                            : () => action(row, 'reject'),
                                        child: Text(context.systemCopy('拒绝')),
                                      ),
                                    ],
                                  ),
                                if (row['confirmation'] == 'disputed')
                                  TextButton(
                                    onPressed: busy
                                        ? null
                                        : () async {
                                            final scoped = await widget.client
                                                .call(
                                                  'POST',
                                                  'memory/list',
                                                  body: {
                                                    'type': row['type'],
                                                    'subjectType':
                                                        row['subject_type'],
                                                    'subjectId':
                                                        row['subject_id'],
                                                    'limit': 50,
                                                  },
                                                );
                                            final others = (scoped['items'] as List)
                                                .cast<Json>()
                                                .where(
                                                  (r) =>
                                                      r['id'] != row['id'] &&
                                                      r['semantic_key'] ==
                                                          row['semantic_key'] &&
                                                      r['lifecycle'] ==
                                                          'active' &&
                                                      !{
                                                        'rejected',
                                                        'superseded',
                                                      }.contains(
                                                        r['confirmation'],
                                                      ),
                                                )
                                                .toList();
                                            if (!context.mounted) return;
                                            await showDialog<void>(
                                              context: context,
                                              builder: (ctx) => AlertDialog(
                                                title: Text(
                                                  context.systemCopy('核对冲突内容'),
                                                ),
                                                content: SingleChildScrollView(
                                                  child: Column(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Text(
                                                        context.l10n.systemFormat(
                                                          '采用：{content}',
                                                          {
                                                            'content':
                                                                row['content'],
                                                          },
                                                        ),
                                                      ),
                                                      for (final other
                                                          in others)
                                                        ListTile(
                                                          title: Text(
                                                            other['content']
                                                                as String,
                                                          ),
                                                          subtitle: Text(
                                                            '${other['locked'] == 1 ? context.systemCopy('已锁定 · ') : ''}${other['updated_at']}',
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.pop(ctx),
                                                    child: Text(
                                                      context.systemCopy('取消'),
                                                    ),
                                                  ),
                                                  FilledButton(
                                                    onPressed: () {
                                                      Navigator.pop(ctx);
                                                      action(
                                                        row,
                                                        'resolve',
                                                        replaces: [
                                                          for (final other
                                                              in others)
                                                            {
                                                              'id': other['id'],
                                                              'version':
                                                                  other['version'],
                                                            },
                                                        ],
                                                      );
                                                    },
                                                    child: Text(
                                                      context.systemCopy(
                                                        '采用并归档其他项',
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                    child: Text(context.systemCopy('核对并处理冲突')),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
            Row(
              children: [
                Text(
                  context.l10n.systemFormat('{count} 条 · 当前 {start}–{end}', {
                    'count': total,
                    'start': offset + 1,
                    'end': offset + rows.length,
                  }),
                ),
                const Spacer(),
                IconButton(
                  onPressed: busy || offset == 0
                      ? null
                      : () {
                          offset = (offset - 20).clamp(0, total);
                          load();
                        },
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  onPressed: busy || offset + 20 >= total
                      ? null
                      : () {
                          offset += 20;
                          load();
                        },
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ],
        ),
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

Future<Json?> _pickSubject(
  BuildContext context,
  AiClient client,
  String kind,
) async {
  final controller = TextEditingController();
  List<Json> options = [];
  String? error;
  try {
    return await showDialog<Json>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          Future<void> load() async {
            try {
              final result = await client.call(
                'POST',
                'memory/subjects',
                body: {'kind': kind, 'query': controller.text},
              );
              if (ctx.mounted) {
                set(() => options = (result['items'] as List).cast<Json>());
              }
            } catch (e) {
              if (ctx.mounted) set(() => error = aiError(e));
            }
          }

          return AlertDialog(
            title: Text(
              context.systemCopy(kind == 'customer' ? '选择客户' : '选择产品'),
            ),
            content: SizedBox(
              width: 450,
              height: 380,
              child: Column(
                children: [
                  TextField(
                    controller: controller,
                    decoration: InputDecoration(
                      labelText: context.systemCopy('输入名称并搜索'),
                    ),
                    onSubmitted: (_) => load(),
                  ),
                  TextButton(
                    onPressed: load,
                    child: Text(context.systemCopy('搜索 / 显示最近')),
                  ),
                  if (error != null) Text(context.systemCopy(error!)),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final option in options)
                          ListTile(
                            title: Text(option['name'] as String),
                            onTap: () => Navigator.pop(ctx, option),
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
                child: Text(context.systemCopy('取消')),
              ),
            ],
          );
        },
      ),
    );
  } finally {
    controller.dispose();
  }
}

class _MemoryEditor extends StatefulWidget {
  const _MemoryEditor({
    required this.client,
    required this.type,
    required this.subject,
    this.initial,
    this.row,
  });
  final AiClient client;
  final String type;
  final Json subject;
  final String? initial;
  final Json? row;
  @override
  State<_MemoryEditor> createState() => _MemoryEditorState();
}

class _MemoryEditorState extends State<_MemoryEditor> {
  late final TextEditingController title, content, key, until;
  late String knowledge;
  late Json subject;
  String? subjectName, error;
  @override
  void initState() {
    super.initState();
    title = TextEditingController(text: widget.row?['title'] as String? ?? '');
    content = TextEditingController(
      text: widget.row?['content'] as String? ?? widget.initial ?? '',
    );
    key = TextEditingController(
      text:
          widget.row?['semantic_key'] as String? ??
          'manual.${const Uuid().v4()}',
    );
    until = TextEditingController(
      text: widget.row?['valid_until'] as String? ?? '',
    );
    knowledge = widget.row?['knowledge_type'] as String? ?? 'user_fact';
    subject = Map.of(widget.subject);
  }

  @override
  void dispose() {
    for (final c in [title, content, key, until]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.systemCopy(widget.row == null ? '新增人工记忆' : '编辑记忆')),
    content: SizedBox(
      width: 600,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.systemCopy('这是你主动陈述的业务信息，不会修改客户或订单。人工修改将保留原有的敏感类别限制。'),
            ),
            const SizedBox(height: 12),
            if ({'customer', 'product'}.contains(widget.type) &&
                widget.row == null)
              ListTile(
                title: Text(
                  subjectName ??
                      context.l10n.systemFormat('选择关联{type}', {
                        'type': context.systemCopy(
                          widget.type == 'customer' ? '客户' : '产品',
                        ),
                      }),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final picked = await _pickSubject(
                    context,
                    widget.client,
                    widget.type,
                  );
                  if (picked != null && mounted) {
                    setState(() {
                      subject = {'type': widget.type, 'id': picked['id']};
                      subjectName = picked['name'] as String;
                    });
                  }
                },
              ),
            TextField(
              controller: title,
              decoration: InputDecoration(
                labelText: context.systemCopy('标题 *'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: content,
              minLines: 3,
              maxLines: 7,
              maxLength: 4000,
              decoration: InputDecoration(
                labelText: context.systemCopy('业务内容 *'),
              ),
            ),
            DropdownButtonFormField<String>(
              initialValue: knowledge,
              decoration: InputDecoration(
                labelText: context.systemCopy('信息性质'),
              ),
              items: [
                for (final e in _knowledgeLabels.entries)
                  DropdownMenuItem(
                    value: e.key,
                    child: Text(context.systemCopy(e.value)),
                  ),
              ],
              onChanged: (v) => knowledge = v!,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: until,
              decoration: InputDecoration(
                labelText: context.systemCopy('有效期至（可选，YYYY-MM-DD）'),
              ),
            ),
            ExpansionTile(
              title: Text(context.systemCopy('同类事项标识（用于比较冲突）')),
              children: [
                TextField(
                  controller: key,
                  decoration: InputDecoration(
                    hintText: context.systemCopy(
                      '例如 payment.credit_days 或 reply.style',
                    ),
                  ),
                ),
              ],
            ),
            if (error != null)
              Text(
                context.systemCopy(error!),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.systemCopy('取消')),
      ),
      FilledButton(
        onPressed: () {
          if (title.text.trim().isEmpty ||
              content.text.trim().isEmpty ||
              !RegExp(r'^[a-zA-Z0-9_.:-]+$').hasMatch(key.text) ||
              {'customer', 'product'}.contains(widget.type) &&
                  subject['type'] != widget.type) {
            setState(() => error = '请填写标题、内容并选择关联对象；事项标识使用字母、数字、点或下划线。');
            return;
          }
          if (until.text.isNotEmpty && DateTime.tryParse(until.text) == null) {
            setState(() => error = '请使用有效日期。');
            return;
          }
          Navigator.pop(context, {
            'type': widget.type,
            'subjectType': subject['type'],
            'subjectId': subject['id'],
            'semanticKey': key.text,
            'title': title.text,
            'content': content.text,
            'knowledgeType': knowledge,
            'validUntil': until.text.isEmpty ? null : until.text,
            'permissions': widget.row?['permissions'] ?? <String>[],
          });
        },
        child: Text(context.systemCopy('确认保存')),
      ),
    ],
  );
}

class _MemoryAnalysis extends StatefulWidget {
  const _MemoryAnalysis({
    required this.client,
    required this.configuration,
    required this.subject,
    required this.type,
    required this.force,
    required this.summary,
    this.analysisId,
  });
  final AiClient client;
  final Json configuration, subject;
  final String type;
  final bool force, summary;
  final String? analysisId;
  @override
  State<_MemoryAnalysis> createState() => _MemoryAnalysisState();
}

class _MemoryAnalysisState extends State<_MemoryAnalysis> {
  final question = TextEditingController();
  String? provider, model, error;
  Json? plan, job;
  bool busy = false;
  Timer? poll;
  bool checking = false, budgetWarning = false;
  String? pendingRequest;
  @override
  void initState() {
    super.initState();
    question.text = widget.summary
        ? '基于最新资料和有效记忆，整理这个客户的长期摘要，区分事实、推断、未知和建议。'
        : widget.type == 'user'
        ? '根据我选择的业务记录，提出个人业务画像候选；只描述有依据的业务目标、主营产品、市场和工作偏好。'
        : '提取当前对象有来源依据的长期业务记忆，区分事实、推断和建议。';
  }

  @override
  void dispose() {
    poll?.cancel();
    question.dispose();
    super.dispose();
  }

  List<Json> get providers => (widget.configuration['providers'] as List)
      .cast<Json>()
      .where((p) => p['enabled'] == true && p['hasKey'] == true)
      .toList();
  Json get target => {
    'provider': provider,
    'baseUrl': providers.firstWhere((p) => p['id'] == provider)['baseUrl'],
  };
  Future<void> preview() async {
    if (provider == null || model == null) return;
    setState(() => busy = true);
    try {
      final scope = widget.analysisId == null
          ? await prepareBusinessScope(
              context,
              widget.client,
              target,
              question.text,
              object: {
                'type': widget.subject['type'],
                'id': widget.subject['id'],
              },
              model: model,
            )
          : null;
      if (widget.analysisId == null && scope == null) return;
      final result = await widget.client.call(
        'POST',
        'memory/preview',
        body: {
          ...target,
          'model': model,
          'question': question.text,
          'subjectType': widget.subject['type'],
          'subjectId': widget.subject['id'],
          'type': widget.type,
          'mode': widget.force ? 'force' : 'smart',
          'purpose': widget.summary ? 'summary' : 'extract',
          if (scope != null) 'businessPreview': scope['previewId'],
          if (widget.analysisId != null) 'analysisId': widget.analysisId,
        },
      );
      if (mounted) {
        setState(() {
          plan = result;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> send({bool recover = false}) async {
    if (plan == null) return;
    if (!recover) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(
            context.systemCopy(
              budgetWarning
                  ? '确认覆盖本次预算提醒'
                  : widget.force
                  ? '确认强制重新分析'
                  : '确认本次记忆分析',
            ),
          ),
          content: Text(
            context.l10n.systemFormat(
              '将向 {url} 发送预览中的 {records} 条业务记录和 {memories} 条记忆，共 {bytes} 字节。可能产生 API 费用，价格未知时不显示为零。不会自动重试。',
              {
                'url': target['baseUrl'],
                'records': plan!['recordCount'],
                'memories': plan!['memoryCount'],
                'bytes': plan!['bytes'],
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.systemCopy('取消')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.systemCopy('发送')),
            ),
          ],
        ),
      );
      if (yes != true) return;
      pendingRequest = const Uuid().v4();
    }
    setState(() => busy = true);
    try {
      final result = recover
          ? await widget.client.call('GET', 'requests/$pendingRequest')
          : await widget.client.call(
              'POST',
              'requests',
              body: {
                'requestId': pendingRequest,
                ...target,
                'baseUrl': null,
                'provider': provider,
                'model': model,
                'task': plan!['task'],
                'input': question.text,
                'memoryPreview': plan!['memoryPreview'],
                if (budgetWarning) 'confirmBudget': true,
                'consent': {...target, 'history': false, 'attachments': []},
              }..remove('baseUrl'),
            );
      if (mounted) setState(() => job = result);
      if (['queued', 'running'].contains(result['status'])) {
        poll?.cancel();
        poll = Timer.periodic(const Duration(seconds: 1), (_) => check());
      }
    } catch (e) {
      if (e.toString().contains('BUDGET_CONFIRMATION_REQUIRED')) {
        pendingRequest = null;
        budgetWarning = true;
        if (mounted) {
          setState(() => error = '触发了已设置的预算提醒，尚未创建收费任务。再次发送会要求确认继续。');
        }
        return;
      }
      if (mounted) {
        setState(
          () => error = context.l10n.systemFormat(
            '{error} 请先查询上次任务状态，避免重复计费。',
            {'error': context.systemCopy(aiError(e))},
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> check() async {
    if (checking) return;
    checking = true;
    try {
      final result = await widget.client.call(
        'GET',
        'requests/$pendingRequest',
      );
      if (!mounted) return;
      setState(() => job = result);
      if (!['queued', 'running'].contains(result['status'])) poll?.cancel();
    } catch (e) {
      poll?.cancel();
      if (mounted) setState(() => error = aiError(e));
    } finally {
      checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final models = (widget.configuration['models'] as List)
        .cast<Json>()
        .where(
          (m) =>
              m['provider'] == provider &&
              (m['capabilities'] as List).contains('textGeneration'),
        )
        .toList();
    String? summary;
    if (job?['status'] == 'succeeded') {
      try {
        summary =
            (jsonDecode(job!['content'] as String) as Json)['summary']
                as String?;
      } catch (_) {
        summary = context.systemCopy('分析已保存，请返回查看候选记忆。');
      }
    }
    return AlertDialog(
      title: Text(
        context.systemCopy(
          widget.summary
              ? '客户长期摘要'
              : widget.force
              ? '强制重新分析'
              : '提取与智能更新',
        ),
      ),
      content: SizedBox(
        width: 760,
        height: 530,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.systemCopy(
                  '先选择并预览资料，再确认发送。没有变化时不调用AI；提取结果进入待确认区，人工确认前不作为已确认事实。',
                ),
              ),
              DropdownButtonFormField<String>(
                initialValue: provider,
                decoration: InputDecoration(
                  labelText: context.systemCopy('服务商'),
                ),
                items: [
                  for (final p in providers)
                    DropdownMenuItem(
                      value: p['id'] as String,
                      child: Text(p['id'] as String),
                    ),
                ],
                onChanged: busy || pendingRequest != null
                    ? null
                    : (v) => setState(() {
                        provider = v;
                        model = null;
                        plan = null;
                      }),
              ),
              DropdownButtonFormField<String>(
                key: ValueKey(provider),
                initialValue: model,
                decoration: InputDecoration(
                  labelText: context.systemCopy('模型'),
                ),
                items: [
                  for (final m in models)
                    DropdownMenuItem(
                      value: m['id'] as String,
                      child: Text(m['id'] as String),
                    ),
                ],
                onChanged: busy || pendingRequest != null
                    ? null
                    : (v) => setState(() {
                        model = v;
                        plan = null;
                      }),
              ),
              TextField(
                controller: question,
                minLines: 2,
                maxLines: 4,
                readOnly: pendingRequest != null,
                decoration: InputDecoration(
                  labelText: context.systemCopy('分析问题'),
                ),
                onChanged: (_) => setState(() => plan = null),
              ),
              if (providers.isEmpty)
                Text(context.systemCopy('尚未配置可用的AI接口；人工记忆管理仍可使用。')),
              if (plan != null) ...[
                const SizedBox(height: 12),
                Text(
                  plan!['noChanges'] == true
                      ? context.systemCopy('数据无变化，本次不调用AI。')
                      : context.l10n.systemFormat(
                          '本次 {records} 条记录 · {memories} 条记忆 · {bytes} 字节{remaining}',
                          {
                            'records': plan!['recordCount'],
                            'memories': plan!['memoryCount'],
                            'bytes': plan!['bytes'],
                            'remaining': plan!['truncated'] == true
                                ? context.systemCopy(' · 范围未完整，未发送的记录不会记为已处理')
                                : '',
                          },
                        ),
                ),
                if (plan!['jobId'] != null)
                  TextButton(
                    onPressed: () async {
                      try {
                        final result = await widget.client.call(
                          'GET',
                          'requests/${plan!['jobId']}',
                        );
                        if (mounted) setState(() => job = result);
                      } catch (e) {
                        if (mounted) setState(() => error = aiError(e));
                      }
                    },
                    child: Text(context.systemCopy('读取已有分析（不调用AI）')),
                  ),
                if (plan!['preview'] != null)
                  ExpansionTile(
                    title: Text(context.systemCopy('核对实际发送内容及来源')),
                    children: [
                      SelectableText(
                        const JsonEncoder.withIndent('  ')
                            .convert(plan!['preview']),
                      ),
                    ],
                  ),
              ],
              if (job != null) ...[
                const SizedBox(height: 12),
                Text(
                  '${context.systemCopy('任务：')}${aiStatusLabel(job!['status'], localize: context.systemCopy)} · ${aiUsageLabel(job!['usage_json'], localize: context.systemCopy)} · ${context.systemCopy('费用')} ${job!['cost'] ?? context.systemCopy('未知')}',
                ),
                if (job!['error'] != null)
                  Text(context.systemCopy(aiError(job!['error']!))),
                if (summary != null) SelectableText(summary),
              ],
              if (error != null)
                Text(
                  context.systemCopy(error!),
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              if (busy) const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.systemCopy('关闭')),
        ),
        if (pendingRequest == null)
          TextButton(
            onPressed: busy || provider == null || model == null
                ? null
                : preview,
            child: Text(context.systemCopy('选择范围并预览')),
          ),
        if (pendingRequest != null)
          TextButton(
            onPressed: busy ? null : () => send(recover: true),
            child: Text(context.systemCopy('查询上次任务')),
          ),
        if (['queued', 'running'].contains(job?['status']))
          TextButton(
            onPressed: () async {
              await widget.client.call(
                'POST',
                'requests/$pendingRequest/cancel',
              );
              await check();
            },
            child: Text(context.systemCopy('停止')),
          ),
        FilledButton(
          onPressed:
              busy ||
                  plan == null ||
                  plan!['noChanges'] == true ||
                  pendingRequest != null
              ? null
              : () => send(),
          child: Text(context.systemCopy('确认提取')),
        ),
      ],
    );
  }
}
