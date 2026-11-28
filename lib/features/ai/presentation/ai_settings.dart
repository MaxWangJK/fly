import '../../../l10n/fly_localizations.dart';
import '../../../shared/design_system/workspace_components.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/ai/ai_types.dart';
import '../../../core/ai/model_registry.dart';
import 'ai_client.dart';
import 'ai_assistant.dart';
import 'ai_business_panel.dart';

class AiSettings extends ConsumerStatefulWidget {
  const AiSettings({super.key});
  @override
  ConsumerState<AiSettings> createState() => _AiSettingsState();
}

class _AiSettingsState extends ConsumerState<AiSettings> {
  Json? config;
  String? error;
  bool busy = false;
  @override
  void initState() {
    super.initState();
    Future.microtask(load);
  }

  AiClient? get client => ref.read(aiClientProvider);
  Future<void> load() async {
    if (client == null) return;
    try {
      final c = await client!.call('GET', 'configuration');
      if (mounted) setState(() => config = c);
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    }
  }

  Future<bool> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      await load();
      return true;
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save(Json body) => run(() async {
    await client!.call('PUT', 'configuration', body: body);
  });
  @override
  Widget build(BuildContext context) {
    if (client == null) return Text(context.l10n.t('aiServiceUnavailable'));
    if (config == null) {
      return error != null
          ? FlyErrorState(message: context.systemCopy(error!), onRetry: load)
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  const LinearProgressIndicator(),
                  const SizedBox(height: 12),
                  Text(context.l10n.t('aiConfigurationLoading')),
                ],
              ),
            );
    }
    final models = (config!['models'] as List).cast<Json>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.systemCopy('你的模型，你的密钥'),
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Text(
          context.systemCopy(
            '配置任意一家即可使用。请求由本地服务直接发送给你选择的服务商；API 费用由你承担。Fly 不接收密钥、输入或结果。未配置 AI 不影响基础业务。',
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => showAiAssistant(context),
          icon: const Icon(Icons.auto_awesome),
          label: Text(context.systemCopy('打开 Fly AI 助手')),
        ),
        if (busy) const LinearProgressIndicator(),
        if (error != null)
          Text(
            context.systemCopy(error!),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        for (final c in (config!['providers'] as List).cast<Json>())
          _ProviderCard(
            key: ValueKey(c['id']),
            config: c,
            models: models.where((m) => m['provider'] == c['id']).toList(),
            busy: busy,
            save: (body) => run(() async {
              await client!.call('PUT', 'providers/${c['id']}', body: body);
            }),
            list: () => run(() async {
              final result = await client!.call(
                'POST',
                'providers/${c['id']}/models',
                body: {},
              );
              if (!context.mounted) return;
              await showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: Text(context.systemCopy('接口与密钥检查')),
                  content: SizedBox(
                    width: 500,
                    child: SingleChildScrollView(
                      child: Text(
                        '已通过模型列表接口，尚未验证生成权限。\n${(result['items'] as List).join('\n')}',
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
            }),
          ),
        ExpansionTile(
          title: Text(context.systemCopy('任务模型分配')),
          subtitle: Text(context.systemCopy('仅配置一家时使用其兼容模型；不会自动切换服务商')),
          children: [
            for (final task
                in (config!['tasks'] as List? ?? aiTasks).cast<String>())
              _route(task, models),
          ],
        ),
        if (config!['businessAccessVersion'] != null)
          AiBusinessSettings(
            client: client!,
            providers: (config!['providers'] as List).cast<Json>(),
          ),
        if (config!['businessAccessVersion'] == null)
          ListTile(
            title: Text(context.systemCopy('业务助手需要新版后台服务')),
            subtitle: Text(
              context.systemCopy(
                '请先结束AI请求，在后台服务设置中停止旧服务，然后关闭并重新打开Fly。普通AI仍可使用。',
              ),
            ),
          ),
        ExpansionTile(
          title: Text(context.systemCopy('提示词模板')),
          subtitle: Text(context.systemCopy('用户输入不能覆盖固定商务安全规则')),
          children: [
            for (final entry in (config!['promptDefaults'] as Json).entries)
              ListTile(
                title: Text(entry.key),
                subtitle: Text(
                  ((config!['prompts'] as Map?)?[entry.key] ?? entry.value)
                      as String,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () =>
                      _editPrompt(entry.key, entry.value as String),
                ),
              ),
          ],
        ),
        ExpansionTile(
          title: Text(context.systemCopy('手动添加模型')),
          subtitle: Text(context.systemCopy('能力需按官方文档填写，列表查询不能证明模型能力')),
          children: [
            TextButton.icon(
              onPressed: _addModel,
              icon: const Icon(Icons.add),
              label: Text(context.systemCopy('添加模型 ID 和能力')),
            ),
          ],
        ),
        ExpansionTile(
          title: Text(context.systemCopy('价格与预算')),
          subtitle: Text(context.systemCopy('本地预估，以服务商账单为准；未知用量不会计为零')),
          children: [
            for (final m in models)
              ListTile(
                title: Text('${m['provider']} / ${m['id']}'),
                subtitle: Text(
                  (config!['prices'] as Map?)?['${m['provider']}/${m['id']}'] ==
                          null
                      ? '未设置价格'
                      : '已设置独立版本价格',
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _editPrice(m),
                ),
              ),
            ListTile(
              title: Text(context.systemCopy('请求限制和预算提醒')),
              trailing: const Icon(Icons.tune),
              onTap: _editLimits,
            ),
          ],
        ),
        ListTile(
          title: Text(context.systemCopy('本地用量统计')),
          subtitle: Text(context.systemCopy('今日、本周、本月与服务商 / 模型 / 任务')),
          trailing: const Icon(Icons.bar_chart),
          onTap: _usage,
        ),
        Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text(
            context.systemCopy(
              '隐私提示：删除本地对话不能撤回已发给第三方的数据。OpenAI 的非存储请求不等于零保留；服务商可能保留安全日志。服务地区与额度由各服务商决定，ChatGPT 会员不等于 API 额度。',
            ),
          ),
        ),
      ],
    );
  }

  Widget _route(String task, List<Json> models) {
    final route = (config!['routes'] as Map?)?[task] as Map?;
    final items = models
        .where((m) => AiModel.fromJson(m).has(capabilityForTask(task)))
        .toList();
    final current = route == null
        ? null
        : '${route['provider']}|${route['model']}';
    return ListTile(
      title: Text(aiTaskLabel(task, localize: context.systemCopy)),
      trailing: DropdownButton<String>(
        hint: Text(context.systemCopy('发送时选择')),
        value: items.any((m) => '${m['provider']}|${m['id']}' == current)
            ? current
            : null,
        items: [
          for (final m in items)
            DropdownMenuItem(
              value: '${m['provider']}|${m['id']}',
              child: Text('${m['provider']} · ${m['id']}'),
            ),
        ],
        onChanged: busy
            ? null
            : (v) {
                final parts = v!.split('|');
                save({
                  'routes': {
                    ...?config!['routes'] as Json?,
                    task: {'provider': parts[0], 'model': parts[1]},
                  },
                });
              },
      ),
    );
  }

  Future<void> _editPrompt(String id, String defaultValue) async {
    final edit = TextEditingController(
      text: (config!['prompts'] as Map?)?[id] as String? ?? defaultValue,
    );
    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(id),
          content: SizedBox(
            width: 550,
            child: TextField(
              controller: edit,
              minLines: 5,
              maxLines: 12,
              decoration: const InputDecoration(
                helperText: '变量：{{language}}、{{style}}',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                edit.text = defaultValue;
              },
              child: Text(context.systemCopy('恢复默认')),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.systemCopy('取消')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.systemCopy('保存')),
            ),
          ],
        ),
      );
      if (result == true) {
        await save({
          'prompts': {...?config!['prompts'] as Json?, id: edit.text},
        });
      }
    } finally {
      edit.dispose();
    }
  }

  Future<void> _addModel() async {
    final id = TextEditingController(),
        contextLimit = TextEditingController(text: '32000'),
        output = TextEditingController(text: '4096');
    var provider = 'openai', protocol = AiProtocol.responses;
    final caps = <AiCapability>{
      AiCapability.textGeneration,
      AiCapability.streaming,
    };
    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
            title: Text(context.systemCopy('添加模型')),
            content: SizedBox(
              width: 500,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButton<String>(
                      value: provider,
                      items: [
                        for (final p in officialAiBases.keys)
                          DropdownMenuItem(value: p, child: Text(p)),
                      ],
                      onChanged: (v) => update(() {
                        provider = v!;
                        protocol = provider == 'openai'
                            ? AiProtocol.responses
                            : AiProtocol.chat;
                      }),
                    ),
                    TextField(
                      controller: id,
                      decoration: InputDecoration(
                        labelText: context.systemCopy('模型 ID'),
                      ),
                    ),
                    DropdownButton<AiProtocol>(
                      value: protocol,
                      items: [
                        for (final p in AiProtocol.values)
                          DropdownMenuItem(value: p, child: Text(p.name)),
                      ],
                      onChanged: (v) => update(() {
                        protocol = v!;
                        caps.clear();
                        if ({
                          AiProtocol.qwenTts,
                          AiProtocol.openaiTts,
                        }.contains(v)) {
                          caps.add(AiCapability.speechSynthesis);
                        } else if ({
                          AiProtocol.qwenAsr,
                          AiProtocol.openaiAsr,
                        }.contains(v)) {
                          caps.addAll({
                            AiCapability.speechRecognition,
                            AiCapability.audioInput,
                          });
                        } else {
                          caps.addAll({
                            AiCapability.textGeneration,
                            AiCapability.streaming,
                          });
                        }
                      }),
                    ),
                    for (final cap in AiCapability.values.where(
                      (c) => ![
                        AiCapability.toolCalling,
                        AiCapability.structuredOutput,
                      ].contains(c),
                    ))
                      CheckboxListTile(
                        dense: true,
                        title: Text(cap.name),
                        value: caps.contains(cap),
                        onChanged: (v) => update(() {
                          v == true ? caps.add(cap) : caps.remove(cap);
                        }),
                      ),
                    TextField(
                      controller: contextLimit,
                      decoration: InputDecoration(
                        labelText: context.systemCopy('上下文上限'),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    TextField(
                      controller: output,
                      decoration: InputDecoration(
                        labelText: context.systemCopy('输出上限'),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(context.systemCopy('取消')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(context.systemCopy('添加')),
              ),
            ],
          ),
        ),
      );
      if (result == true) {
        final manual = (config!['models'] as List)
            .cast<Json>()
            .where(
              (m) => !aiModelSeeds.any(
                (s) => s.id == m['id'] && s.provider == m['provider'],
              ),
            )
            .toList();
        final model = AiModel(
          id: id.text.trim(),
          provider: provider,
          protocol: protocol,
          capabilities: caps,
          context: int.tryParse(contextLimit.text) ?? 0,
          maxOutput: int.tryParse(output.text) ?? 0,
        );
        await save({
          'models': [...manual, model.toJson()],
        });
      }
    } finally {
      id.dispose();
      contextLimit.dispose();
      output.dispose();
    }
  }

  Future<void> _editPrice(Json model) async {
    final key = '${model['provider']}/${model['id']}';
    final previous = (config!['prices'] as Map?)?[key] as Map? ?? {};
    var mode = previous['mode'] as String? ?? 'tokens',
        currency = previous['currency'] as String? ?? 'USD';
    final controllers = {
      for (final name in [
        'input',
        'output',
        'cached',
        'audioInput',
        'audioOutput',
        'perSecond',
        'perMillionCharacters',
      ])
        name: TextEditingController(text: previous[name]?.toString() ?? ''),
    };
    final date = TextEditingController(
      text:
          previous['effectiveAt'] as String? ??
          DateTime.now().toIso8601String().substring(0, 10),
    );
    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
            title: Text(key),
            content: SizedBox(
              width: 500,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.systemCopy(
                        '输入官方价格并确认币种。文本和图片 Token、音频 Token、音频时长不能混用；未提供的费率留空。',
                      ),
                    ),
                    DropdownButton<String>(
                      value: mode,
                      items: [
                        for (final m in [
                          'tokens',
                          'audio_second',
                          'characters',
                        ])
                          DropdownMenuItem(
                            value: m,
                            child: Text(
                              {
                                'tokens': '每百万 Token',
                                'audio_second': '每秒音频',
                                'characters': '每百万字符',
                              }[m]!,
                            ),
                          ),
                      ],
                      onChanged: (v) => update(() => mode = v!),
                    ),
                    DropdownButton<String>(
                      value: currency,
                      items: [
                        for (final c in ['USD', 'CNY'])
                          DropdownMenuItem(value: c, child: Text(c)),
                      ],
                      onChanged: (v) => update(() => currency = v!),
                    ),
                    for (final name in controllers.keys.where(
                      (k) => mode == 'tokens'
                          ? [
                              'input',
                              'output',
                              'cached',
                              'audioInput',
                              'audioOutput',
                            ].contains(k)
                          : mode == 'audio_second'
                          ? k == 'perSecond'
                          : k == 'perMillionCharacters',
                    ))
                      TextField(
                        controller: controllers[name],
                        decoration: InputDecoration(
                          labelText: {
                            'input': '输入价格',
                            'output': '输出价格',
                            'cached': '缓存命中价格',
                            'audioInput': '音频输入价格',
                            'audioOutput': '音频输出价格',
                            'perSecond': '每秒价格',
                            'perMillionCharacters': '每百万字符价格',
                          }[name],
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                    TextField(
                      controller: date,
                      decoration: InputDecoration(
                        labelText: context.systemCopy('生效日期 YYYY-MM-DD'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(context.systemCopy('取消')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(context.systemCopy('保存价格版本')),
              ),
            ],
          ),
        ),
      );
      if (result == true) {
        await save({
          'prices': {
            ...?config!['prices'] as Json?,
            key: {
              'mode': mode,
              'currency': currency,
              'effectiveAt': date.text,
              'version': DateTime.now().toUtc().toIso8601String(),
              for (final e in controllers.entries)
                if (e.value.text.trim().isNotEmpty)
                  e.key: double.tryParse(e.value.text),
            },
          },
        });
      }
    } finally {
      for (final c in controllers.values) {
        c.dispose();
      }
      date.dispose();
    }
  }

  Future<void> _editLimits() async {
    final previous = config!['limits'] as Json? ?? {};
    final labels = {
      'maxOutput': '单次最大输出 Token（默认8192）',
      'maxCharacters': '请求最大字符数（含历史，默认50000）',
      'timeoutSeconds': '请求超时秒数（1–600）',
      'maxConcurrent': '并发请求数（1–4）',
      'dailyBudget': '每日提醒金额',
      'monthlyBudget': '每月提醒金额',
      'confirmCost': '高成本确认金额',
      'requestCostLimit': '单次估算费用限制（未知时拒绝）',
    };
    final controllers = {
      for (final k in labels.keys)
        k: TextEditingController(text: previous[k]?.toString() ?? ''),
    };
    var currency = previous['currency'] as String? ?? 'USD';
    try {
      final result = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, update) => AlertDialog(
            title: Text(context.systemCopy('本地预算与请求限制')),
            content: SizedBox(
              width: 500,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.systemCopy(
                        '提醒不能控制其他软件的 API 消耗。单次限制依据估算，无法保证供应商账户绝对不超支；取消或失败仍可能产生费用。',
                      ),
                    ),
                    DropdownButton<String>(
                      value: currency,
                      items: [
                        for (final c in ['USD', 'CNY'])
                          DropdownMenuItem(value: c, child: Text(c)),
                      ],
                      onChanged: (v) => update(() => currency = v!),
                    ),
                    for (final e in labels.entries)
                      TextField(
                        controller: controllers[e.key],
                        decoration: InputDecoration(labelText: e.value),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(context.systemCopy('取消')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(context.systemCopy('保存')),
              ),
            ],
          ),
        ),
      );
      if (result == true) {
        await save({
          'limits': {
            'currency': currency,
            for (final e in controllers.entries)
              if (e.value.text.trim().isNotEmpty)
                e.key: e.key.startsWith('max') || e.key == 'timeoutSeconds'
                    ? int.tryParse(e.value.text)
                    : double.tryParse(e.value.text),
          },
        });
      }
    } finally {
      for (final c in controllers.values) {
        c.dispose();
      }
    }
  }

  Future<void> _usage() => run(() async {
    final result = await client!.call('GET', 'usage');
    final rows = (result['items'] as List).cast<Json>();
    if (!mounted) return;
    final now = DateTime.now();
    String summary(Iterable<Json> items) {
      final data = items.toList();
      final currencies = <String, double>{};
      var unknown = 0;
      for (final row in data) {
        if (row['cost'] == null) {
          unknown++;
        } else {
          final c = row['currency'] as String;
          currencies[c] =
              (currencies[c] ?? 0) + (row['cost'] as num).toDouble();
        }
      }
      final durations = data.where((r) => r['duration_ms'] != null).toList();
      final avg = durations.isEmpty
          ? '未知'
          : (durations.fold<num>(0, (n, r) => n + (r['duration_ms'] as num)) /
                    durations.length /
                    1000)
                .toStringAsFixed(2);
      return '${data.length} 次 · 平均 $avg 秒 · ${currencies.entries.map((e) => '${e.key} ${e.value.toStringAsFixed(4)}').join(' / ')} · $unknown 次费用未知';
    }

    DateTime time(Json r) =>
        DateTime.parse(r['created_at'] as String).toLocal();
    final week = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.systemCopy('本地 AI 用量')),
        content: SizedBox(
          width: 700,
          height: 550,
          child: ListView(
            children: [
              Text(
                '${context.systemCopy('今日：')}${summary(rows.where((r) => time(r).year == now.year && time(r).month == now.month && time(r).day == now.day))}',
              ),
              Text(
                '${context.systemCopy('本周：')}${summary(rows.where((r) => !time(r).isBefore(week)))}',
              ),
              Text(
                '${context.systemCopy('本月：')}${summary(rows.where((r) => time(r).year == now.year && time(r).month == now.month))}',
              ),
              for (final field in ['provider', 'model', 'task']) ...[
                const Divider(),
                for (final value in rows.map((r) => r[field]).toSet())
                  Text(
                    '${field == 'task' ? aiTaskLabel('$value', localize: context.systemCopy) : value}：${summary(rows.where((r) => r[field] == value))}',
                  ),
              ],
              const Divider(),
              for (final row in rows.take(100))
                ListTile(
                  title: Text(
                    '${row['provider']} · ${row['model']} · ${aiStatusLabel(row['status'], localize: context.systemCopy)}',
                  ),
                  subtitle: Text(
                    '${row['created_at']}\n${aiUsageLabel(row['usage_json'], localize: context.systemCopy)}\n${context.systemCopy('价格快照：')}${aiPriceLabel(row['price_json'], localize: context.systemCopy)}',
                  ),
                ),
            ],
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
  });
}

