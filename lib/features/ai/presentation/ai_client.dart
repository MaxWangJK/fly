import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ai/ai_types.dart';
import '../../../core/local_service/desktop_service_controller.dart';
import '../../../core/local_service/service_client.dart';

final aiClientProvider = Provider<AiClient?>((ref) {
  final service = ref.watch(desktopServiceProvider);
  return service == null ? null : AiClient(service.client);
});

class AiClient {
  AiClient(this.service);
  final ServiceClient service;
  Future<Json> call(String method, String path, {Json? body}) => service
      .request(method, '/v1/ai/$path', body: body)
      .timeout(const Duration(seconds: 30));
}

String aiError(Object error) {
  final code = error.toString();
  const messages = <String, String>{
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
