import '../../../shared/design_system/responsive_layout.dart';

import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ai/ai_types.dart';
import '../../../core/local_service/desktop_service_controller.dart';
import '../../../core/local_service/service_client.dart';

final aiClientProvider = Provider<AiClient?>((ref) {
  if (isMobilePlatform) return null;
  final service = ref.watch(desktopServiceProvider);
  return service == null ? null : AiClient(service.client);
});

class AiClient {
  AiClient(this.service);
  final ServiceClient service;
  Future<Json> call(String method, String path, {Json? body}) => service
      .request(
        method,
        '/v1/ai/$path',
        body:
            body ??
            (method == 'POST' || method == 'PUT' ? <String, dynamic>{} : null),
      )
      .timeout(const Duration(seconds: 30));
}

String _unchanged(String text) => text;

String aiStatusLabel(Object? status, {String Function(String)? localize}) =>
    (localize ?? _unchanged)(
      const {
            'queued': '等待处理',
            'running': '生成中',
            'succeeded': '已完成',
            'failed': '失败',
            'cancelled': '已停止',
            'interrupted': '已中断',
          }[status] ??
          '未知状态',
    );

String aiTaskLabel(String task, {String Function(String)? localize}) =>
    (localize ?? _unchanged)(
      const {
            'general_chat': '普通对话',
            'customer_analysis': '客户分析',
            'negotiation_strategy': '谈判策略',
            'work_review': '工作复盘',
            'task_planning': '任务规划',
            'business_reply': '商务回复',
            'translation': '翻译',
            'writing_polish': '商务润色',
            'image_understanding': '图片理解',
            'speech_recognition': '语音转文字',
            'speech_synthesis': '文字转语音',
            'memory_extraction': '摘要提取',
            'product_analysis': '产品分析',
            'business_intent': '业务问题解析（只读规划）',
            'memory_initial_extraction': '首次记忆提取',
            'memory_incremental_update': '记忆增量更新',
            'user_profile_extraction': '业务画像候选',
            'customer_summary': '客户长期摘要',
            'memory_reanalysis': '记忆重新分析',
            'memory_conflict_resolution': '记忆冲突说明',
          }[task] ??
          task,
    );

Map<String, dynamic> _aiRecord(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is! String) return {};
  try {
    final parsed = jsonDecode(value);
    return parsed is Map<String, dynamic> ? parsed : {};
  } on FormatException {
    return {};
  }
}

String aiUsageLabel(Object? value, {String Function(String)? localize}) {
  final copy = localize ?? _unchanged;
  final usage = _aiRecord(value);
  const labels = {
    'input': '输入 Token',
    'output': '输出 Token',
    'cached': '缓存 Token',
    'reasoning': '推理 Token',
    'imageTokens': '图片 Token',
    'audioInputTokens': '音频输入 Token',
    'audioOutputTokens': '音频输出 Token',
    'audioSeconds': '音频秒数',
    'characters': '字符数',
  };
  final parts = [
    for (final entry in labels.entries)
      if (usage[entry.key] is num) '${copy(entry.value)} ${usage[entry.key]}',
  ];
  return parts.isEmpty ? copy('未知') : parts.join(' · ');
}

String aiPriceLabel(Object? value, {String Function(String)? localize}) {
  final copy = localize ?? _unchanged;
  final price = _aiRecord(value);
  if (price.isEmpty) return copy('未配置，费用未知');
  const labels = {
    'input': '输入/百万 Token',
    'output': '输出/百万 Token',
    'cached': '缓存/百万 Token',
    'audioInput': '音频输入/百万 Token',
    'audioOutput': '音频输出/百万 Token',
    'perSecond': '每秒音频',
    'perMillionCharacters': '每百万字符',
  };
  return [
    '${copy('版本')} ${price['version'] ?? copy('未知')}',
    '${copy('生效')} ${price['effectiveAt'] ?? copy('未知')}',
    for (final entry in labels.entries)
      if (price[entry.key] is num)
        '${copy(entry.value)} ${price[entry.key]} ${price['currency'] ?? ''}',
  ].join(' · ');
}