class _ProviderCard extends StatefulWidget {
  const _ProviderCard({
    required this.config,
    required this.models,
    required this.busy,
    required this.save,
    required this.list,
    super.key,
  });
  final Json config;
  final List<Json> models;
  final bool busy;
  final Future<bool> Function(Json) save;
  final Future<void> Function() list;
  @override
  State<_ProviderCard> createState() => _ProviderCardState();
}

class _ProviderCardState extends State<_ProviderCard> {
  late final base = TextEditingController(
        text: widget.config['baseUrl'] as String,
      ),
      keyInput = TextEditingController(),
      workspace = TextEditingController(
        text: widget.config['workspace'] as String? ?? '',
      ),
      prompt = TextEditingController(
        text: widget.config['systemPrompt'] as String? ?? '',
      );
  late final max = TextEditingController(
        text:
            (widget.config['options'] as Map?)?['maxOutput']?.toString() ??
            '2048',
      ),
      temperature = TextEditingController(
        text:
            (widget.config['options'] as Map?)?['temperature']?.toString() ??
            '',
      ),
      timeout = TextEditingController(
        text:
            (widget.config['options'] as Map?)?['timeoutSeconds']?.toString() ??
            '120',
      );
  late final contextLimit = TextEditingController(
    text: (widget.config['options'] as Map?)?['contextLimit']?.toString() ?? '',
  );
  late String model = widget.config['model'] as String;
  late String? effort =
      (widget.config['options'] as Map?)?['effort'] as String?;
  late bool thinking = (widget.config['options'] as Map?)?['thinking'] != false;
  @override
  void dispose() {
    for (final c in [
      base,
      keyInput,
      workspace,
      prompt,
      max,
      temperature,
      timeout,
      contextLimit,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> save({bool? enabled, bool delete = false}) async {
    final changed = base.text.trim() != widget.config['baseUrl'];
    if (changed) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(context.systemCopy('确认新接口地址')),
          content: Text(
            '密钥与请求将发送至 ${base.text.trim()}。原地址的密钥不会自动复用，请为新地址单独设置密钥。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.systemCopy('取消')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.systemCopy('确认新地址')),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    final selected = widget.models.where((m) => m['id'] == model).firstOrNull;
    final saved = await widget.save({
      'id': widget.config['id'],
      'enabled': enabled ?? widget.config['enabled'],
      'model': model,
      'baseUrl': base.text.trim(),
      'workspace': workspace.text.trim(),
      'systemPrompt': prompt.text,
      'options': {
        'maxOutput': int.tryParse(max.text) ?? 0,
        'timeoutSeconds': int.tryParse(timeout.text) ?? 0,
        if (contextLimit.text.trim().isNotEmpty)
          'contextLimit': int.tryParse(contextLimit.text),
        if (selected?['temperature'] == true && temperature.text.isNotEmpty)
          'temperature': double.tryParse(temperature.text),
        if ((selected?['capabilities'] as List? ?? []).contains(
          'reasoning',
        )) ...{
          'thinking': thinking,
          if (effort != null) 'effort': effort,
        },
      },
      'apiKey': delete ? '' : keyInput.text,
      'deleteKey': delete,
      'confirmEndpoint': changed,
    });
    if (saved) keyInput.clear();
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.models.where((m) => m['id'] == model).firstOrNull;
    final id = widget.config['id'] as String;
    return Card(
      child: ExpansionTile(
        title: Text(
          {'deepseek': 'DeepSeek', 'qwen': 'Qwen', 'openai': 'OpenAI'}[id]!,
        ),
        subtitle: Text(
          '${widget.config['enabled'] == true ? '已启用' : '未启用'} · ${widget.config['hasKey'] == true ? '•••••••• 已安全保存' : '未配置密钥'}',
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  title: Text(context.systemCopy('启用此服务商')),
                  value: widget.config['enabled'] == true,
                  onChanged: widget.busy ? null : (v) => save(enabled: v),
                ),
                TextField(
                  controller: keyInput,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: InputDecoration(
                    labelText: 'API Key',
                    hintText: context.systemCopy('留空保留当前地址的密钥'),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: base,
                  decoration: const InputDecoration(
                    labelText: 'API Base URL（HTTPS）',
                    border: OutlineInputBorder(),
                  ),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => base.text = officialAiBases[id]!,
                    child: Text(context.systemCopy('恢复官方默认接口')),
                  ),
                ),
                if (id == 'qwen') ...[
                  Text(
                    context.systemCopy(
                      '地区与工作空间密钥必须匹配。可使用专属域名 https://工作空间ID.地区.maas.aliyuncs.com/compatible-mode/v1；短音频使用同域名的原生协议。',
                    ),
                  ),
                  DropdownButton<String>(
                    hint: Text(context.systemCopy('选择地区共享接口')),
                    items: const [
                      DropdownMenuItem(
                        value: 'dashscope-intl.aliyuncs.com',
                        child: Text('Singapore'),
                      ),
                      DropdownMenuItem(
                        value: 'dashscope.aliyuncs.com',
                        child: Text('Beijing'),
                      ),
                      DropdownMenuItem(
                        value: 'dashscope-us.aliyuncs.com',
                        child: Text('Virginia'),
                      ),
                      DropdownMenuItem(
                        value: 'cn-hongkong.dashscope.aliyuncs.com',
                        child: Text('Hong Kong'),
                      ),
                    ],
                    onChanged: (v) =>
                        base.text = 'https://$v/compatible-mode/v1',
                  ),
                  TextField(
                    controller: workspace,
                    decoration: InputDecoration(
                      labelText: context.systemCopy('工作空间（备注，专属接口请填写完整域名）'),
                    ),
                  ),
                ],
                DropdownButton<String>(
                  value:
                      widget.models.any(
                        (m) =>
                            m['id'] == model &&
                            (m['capabilities'] as List).contains(
                              'textGeneration',
                            ),
                      )
                      ? model
                      : null,
                  hint: Text(context.systemCopy('默认文本模型')),
                  isExpanded: true,
                  items: [
                    for (final m in widget.models.where(
                      (m) => (m['capabilities'] as List).contains(
                        'textGeneration',
                      ),
                    ))
                      DropdownMenuItem(
                        value: m['id'] as String,
                        child: Text(m['id'] as String),
                      ),
                  ],
                  onChanged: (v) => setState(() => model = v!),
                ),
                if (selected != null)
                  Text(
                    (selected['capabilities'] as List).join(' · '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ExpansionTile(
                  title: Text(context.systemCopy('高级设置')),
                  children: [
                    TextField(
                      controller: max,
                      decoration: InputDecoration(
                        labelText: context.systemCopy('最大输出 Token'),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    TextField(
                      controller: timeout,
                      decoration: InputDecoration(
                        labelText: context.systemCopy('超时秒数（1–600）'),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    TextField(
                      controller: contextLimit,
                      decoration: InputDecoration(
                        labelText: context.systemCopy('上下文预算（保守 Token 上界，可留空）'),
                      ),
                      keyboardType: TextInputType.number,
                    ),
                    if (selected?['temperature'] == true &&
                        !(id == 'deepseek' && thinking))
                      TextField(
                        controller: temperature,
                        decoration: InputDecoration(
                          labelText: context.systemCopy(
                            'Temperature（留空使用服务商默认）',
                          ),
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                      ),
                    if ((selected?['capabilities'] as List? ?? []).contains(
                      'reasoning',
                    )) ...[
                      if (id == 'deepseek')
                        SwitchListTile(
                          title: Text(context.systemCopy('思考模式')),
                          value: thinking,
                          onChanged: (v) => setState(() => thinking = v),
                        ),
                      DropdownButton<String>(
                        hint: Text(context.systemCopy('默认推理强度')),
                        value:
                            (selected?['efforts'] as List? ?? []).contains(
                              effort,
                            )
                            ? effort
                            : null,
                        items: [
                          for (final e
                              in (selected?['efforts'] as List? ?? [])
                                  .cast<String>())
                            DropdownMenuItem(value: e, child: Text(e)),
                        ],
                        onChanged: (v) => setState(() => effort = v),
                      ),
                    ],
                    TextField(
                      controller: prompt,
                      minLines: 2,
                      maxLines: 6,
                      decoration: InputDecoration(
                        labelText: context.systemCopy('附加系统提示词'),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      onPressed: widget.busy ? null : save,
                      child: Text(context.systemCopy('保存')),
                    ),
                    TextButton(
                      onPressed: widget.busy ? null : () => save(delete: true),
                      child: Text(context.systemCopy('删除当前地址密钥')),
                    ),
                    TextButton(
                      onPressed: widget.busy ? null : widget.list,
                      child: Text(context.systemCopy('检查接口和密钥')),
                    ),
                    TextButton(
                      onPressed: () => showAiAssistant(context),
                      child: Text(context.systemCopy('模型测试（可能计费）')),
                    ),
                    TextButton(
                      onPressed: () => launchUrl(
                        Uri.parse(
                          {
                            'deepseek': 'https://platform.deepseek.com/',
                            'qwen': 'https://bailian.console.aliyun.com/',
                            'openai': 'https://platform.openai.com/',
                          }[id]!,
                        ),
                        mode: LaunchMode.externalApplication,
                      ),
                      child: Text(context.systemCopy('官方配置与购买')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
