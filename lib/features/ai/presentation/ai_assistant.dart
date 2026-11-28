import '../../../l10n/fly_localizations.dart';
import '../../../shared/design_system/workspace_components.dart';

import 'dart:async';
import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:go_router/go_router.dart';

import '../../../core/ai/ai_types.dart';
import '../../../core/ai/ai_prompts.dart';
import '../../../core/ai/model_registry.dart';
import '../../../core/local_service/business_service.dart';
import 'ai_client.dart';
import 'ai_memory_panel.dart';
import 'ai_markdown.dart';
import 'ai_business_panel.dart';
import 'ai_workflow_panel.dart';
import '../../../core/ai/business/business_access.dart';
import '../../customers/presentation/customer_providers.dart';
import '../../tasks/presentation/task_providers.dart';

Future<void> showAiAssistant(BuildContext context, {Json? businessObject}) =>
    showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        insetPadding: EdgeInsets.all(24),
        child: SizedBox(
          width: 1200,
          height: 850,
          child: AiAssistant(businessObject: businessObject),
        ),
      ),
    );

class AiAssistant extends ConsumerStatefulWidget {
  const AiAssistant({super.key, this.businessObject});
  final Json? businessObject;
  @override
  ConsumerState<AiAssistant> createState() => _AiAssistantState();
}

class _AiAssistantState extends ConsumerState<AiAssistant> {
  final input = TextEditingController();
  Json? config, job;
  List<Json> conversations = [], messages = [], files = [];
  String? conversation, provider, model, error;
  String? uncertainRequest;
  AiClient? ownedClient;
  String task = 'general_chat',
      language = 'English',
      style = '自然商务英语',
      asrLanguage = 'auto';
  bool sending = false, includeHistory = true, stream = true;
  Uint8List? image;
  Timer? poll;
  bool polling = false;
  String businessMode = 'ordinary';
  Json? selectedObject, businessPreview, expressionPreview;
  bool preparingPreferences = false;
  AiClient get client => ref.read(aiClientProvider)!;
  @override
  void initState() {
    super.initState();
    ownedClient = ref.read(aiClientProvider);
    if (widget.businessObject != null) {
      selectedObject = widget.businessObject;
      businessMode = 'object';
      task = 'customer_analysis';
    }
    Future.microtask(load);
  }

  @override
  void dispose() {
    poll?.cancel();
    final transport = ownedClient;
    for (final file in files) {
      transport?.call('DELETE', 'attachments/${file['id']}').ignore();
    }
    input.dispose();
    super.dispose();
  }

  Future<void> load() async {
    try {
      if (ref.read(aiClientProvider) == null) return;
      final c = await client.call('GET', 'configuration');
      final history = await client.call('GET', 'conversations');
      if (!mounted) return;
      setState(() {
        config = c;
        conversations = (history['items'] as List).cast<Json>();
      });
      final enabled = (c['providers'] as List)
          .cast<Json>()
          .where((p) => p['enabled'] == true && p['hasKey'] == true)
          .toList();
      if (provider == null && enabled.isNotEmpty) {
        provider = enabled.first['id'] as String;
        _chooseModel();
      }
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    }
  }

  List<AiModel> get models => (config?['models'] as List? ?? [])
      .map((m) => AiModel.fromJson(m as Json))
      .where((m) => m.provider == provider && m.has(capabilityForTask(task)))
      .toList();
  void _chooseModel() {
    final available = models;
    final preferred = (config?['providers'] as List? ?? [])
        .cast<Json>()
        .where((p) => p['id'] == provider)
        .firstOrNull?['model'];
    if (!available.any((m) => m.id == model)) {
      model =
          available.where((m) => m.id == preferred).firstOrNull?.id ??
          available.firstOrNull?.id;
    }
  }

  void _taskRoute() {
    final route = (config?['routes'] as Map?)?[task] as Map?;
    if (route != null) {
      provider = route['provider'] as String;
      model = route['model'] as String;
    }
    _chooseModel();
  }

  Future<bool> confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(title),
          content: Text(message),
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
  Future<void> openConversation(String id) async {
    try {
      final result = await client.call('GET', 'conversations/$id');
      if (!mounted) return;
      poll?.cancel();
      setState(() {
        conversation = id;
        messages = (result['items'] as List).cast<Json>();
        job = (result['jobs'] as List? ?? []).cast<Json>().lastOrNull;
        error = job?['error'] == null ? null : aiError(job!['error'] as String);
      });
      if (running) {
        poll = Timer.periodic(
          const Duration(milliseconds: 500),
          (_) => _refreshJob(),
        );
      }
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    }
  }