String aiError(Object error) {
  final code = error.toString();
  const messages = <String, String>{
    'INVALID_WORKFLOW': '工作流范围、对象、日期或任务草稿无效，请检查后重试。',
    'WORKFLOW_ALREADY_RUNNING': '同范围请求正在生成，请打开行动与历史查看，或停止原请求后再生成。',
    'WORKFLOW_NO_PRODUCTS': '本地未找到匹配产品。请调整关键词，不会调用模型或编造产品。',
    'INVALID_WORKFLOW_OUTPUT': '模型返回的业务结构无效或不完整；没有执行任何建议，不会自动重试。',
    'WORKFLOW_CUSTOMER_REQUIRED': '请先选择一个真实客户。',
    'WORKFLOW_PREVIEW_EXPIRED': '工作流预览已过期，请重新查询。',
    'WORKFLOW_CONFIRMATION_REQUIRED': '请在本机界面明确确认后继续。',
    'WORKFLOW_WRITE_PERMISSION_REQUIRED': '本机任务写入尚未开启。预览后逐项确认才能创建任务。',
    'WORKFLOW_ACTION_STALE': '关联对象、来源或授权已变化，请刷新分析后重新确认。',
    'WORKFLOW_ACTION_EXPIRED': '这条行动已过期，请重新分析并确认。',
    'WORKFLOW_APPROVAL_EXPIRED': '任务确认预览已失效，请重新打开并核对。',
    'WORKFLOW_ACTION_VERSION_CONFLICT': '行动状态已变化，请刷新后重试，不会重复创建任务。',
    'INVALID_MEMORY': '记忆内容、类型、日期或范围不符合要求，请检查后重试。',
    'INVALID_MEMORY_COMMAND': '记忆操作缺少有效的请求标识。',
    'MEMORY_DISABLED': '长期记忆已停用。可以查看和管理已有记忆，启用后再提取或使用。',
    'MEMORY_PREVIEW_REQUIRED': '请从长期记忆入口选择资料并预览后再提取。',
    'MEMORY_PREVIEW_EXPIRED': '记忆预览已过期，请重新选择范围。',
    'MEMORY_CONTEXT_STALE': '记忆、来源或权限已变化，请重新预览。',
    'MEMORY_VERSION_CONFLICT': '这条记忆已被其他操作更新，请刷新后重试。',
    'MEMORY_SUBJECT_INVALID': '关联对象无效或不属于当前范围，请重新选择客户或产品。',
    'MEMORY_INVALID_OUTPUT': '模型返回的结构无效或不完整，已有记忆保留；不会自动重试。',
    'MEMORY_INVALID_SOURCE': '模型引用的依据不存在，未保存这些候选记忆。',
    'MEMORY_ANALYSIS_BUSY': '这个对象已有记忆分析任务，请先查看或停止该任务。',
    'MEMORY_ANALYSIS_INVALID': '历史分析的来源已失效或不适用于当前接收方，请重新选择资料。',
    'MEMORY_CONFIRMATION_REQUIRED': '此操作需要你在界面明确确认。',
    'MEMORY_CONFLICT_REQUIRES_RESOLUTION': '请先核对冲突项并选择采用内容，不能直接确认冲突记忆。',
    'MEMORY_NO_EVIDENCE': '范围内没有可处理的完整记录，请调整范围或分页。',
    'MEMORY_SENSITIVE_CREDENTIAL': '内容疑似包含认证密钥，请移除后再保存。',
    'BUSINESS_PERMISSION_DENIED': '未获此类别授权。请在设置 → AI → 业务数据权限中为当前接收方开启所需类别。',
    'INVALID_BUSINESS_QUERY': '业务查询条件无效，请检查日期、必填对象及数量。',
    'BUSINESS_TOOL_NOT_FOUND': '此查询工具不可用，不执行任意数据库或文件操作。',
    'BUSINESS_TARGET_NOT_AUTHORIZED': '接收方或接口已变化，请重新授权并预览。',
    'BUSINESS_CONTEXT_STALE': '来源或授权已改变，请重新查询并预览后再发送。',
    'BUSINESS_CONTEXT_EXPIRED': '业务预览已过期，请重新查询后再发送。',
    'BUSINESS_QUERY_LIMIT': '单次最多四个业务查询，同时最多两个本地查询。请缩小范围。',
    'BUSINESS_QUERY_TIMEOUT': '本地查询超时，请缩小范围；尚未调用模型。',
    'LOCAL_STORAGE_ERROR': '结果未能完整保存。请先复制内容、检查磁盘空间，再重启本地服务；不要直接重复收费请求。',
    'AUDIO_TOO_LONG': '音频超过五分钟，请截取后重试。',
    'INVALID_API_KEY': '密钥无效、未配置或已删除。',
    'NETWORK_ERROR': '网络连接失败，请检查服务地区和接口地址。',
    'TIMEOUT': '请求超时，可能已经产生费用，请检查后手动重试。',
    'RATE_LIMIT': '服务商限流，请稍后手动重试。',
    'INSUFFICIENT_QUOTA': '余额或额度不足。',
    'MODEL_NOT_FOUND': '模型不存在或当前地区无法使用。',
    'MODEL_ACCESS_DENIED': '当前密钥无权使用该模型，请检查地区和模型授权。',
    'MODEL_NOT_SUPPORTED': '模型不支持当前任务或参数，请选择兼容模型。',
    'SELECT_PROVIDER': '请选择服务商和模型。',
    'CONTEXT_TOO_LONG': '输入或对话历史过长，请新建对话或缩短内容。',
    'OUTPUT_LIMIT': '输出长度超过模型或本地限制。',
    'FILE_TOO_LARGE': '附件超过 7 MB，请缩小后重试。',
    'UNSUPPORTED_FILE_TYPE': '文件格式不支持或文件内容与类型不符。',
    'USER_CANCELLED': '已停止，已发送请求仍可能计费。',
    'PROVIDER_ERROR': '服务商处理失败，请检查模型及接口协议。',
    'STREAM_INTERRUPTED': '输出中断，已收到的内容已保留。',
    'INVALID_REQUEST': '配置或请求内容无效。',
    'PROVIDER_DISABLED': '请先启用服务商。',
    'LOCAL_COST_LIMIT': '无法估算费用或超过本地单次限制，请检查价格和预算。',
    'CONCURRENCY_LIMIT': '已有请求正在执行，请稍候。',
    'BUDGET_CONFIRMATION_REQUIRED': '达到预算提醒，请确认后重试。',
    'CONFIRM_ENDPOINT': '修改接口后，密钥和内容将发送至新地址，请明确确认。',
    'PRIVACY_CONFIRMATION_REQUIRED': '请确认本次服务商、对话历史及附件授权。',
    'REQUEST_RUNNING': '请先停止正在生成的请求。',
    'PROCESS_INTERRUPTED': '上次服务退出中断了请求；不会自动重复调用。',
  };
  for (final entry in messages.entries) {
    if (code == entry.key || code.endsWith(': ${entry.key}')) {
      return entry.value;
    }
  }
  return '操作失败，请检查本地服务连接和配置。';
}
