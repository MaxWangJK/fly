import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../core/ai/ai_types.dart';
import 'ai_client.dart';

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
    final fields = <String, String>{
      'zh': '中文术语',
      'en': '英文表达',
      'other': '其他语言表达',
      'language': '其他语言名称',
      'product': '对应产品（人工说明）',
      'industry': '行业分类',
      'notes': '备注',
    };
    final editors = {
      for (final key in fields.keys)
        key: TextEditingController(text: term[key] as String? ?? ''),
    };
    var mandatory = term['mandatory'] == true;
    try {
      final okay = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
            title: Text(item == null ? '新增商务术语' : '编辑商务术语'),
            content: SizedBox(
              width: 540,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final entry in fields.entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TextField(
                          controller: editors[entry.key],
                          maxLength: entry.key == 'notes' ? 1000 : 300,
                          decoration: InputDecoration(labelText: entry.value),
                        ),
                      ),
                    CheckboxListTile(
                      value: mandatory,
                      title: const Text('指定表达（仍须在发送前选择并核对）'),
                      onChanged: (v) => update(() => mandatory = v == true),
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
      if (okay != true) return;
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
          'term': {
            for (final e in editors.entries) e.key: e.value.text,
            'mandatory': mandatory,
          },
        },
      );
      if (mounted) await load();
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      for (final c in editors.values) {
        c.dispose();
      }
    }
  }

  Future<void> remove(Json item) async {
    final okay = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除此术语？'),
        content: Text(item['title'] as String),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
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
                  '商务术语库',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              TextButton.icon(
                onPressed: busy ? null : () => edit(null),
                icon: const Icon(Icons.add),
                label: const Text('新增术语'),
              ),
              IconButton(
                tooltip: '关闭',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const Text('保存在本机企业记忆中，无默认样例。翻译时主动勾选相关记忆并预览；产品说明是人工标签，不会自动读取产品资料。'),
          const SizedBox(height: 12),
          TextField(
            controller: search,
            decoration: const InputDecoration(labelText: '搜索术语'),
            onSubmitted: (_) {
              offset = 0;
              load();
            },
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(error!),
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
                      tooltip: '删除术语',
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
                child: const Text('上一页'),
              ),
              TextButton(
                onPressed: items.length < 20 || busy
                    ? null
                    : () {
                        offset += 20;
                        load();
                      },
                child: const Text('下一页'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