  Future<void> attach(bool audio) async {
    try {
      final selected = await openFile(
        acceptedTypeGroups: [
          XTypeGroup(
            label: audio ? '音频' : '图片',
            extensions: audio
                ? ['wav', 'mp3']
                : ['png', 'jpg', 'jpeg', 'webp', 'gif'],
          ),
        ],
      );
      if (selected == null) return;
      if (await selected.length() > 7 * 1024 * 1024) {
        throw const AiFailure('FILE_TOO_LARGE');
      }
      final ext = selected.name.split('.').last.toLowerCase();
      final mime = audio
          ? (ext == 'wav' ? 'audio/wav' : 'audio/mpeg')
          : 'image/${ext == 'jpg' ? 'jpeg' : ext}';
      final bytes = await selected.readAsBytes();
      final saved = await client.call(
        'POST',
        'attachments',
        body: {
          'name': selected.name,
          'mime': mime,
          'data': base64Encode(bytes),
        },
      );
      if (!mounted) return;
      setState(() {
        files.add(saved);
        if (!audio) image = bytes;
        if (audio) {
          task = 'speech_recognition';
          _taskRoute();
        }
      });
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    }
  }

  Future<void> preparePreferences() async {
    if (preparingPreferences || provider == null || input.text.trim().isEmpty) {
      return;
    }
    setState(() => preparingPreferences = true);
    try {
      final c = (config!['providers'] as List).cast<Json>().firstWhere(
        (p) => p['id'] == provider,
      );
      final body = {
        'provider': provider,
        'baseUrl': c['baseUrl'],
        'question': input.text,
      };
      final preview = await client.call(
        'POST',
        'memory/preferences',
        body: body,
      );
      if (!mounted) return;
      final excluded = <String>{};
      final result = await showDialog<Json>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, set) => AlertDialog(
            title: Text(context.systemCopy('本次表达偏好与术语')),
            content: SizedBox(
              width: 600,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.systemCopy(
                        '仅主动使用已确认的用户/企业表达偏好与术语，不读取其他客户记忆。实际发送仍需确认接收方。',
                      ),
                    ),
                    for (final m in (preview['memories'] as List).cast<Json>())
                      CheckboxListTile(
                        title: Text(m['title'] as String),
                        subtitle: Text(m['content'] as String),
                        value: !excluded.contains(m['id']),
                        onChanged: (v) => set(() {
                          if (v == true) {
                            excluded.remove(m['id']);
                          } else {
                            excluded.add(m['id'] as String);
                          }
                        }),
                      ),
                    if ((preview['memories'] as List).isEmpty)
                      Text(context.systemCopy('暂无已确认且获此接收方授权的相关偏好。')),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.pop(ctx, <String, dynamic>{'clear': true}),
                child: Text(context.systemCopy('不使用')),
              ),
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(context.systemCopy('取消')),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.pop(ctx, {'excluded': excluded.toList()}),
                child: Text(context.systemCopy('使用所选偏好')),
              ),
            ],
          ),
        ),
      );
      if (result == null || !mounted) return;
      final selected = result['clear'] == true
          ? null
          : await client.call(
              'POST',
              'memory/preferences',
              body: {...body, 'excludedMemories': result['excluded']},
            );
      if (mounted) setState(() => expressionPreview = selected);
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      if (mounted) setState(() => preparingPreferences = false);
    }
  }

  Future<void> send({bool regenerate = false}) async {
    if (sending ||
        uncertainRequest != null ||
        provider == null ||
        model == null) {
      return;
    }
    final text = regenerate
        ? (messages.where((m) => m['role'] == 'user').lastOrNull?['content']
                  as String? ??
              input.text)
        : input.text;
    if (text.trim().isEmpty && files.isEmpty) return;
    if (!regenerate && RegExp(r'^(?:请)?记住(?:我的|：|:)').hasMatch(text.trim())) {
      await showFlyMemory(
        context,
        client: client,
        subject: selectedObject,
        initialText: text.trim().replaceFirst(RegExp(r'^(?:请)?记住[：:]?'), ''),
      );
      return;
    }
    if (businessMode != 'ordinary' &&
        ![
          'translation',
          'writing_polish',
          'speech_recognition',
          'speech_synthesis',
        ].contains(task)) {
      if (businessPreview?['question'] != text ||
          businessPreview?['provider'] != provider ||
          businessPreview?['baseUrl'] != businessTarget['baseUrl']) {
        await prepareScope(question: text);
      }
      if (businessPreview == null || businessPreview?['question'] != text) {
        return;
      }
    } else {
      businessPreview = null;
    }
    final c = (config!['providers'] as List).cast<Json>().firstWhere(
      (p) => p['id'] == provider,
    );
    final ids = files.map((f) => f['id']).toList();
    final expression =
        businessMode == 'ordinary' &&
            {
              'general_chat',
              'translation',
              'writing_polish',
              'business_reply',
            }.contains(task)
        ? expressionPreview
        : null;
    if (expression != null &&
        (expression['question'] != text ||
            expression['provider'] != provider ||
            expression['baseUrl'] != c['baseUrl'] ||
            includeHistory ||
            ids.isNotEmpty)) {
      setState(() => error = '表达偏好范围已变化，请重新预览；本次使用偏好时请关闭历史和附件。');
      return;
    }
    if (!await confirm(
      '发送给 $provider · $model',
      '${expression == null ? '' : '本次另包含你已预览的 ${expression['memoryCount']} 条表达偏好与术语。\n'}'
          '内容将从本机直接发送至 ${c['baseUrl']}。\n${includeHistory ? '包含当前对话中普通消息；旧业务分析不自动重发' : '只发送本次输入'}；附件 ${files.length} 个。${businessPreview == null ? '' : '\n业务上下文 ${businessPreview!['recordCount']} 条，${businessPreview!['bytes']} 字节；${businessPreview!['sensitive'] == true ? '含敏感类别' : '基本业务类别'}。'}\n此操作可能产生 API 费用；价格和用量缺失时费用显示未知。Fly 不接收正文或密钥。${task == 'speech_synthesis' ? (provider == 'qwen' ? '\n生成音频由服务商临时存储后下载至本机；声音为 AI 合成。' : '\n本次只合成语音文件，不使用麦克风；声音为 AI 合成。') : ''}',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() {
      sending = true;
      error = null;
      job = null;
    });
    final body = <String, dynamic>{
      'requestId': const Uuid().v4(),
      'conversationId': conversation,
      'provider': provider,
      'model': model,
      'task': task,
      'input': text,
      if (businessPreview != null)
        'businessPreview': businessPreview!['previewId'],
      if (expression != null) 'memoryContext': expression['memoryContext'],
      'stream': stream,
      'attachments': ids,
      'variables': {'language': language, 'style': style},
      if (task == 'speech_recognition') 'options': {'language': asrLanguage},
      'regenerate': regenerate,
      'consent': {
        'provider': provider,
        'baseUrl': c['baseUrl'],
        'attachments': ids,
        'history': includeHistory,
        'temporaryAudioStorage':
            task == 'speech_synthesis' && provider == 'qwen',
      },
    };
    uncertainRequest = body['requestId'] as String;
    try {
      Json started;
      try {
        started = await client.call('POST', 'requests', body: body);
      } catch (e) {
        if (!e.toString().contains('BUDGET_CONFIRMATION_REQUIRED')) rethrow;
        // The service explicitly rejected this attempt before creating a job.
        // Declining the budget prompt must not leave an uncertain paid request.
        uncertainRequest = null;
        if (!mounted || !await confirm('预算提醒', '已达到预算提醒，或存在无法统计的费用。仍继续本次请求？')) {
          return;
        }
        uncertainRequest = body['requestId'] as String;
        started = await client.call(
          'POST',
          'requests',
          body: {...body, 'confirmBudget': true},
        );
      }
      if (!mounted) return;
      uncertainRequest = null;
      conversation = started['conversation_id'] as String;
      input.clear();
      businessPreview = null;
      files = [];
      image = null;
      final result = await client.call('GET', 'conversations/$conversation');
      if (!mounted) return;
      setState(() {
        job = started;
        messages = (result['items'] as List).cast<Json>();
      });
      await _refreshJob();
      if (mounted &&
          job != null &&
          ['queued', 'running'].contains(job!['status'])) {
        poll = Timer.periodic(
          const Duration(milliseconds: 500),
          (_) => _refreshJob(),
        );
      }
      await load();
    } catch (e) {
      if (e is BusinessFailure && e.status < 500) uncertainRequest = null;
      if (mounted) setState(() => error = aiError(e));
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Json get businessTarget {
    final c = (config?['providers'] as List? ?? [])
        .cast<Json>()
        .where((c) => c['id'] == provider)
        .firstOrNull;
    return {
      'provider': c?['id'] ?? 'local',
      'baseUrl': c?['baseUrl'] ?? 'local',
    };
  }

  Future<void> prepareScope({String? question}) async {
    if (config?['businessAccessVersion'] != BusinessAccess.version) {
      setState(() {
        businessPreview = null;
        error = '当前后台服务版本不支持业务助手。请先结束AI请求，在后台设置停止旧服务，再关闭并重新打开Fly。';
      });
      return;
    }
    final text = question ?? input.text;
    if (text.trim().isEmpty) {
      setState(() => error = '请先输入本次问题，再选择业务范围。');
      return;
    }
    try {
      final m = models.where((m) => m.id == model).firstOrNull;
      final safeBudget = ((m?.context ?? 32000) - 10000).clamp(
        1000,
        BusinessAccess.maxBytes,
      );
      final p = await prepareBusinessScope(
        context,
        client,
        businessTarget,
        text,
        object: businessMode == 'object' ? selectedObject : null,
        contextBytes: safeBudget,
        model: model,
      );
      if (mounted) {
        setState(() {
          businessPreview = p;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    }
  }

  Json? get analysisMetadata {
    try {
      return (jsonDecode(job?['options_json'] as String? ?? '{}')
              as Json)['business']
          as Json?;
    } on FormatException {
      return null;
    }
  }

  void openBusinessSource(Json source) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return;
    String? route;
    if (source['module'] == 'customers' || source['customerId'] != null) {
      ref.read(selectedCustomerIdProvider.notifier).state =
          (source['customerId'] ?? source['id']) as String;
      route = '/customers/all';
    } else if (source['module'] == 'tasks') {
      ref.read(selectedTaskIdProvider.notifier).state = source['id'] as String;
      route = '/tasks/all';
    }
    if (route != null) {
      if (Navigator.of(context).canPop()) Navigator.pop(context);
      router.go(route);
    }
  }

  Future<void> _refreshJob() async {
    if (polling || job == null) return;
    polling = true;
    try {
      final result = await client.call('GET', 'requests/${job!['id']}');
      if (!mounted) return;
      setState(() => job = result);
      if (!['queued', 'running'].contains(result['status'])) {
        poll?.cancel();
        final turns = await client.call('GET', 'conversations/$conversation');
        if (!mounted) return;
        setState(() {
          messages = (turns['items'] as List).cast<Json>();
          if (result['error'] != null) {
            error = aiError(result['error'] as String);
          }
        });
      }
    } catch (e) {
      poll?.cancel();
      if (mounted) setState(() => error = aiError(e));
    } finally {
      polling = false;
    }
  }

  bool get running =>
      job != null && ['queued', 'running'].contains(job!['status']);
  Future<void> _recoverRequest() async {
    final id = uncertainRequest;
    if (id == null) return;
    try {
      final result = await client.call('GET', 'requests/$id');
      if (!mounted) return;
      conversation = result['conversation_id'] as String;
      uncertainRequest = null;
      await openConversation(conversation!);
    } catch (e) {
      if (e is BusinessFailure && e.status == 404) uncertainRequest = null;
      if (mounted) setState(() => error = aiError(e));
    }
  }

  Future<void> _viewAttachment(String id) async {
    try {
      final file = await client.call('GET', 'attachments/$id');
      final bytes = base64Decode(file['data'] as String);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(file['name'] as String),
          content: SizedBox(
            width: 650,
            height: 450,
            child: (file['mime'] as String).startsWith('image/')
                ? Image.memory(
                    bytes,
                    fit: BoxFit.contain,
                    cacheWidth: 1600,
                    errorBuilder: (_, _, _) =>
                        Text(context.systemCopy('图片无法解码。')),
                  )
                : Center(
                    child: Text(
                      context.systemCopy(
                        '音频保存在本机，可导出后使用系统播放器播放。AI 合成声音不是真人录音。',
                      ),
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(context.systemCopy('关闭')),
            ),
            FilledButton(
              onPressed: () async {
                final target = await getSaveLocation(
                  suggestedName: file['name'] as String,
                );
                if (target == null) return;
                await XFile.fromData(
                  bytes,
                  mimeType: file['mime'] as String,
                  name: file['name'] as String,
                ).saveTo(target.path);
              },
              child: Text(context.systemCopy('导出文件')),
            ),
          ],
        ),
      );
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    }
  }

  Future<void> _correctTranscript() async {
    final edit = TextEditingController(text: job!['content'] as String);
    try {
      final changed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(context.systemCopy('修正语音识别结果')),
          content: SizedBox(
            width: 550,
            child: TextField(controller: edit, minLines: 5, maxLines: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(context.systemCopy('取消')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.systemCopy('保留修正版')),
            ),
          ],
        ),
      );
      if (changed != true) return;
      await client.call(
        'POST',
        'requests/${job!['id']}/correction',
        body: {'content': edit.text},
      );
      if (mounted) input.text = edit.text;
      if (conversation != null) await openConversation(conversation!);
    } catch (e) {
      if (mounted) setState(() => error = aiError(e));
    } finally {
      edit.dispose();
    }
  }

  Widget _conversationHistory() => ListView(
    children: [
      for (final c in conversations)
        ListTile(
          selected: conversation == c['id'],
          title: Text(
            c['title'] as String,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          onTap: running ? null : () => openConversation(c['id'] as String),
          trailing: IconButton(
            tooltip: context.systemCopy('删除本地历史'),
            icon: const Icon(Icons.delete_outline, size: 18),
            onPressed: running
                ? null
                : () async {
                    if (!await confirm(
                      '删除对话',
                      '删除本地对话及独占附件；保留不含正文的用量凭证供预算核对。不会删除服务商已处理的数据。',
                    )) {
                      return;
                    }
                    try {
                      await client.call('DELETE', 'conversations/${c['id']}');
                      if (conversation == c['id']) {
                        conversation = null;
                        messages = [];
                        job = null;
                      }
                      await load();
                    } catch (e) {
                      if (mounted) {
                        setState(() => error = aiError(e));
                      }
                    }
                  },
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (ref.watch(aiClientProvider) == null || config == null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FlyPageHeader(
              title: 'Fly AI',
              actions: [
                IconButton(
                  tooltip: context.l10n.t('close'),
                  onPressed: Navigator.of(context).canPop()
                      ? () => Navigator.pop(context)
                      : null,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Expanded(
              child: Center(
                child: ref.read(aiClientProvider) == null
                    ? Text(
                        context.l10n.t('aiServiceUnavailable'),
                        textAlign: TextAlign.center,
                      )
                    : error != null
                    ? FlyErrorState(
                        message: context.systemCopy(error!),
                        onRetry: load,
                      )
                    : Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator.adaptive(),
                          const SizedBox(height: 16),
                          Text(context.l10n.t('aiConfigurationLoading')),
                        ],
                      ),
              ),
            ),
          ],
        ),
      );
    }
    final enabled = (config?['providers'] as List? ?? [])
        .cast<Json>()
        .where((p) => p['enabled'] == true && p['hasKey'] == true)
        .toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Fly AI',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
              ),
              if (MediaQuery.sizeOf(context).width < 1100)
                TextButton.icon(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (dialog) => AlertDialog(
                      title: Text(context.l10n.t('aiHistory')),
                      content: SizedBox(
                        width: 380,
                        height: 420,
                        child: _conversationHistory(),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialog),
                          child: Text(context.l10n.t('close')),
                        ),
                      ],
                    ),
                  ),
                  icon: const Icon(Icons.chat_bubble_outline),
                  label: Text(context.l10n.t('aiHistory')),
                ),
              if (businessMode == 'ordinary' &&
                  {
                    'general_chat',
                    'translation',
                    'writing_polish',
                    'business_reply',
                  }.contains(task))
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: input,
                  builder: (context, value, _) => IconButton(
                    tooltip: expressionPreview == null
                        ? '主动选择表达偏好与术语'
                        : '本次已选 ${expressionPreview!['memoryCount']} 条表达偏好，点击调整',
                    onPressed:
                        running ||
                            preparingPreferences ||
                            provider == null ||
                            input.text.trim().isEmpty
                        ? null
                        : preparePreferences,
                    icon: Icon(
                      Icons.translate_outlined,
                      color: expressionPreview == null
                          ? null
                          : Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
              TextButton.icon(
                onPressed: running
                    ? null
                    : () => showBusinessWorkflow(
                        context,
                        client,
                        object: selectedObject,
                        initial: selectedObject?['type'] == 'customer'
                            ? 'customer_analysis'
                            : 'daily_plan',
                      ),
                icon: const Icon(Icons.auto_awesome_outlined),
                label: Text(context.systemCopy('业务工作流')),
              ),
              TextButton.icon(
                onPressed: () => showFlyMemory(
                  context,
                  client: client,
                  subject: selectedObject,
                ),
                icon: const Icon(Icons.psychology_outlined),
                label: Text(context.systemCopy('长期记忆')),
              ),
              TextButton.icon(
                onPressed: running
                    ? null
                    : () => showBusinessAnalysisHistory(
                        context,
                        client,
                        onOpenSource: openBusinessSource,
                      ),
                icon: const Icon(Icons.history),
                label: Text(context.systemCopy('业务分析历史')),
              ),
              TextButton.icon(
                onPressed: running
                    ? null
                    : () {
                        poll?.cancel();
                        setState(() {
                          conversation = null;
                          messages = [];
                          job = null;
                          error = null;
                          files = [];
                          image = null;
                        });
                      },
                icon: const Icon(Icons.add),
                label: Text(context.systemCopy('新建对话')),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: Row(
            children: [
              Offstage(
                offstage: MediaQuery.sizeOf(context).width < 1100,
                child: SizedBox(width: 210, child: _conversationHistory()),
              ),
              if (MediaQuery.sizeOf(context).width >= 1100)
                const VerticalDivider(width: 1),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      if (config == null) const LinearProgressIndicator(),
                      if (config != null &&
                          enabled.isEmpty &&
                          businessMode == 'ordinary')
                        Padding(
                          padding: EdgeInsets.all(12),
                          child: Text(
                            context.systemCopy(
                              '请先在设置 → AI 配置任意一家服务商和 API Key。基础业务不受影响。',
                            ),
                          ),
                        ),
                      Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          DropdownButton<String>(
                            value: businessMode,
                            items: [
                              DropdownMenuItem(
                                value: 'ordinary',
                                child: Text(context.systemCopy('普通 AI')),
                              ),
                              DropdownMenuItem(
                                enabled:
                                    config?['businessAccessVersion'] ==
                                    BusinessAccess.version,
                                value: 'business',
                                child: Text(context.systemCopy('Fly 业务助手')),
                              ),
                              DropdownMenuItem(
                                enabled:
                                    config?['businessAccessVersion'] ==
                                    BusinessAccess.version,
                                value: 'object',
                                child: Text(context.systemCopy('指定业务对象')),
                              ),
                            ],
                            onChanged: running
                                ? null
                                : (v) => setState(() {
                                    businessMode = v!;
                                    if (businessMode != 'ordinary' &&
                                        provider == null) {
                                      provider = 'local';
                                    }
                                    businessPreview = null;
                                  }),
                          ),
                          if (businessMode == 'object')
                            TextButton.icon(
                              icon: const Icon(Icons.person_search_outlined),
                              label: Text(
                                selectedObject == null
                                    ? '选择客户 / 任务 / 产品'
                                    : '对象：${selectedObject!['id']}',
                              ),
                              onPressed: running
                                  ? null
                                  : () async {
                                      final o = await selectBusinessObject(
                                        context,
                                        client,
                                        businessTarget,
                                      );
                                      if (mounted && o != null) {
                                        setState(() {
                                          selectedObject = o;
                                          businessPreview = null;
                                        });
                                      }
                                    },
                            ),
                          if (businessMode != 'ordinary')
                            TextButton.icon(
                              onPressed: running ? null : prepareScope,
                              icon: const Icon(Icons.preview_outlined),
                              label: Text(context.systemCopy('查询并预览业务范围')),
                            ),
                          DropdownButton<String>(
                            hint: Text(context.systemCopy('服务商')),
                            value:
                                enabled.any((p) => p['id'] == provider) ||
                                    businessMode != 'ordinary' &&
                                        provider == 'local'
                                ? provider
                                : null,
                            items: [
                              if (businessMode != 'ordinary')
                                DropdownMenuItem(
                                  value: 'local',
                                  child: Text(context.systemCopy('仅本地查询')),
                                ),
                              for (final c in enabled)
                                DropdownMenuItem(
                                  value: c['id'] as String,
                                  child: Text(c['id'] as String),
                                ),
                            ],
                            onChanged: running
                                ? null
                                : (v) => setState(() {
                                    provider = v;
                                    businessPreview = null;
                                    model = null;
                                    _chooseModel();
                                  }),
                          ),
                          DropdownButton<String>(
                            hint: Text(context.systemCopy('模型')),
                            value: models.any((m) => m.id == model)
                                ? model
                                : null,
                            items: [
                              for (final m in models)
                                DropdownMenuItem(
                                  value: m.id,
                                  child: Text(m.id),
                                ),
                            ],
                            onChanged: running
                                ? null
                                : (v) => setState(() {
                                    model = v;
                                    businessPreview = null;
                                  }),
                          ),
                          DropdownButton<String>(
                            value: task,
                            items: [
                              for (final t in [
                                'general_chat',
                                'customer_analysis',
                                'negotiation_strategy',
                                'work_review',
                                'task_planning',
                                'translation',
                                'writing_polish',
                                'business_reply',
                                'image_understanding',
                                'product_analysis',
                                'speech_recognition',
                                'speech_synthesis',
                              ])
                                DropdownMenuItem(
                                  value: t,
                                  child: Text(
                                    {
                                      'general_chat': '对话',
                                      'customer_analysis': '客户分析',
                                      'negotiation_strategy': '谈判策略',
                                      'work_review': '工作复盘',
                                      'task_planning': '任务规划',
                                      'translation': '翻译',
                                      'writing_polish': '商务润色',
                                      'business_reply': '客户回复',
                                      'image_understanding': '分析图片',
                                      'product_analysis': '产品分析',
                                      'speech_recognition': '语音转文字',
                                      'speech_synthesis': '语音合成',
                                    }[t]!,
                                  ),
                                ),
                            ],
                            onChanged: running
                                ? null
                                : (v) => setState(() {
                                    task = v!;
                                    model = null;
                                    _taskRoute();
                                  }),
                          ),
                          if (task == 'speech_recognition')
                            DropdownButton<String>(
                              value: asrLanguage,
                              items: [
                                DropdownMenuItem(
                                  value: 'auto',
                                  child: Text(context.systemCopy('自动识别语言')),
                                ),
                                DropdownMenuItem(
                                  value: 'zh',
                                  child: Text(context.systemCopy('中文语音')),
                                ),
                                DropdownMenuItem(
                                  value: 'en',
                                  child: Text('English audio'),
                                ),
                              ],
                              onChanged: running
                                  ? null
                                  : (v) => setState(() => asrLanguage = v!),
                            ),
                          if (task == 'translation')
                            DropdownButton<String>(
                              value: language,
                              items: [
                                for (final l in [
                                  'English',
                                  '中文',
                                  'Español',
                                  'Français',
                                  'Deutsch',
                                  'العربية',
                                ])
                                  DropdownMenuItem(value: l, child: Text(l)),
                              ],
                              onChanged: (v) => setState(() => language = v!),
                            ),
                          if ([
                            'translation',
                            'writing_polish',
                            'business_reply',
                          ].contains(task))
                            DropdownButton<String>(
                              value: style,
                              items: [
                                for (final s in aiWritingStyles)
                                  DropdownMenuItem(value: s, child: Text(s)),
                              ],
                              onChanged: (v) => setState(() => style = v!),
                            ),
                        ],
                      ),
                      Expanded(
                        child: ListView(
                          children: [
                            if (messages.isEmpty && job == null)
                              Padding(
                                padding: EdgeInsets.all(24),
                                child: Text(
                                  context.systemCopy(
                                    '粘贴文字，或主动选择图片、短音频。不会自动检索客户或其他业务资料。',
                                  ),
                                ),
                              ),
                            for (final m in messages)
                              Container(
                                margin: const EdgeInsets.symmetric(vertical: 8),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: m['role'] == 'user'
                                      ? Theme.of(context)
                                            .colorScheme
                                            .surfaceContainerHighest
                                      : null,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          m['role'] == 'user'
                                              ? '你'
                                              : m['role'] == 'partial'
                                              ? 'Fly AI（未完成）'
                                              : 'Fly AI',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const Spacer(),
                                        if (m['role'] == 'assistant')
                                          IconButton(
                                            tooltip: context.systemCopy('复制'),
                                            icon: const Icon(
                                              Icons.copy,
                                              size: 17,
                                            ),
                                            onPressed: () => Clipboard.setData(
                                              ClipboardData(
                                                text: m['content'] as String,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    AiMarkdown(m['content'] as String),
                                    Wrap(
                                      children: [
                                        for (final id in (jsonDecode(
                                          m['attachments_json'] as String? ??
                                              '[]',
                                        ) as List))
                                          TextButton.icon(
                                            icon: const Icon(
                                              Icons.attach_file,
                                              size: 16,
                                            ),
                                            label: Text(
                                              context.systemCopy('查看附件'),
                                            ),
                                            onPressed: () =>
                                                _viewAttachment(id as String),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            if (job != null &&
                                (running || job!['status'] != 'succeeded') &&
                                !messages.any(
                                  (m) =>
                                      m['request_id'] == job!['id'] &&
                                      m['role'] == 'partial',
                                ))
                              AiMarkdown(job!['content'] as String? ?? ''),
                            if (job != null)
                              Text(
                                '${job!['provider']} · ${job!['model']} · ${aiStatusLabel(job!['status'], localize: context.systemCopy)}\n${context.systemCopy('用量：')}${aiUsageLabel(job!['usage_json'], localize: context.systemCopy)}\n${context.systemCopy('预估费用：')}${job!['cost'] ?? '未知'} ${job!['currency'] ?? ''}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            if (analysisMetadata != null && job != null)
                              TextButton.icon(
                                icon: const Icon(Icons.source_outlined),
                                label: Text(
                                  context.systemCopy('查看业务分析、来源与人工备注'),
                                ),
                                onPressed: running
                                    ? null
                                    : () => showBusinessAnalysis(
                                        context,
                                        client,
                                        job!['id'] as String,
                                        onOpenSource: openBusinessSource,
                                      ),
                              ),
                            if (job?['finish_reason'] == 'length')
                              Padding(
                                padding: EdgeInsets.symmetric(vertical: 8),
                                child: Text(
                                  context.systemCopy(
                                    '已达到输出上限，内容可能不完整。可调整输出长度后重新生成，可能产生额外费用。',
                                  ),
                                ),
                              ),
                            if (job?['task'] == 'speech_recognition' &&
                                job?['status'] == 'succeeded')
                              TextButton(
                                onPressed: _correctTranscript,
                                child: Text(context.systemCopy('修正识别结果（保留原文）')),
                              ),
                            if (job?['task'] == 'speech_recognition' &&
                                job?['status'] == 'succeeded')
                              TextButton(
                                onPressed: () => showBusinessWorkflow(
                                  context,
                                  client,
                                  initial: 'business_translation',
                                  initialText:
                                      messages
                                          .where(
                                            (m) =>
                                                m['request_id'] == job!['id'] &&
                                                (m['content'] as String)
                                                    .startsWith('修正后的识别文本：\n'),
                                          )
                                          .lastOrNull?['content']
                                          ?.toString()
                                          .replaceFirst('修正后的识别文本：\n', '') ??
                                      job!['content'] as String,
                                ),
                                child: Text(
                                  context.systemCopy('用识别文字生成商务表达（先编辑再预览）'),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (error != null)
                        Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            context.systemCopy(error!),
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      if (businessPreview != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '本地查询：${businessPreview!['recordCount']} 条 · ${businessPreview!['bytes']} 字节${businessPreview!['truncated'] == true ? ' · 已省略部分结果' : ''}；尚未发送给 AI。',
                                ),
                              ),
                              TextButton(
                                onPressed: () => showDialog<void>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: Text(
                                      context.systemCopy('本地查询结果（不调用 AI）'),
                                    ),
                                    content: SizedBox(
                                      width: 700,
                                      height: 500,
                                      child: SingleChildScrollView(
                                        child: SelectableText(
                                          const JsonEncoder.withIndent('  ')
                                              .convert(
                                                businessPreview!['preview'],
                                              ),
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
                                ),
                                child: Text(context.systemCopy('查看结果')),
                              ),
                              IconButton(
                                tooltip: context.systemCopy('移除本次业务上下文'),
                                onPressed: running
                                    ? null
                                    : () => setState(
                                        () => businessPreview = null,
                                      ),
                                icon: const Icon(Icons.close, size: 18),
                              ),
                            ],
                          ),
                        ),
                      if (uncertainRequest != null)
                        TextButton(
                          onPressed: _recoverRequest,
                          child: Text(context.systemCopy('查询上次请求状态，避免重复计费')),
                        ),
                      if (image != null)
                        SizedBox(
                          height: 100,
                          child: Image.memory(
                            image!,
                            fit: BoxFit.contain,
                            cacheWidth: 400,
                          ),
                        ),
                      Wrap(
                        children: [
                          for (final f in files)
                            InputChip(
                              label: Text(f['name'] as String),
                              onDeleted: () => setState(() {
                                unawaited(
                                  client
                                      .call('DELETE', 'attachments/${f['id']}')
                                      .catchError(
                                        (Object _) => <String, dynamic>{},
                                      ),
                                );
                                files.remove(f);
                                image = null;
                              }),
                            ),
                        ],
                      ),
                      TextField(
                        controller: input,
                        minLines: 2,
                        maxLines: 5,
                        decoration: InputDecoration(
                          hintText: context.systemCopy('输入内容；识别结果可复制到这里修正。'),
                          border: OutlineInputBorder(),
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          IconButton(
                            tooltip: context.systemCopy('选择图片'),
                            onPressed: running ? null : () => attach(false),
                            icon: const Icon(Icons.image_outlined),
                          ),
                          IconButton(
                            tooltip: context.systemCopy('选择短音频'),
                            onPressed: running ? null : () => attach(true),
                            icon: const Icon(Icons.audio_file_outlined),
                          ),
                          FilterChip(
                            label: Text(context.systemCopy('发送当前对话历史')),
                            selected: includeHistory,
                            onSelected: running
                                ? null
                                : (v) => setState(() => includeHistory = v),
                          ),
                          FilterChip(
                            label: Text(context.systemCopy('流式输出')),
                            selected: stream,
                            onSelected: running
                                ? null
                                : (v) => setState(() => stream = v),
                          ),
                          if (running)
                            TextButton(
                              onPressed: () async {
                                try {
                                  await client.call(
                                    'POST',
                                    'requests/${job!['id']}/cancel',
                                    body: {},
                                  );
                                  await _refreshJob();
                                } catch (e) {
                                  if (mounted) {
                                    setState(() => error = aiError(e));
                                  }
                                }
                              },
                              child: Text(context.systemCopy('停止生成')),
                            )
                          else ...[
                            TextButton(
                              onPressed: sending || messages.isEmpty
                                  ? null
                                  : () => send(regenerate: true),
                              child: Text(context.systemCopy('重新生成')),
                            ),
                            FilledButton(
                              onPressed: sending || model == null ? null : send,
                              child: Text(sending ? '正在提交…' : '发送'),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
