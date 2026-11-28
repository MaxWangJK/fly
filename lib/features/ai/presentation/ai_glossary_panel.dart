import '../../../l10n/fly_localizations.dart';

import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../core/ai/ai_types.dart';
import 'ai_client.dart';
import 'workflow_form_dialog.dart';

Future<void> showBusinessGlossary(BuildContext context, AiClient client) =>
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        child: SizedBox(
          width: 820,
          height: 680,
          child: AiGlossaryPanel(client: client),
        ),
      ),
    );

class AiGlossaryPanel extends StatefulWidget {
  const AiGlossaryPanel({super.key, required this.client});
  final AiClient client;
  @override
  State<AiGlossaryPanel> createState() => _AiGlossaryPanelState();
}

class _AiGlossaryPanelState extends State<AiGlossaryPanel> {
  final search = TextEditingController();
  List<Json> items = [];
  String? error;
  bool busy = false;
  int offset = 0;
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  Future<void> load() async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final r = await widget.client.call(
        'POST',
        'workflows/glossary/list',
        body: {'query': search.text, 'offset': offset},
      );
      if (mounted) setState(() => items = (r['items'] as List).cast<Json>());
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> edit(Json? item) async {
    final term = item?['term'] as Json? ?? {};
    const fields = {
      'zh': '中文术语',
      'en': '英文表达',
      'other': '其他语言表达',
      'language': '其他语言名称',
      'product': '对应产品（人工说明）',
      'industry': '行业分类',
      'notes': '备注',
    };
    try {
      final edited = await showWorkflowForm(
        context,
        title: item == null ? '新增商务术语' : '编辑商务术语',
        fields: [
          for (final e in fields.entries)
            WorkflowFormField(
              e.key,
              e.value,
              max: e.key == 'notes' ? 1000 : 300,
            ),
        ],
        initial: term,
        toggles: const {'mandatory': '指定表达（仍须在发送前选择并核对）'},
      );
      if (edited == null) return;
      await widget.client.call(
        'POST',
        'workflows/glossary/mutate',
        body: {
          'commandId': const Uuid().v4(),
          'action': item == null ? 'create' : 'edit',
          'confirmed': true,
          if (item != null) ...{
            'id': item['id'],
            'expectedVersion': item['version'],
          },
          'term': edited,
        },
      );
      if (mounted) await load();
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    }
  }

  Future<void> remove(Json item) async {
    final okay = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.systemCopy('删除此术语？')),
        content: Text(item['title'] as String),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.systemCopy('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.systemCopy('删除')),
          ),
        ],
      ),
    );
    if (okay != true) return;
    try {
      await widget.client.call(
        'POST',
        'workflows/glossary/mutate',
        body: {
          'commandId': const Uuid().v4(),
          'action': 'delete',
          'id': item['id'],
          'expectedVersion': item['version'],
          'confirmed': true,
        },
      );
      if (mounted) await load();
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    }
  }

  @override
  Widget build(BuildContext context) => Material(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  context.systemCopy('商务术语库'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              TextButton.icon(
                onPressed: busy ? null : () => edit(null),
                icon: const Icon(Icons.add),
                label: Text(context.systemCopy('新增术语')),
              ),
              IconButton(
                tooltip: context.systemCopy('关闭'),
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Text(
            context.systemCopy(
              '保存在本机企业记忆中，无默认样例。翻译时主动勾选相关记忆并预览；产品说明是人工标签，不会自动读取产品资料。',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: search,
            decoration: InputDecoration(labelText: context.systemCopy('搜索术语')),
            onSubmitted: (_) {
              offset = 0;
              load();
            },
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(context.systemCopy(error!)),
          Expanded(
            child: ListView(
              children: [
                for (final item in items)
                  ListTile(
                    title: Text(item['title'] as String),
                    subtitle: Text(
                      '${item['term']['industry']} · ${item['term']['mandatory'] == true ? '指定表达' : '参考表达'}',
                    ),
                    onTap: busy ? null : () => edit(item),
                    trailing: IconButton(
                      tooltip: context.systemCopy('删除术语'),
                      onPressed: busy ? null : () => remove(item),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ),
              ],
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: offset == 0 || busy
                    ? null
                    : () {
                        offset -= 20;
                        load();
                      },
                child: Text(context.systemCopy('上一页')),
              ),
              TextButton(
                onPressed: items.length < 20 || busy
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
  );
}
