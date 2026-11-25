import 'ai_types.dart';

const officialAiBases = <String, String>{
  'deepseek': 'https://api.deepseek.com',
  'qwen': 'https://dashscope-intl.aliyuncs.com/compatible-mode/v1',
  'openai': 'https://api.openai.com/v1',
};

const aiModelSeeds = <AiModel>[
  AiModel(
    id: 'deepseek-flash',
    provider: 'deepseek',
    protocol: AiProtocol.chat,
    capabilities: {
      AiCapability.textGeneration,
      AiCapability.streaming,
      AiCapability.reasoning,
      AiCapability.structuredOutput,
    },
    context: 1000000,
    maxOutput: 393216,
    temperature: true,
    efforts: ['low', 'high', 'max'],
  ),
  AiModel(
    id: 'deepseek-v4-pro',
    provider: 'deepseek',
    protocol: AiProtocol.chat,
    capabilities: {
      AiCapability.textGeneration,
      AiCapability.streaming,
      AiCapability.reasoning,
      AiCapability.structuredOutput,
    },
    context: 1000000,
    maxOutput: 393216,
    temperature: true,
    efforts: ['low', 'high', 'max'],
  ),
  AiModel(
    id: 'qwen-plus',
    provider: 'qwen',
    protocol: AiProtocol.chat,
    capabilities: {AiCapability.textGeneration, AiCapability.streaming},
    temperature: true,
  ),
  AiModel(
    id: 'qwen3-vl-plus',
    provider: 'qwen',
    protocol: AiProtocol.chat,
    capabilities: {
      AiCapability.textGeneration,
      AiCapability.streaming,
      AiCapability.imageInput,
    },
  ),
  AiModel(
    id: 'qwen-audio-3.1-asr-flash',
    provider: 'qwen',
    protocol: AiProtocol.qwenAsr,
    capabilities: {AiCapability.speechRecognition, AiCapability.audioInput},
  ),
  AiModel(
    id: 'gpt-6.2-astra',
    provider: 'openai',
    protocol: AiProtocol.responses,
    capabilities: {
      AiCapability.textGeneration,
      AiCapability.streaming,
      AiCapability.reasoning,
      AiCapability.imageInput,
    },
    context: 1050000,
    maxOutput: 128000,
    efforts: ['low', 'medium', 'high'],
  ),
  AiModel(
    id: 'gpt-6.2-sol',
    provider: 'openai',
    protocol: AiProtocol.responses,
    capabilities: {
      AiCapability.textGeneration,
      AiCapability.streaming,
      AiCapability.reasoning,
      AiCapability.imageInput,
    },
    context: 1050000,
    maxOutput: 128000,
    efforts: ['low', 'medium', 'high'],
  ),
  AiModel(
    id: 'qwen-audio-3.1-tts-next',
    provider: 'qwen',
    protocol: AiProtocol.qwenTts,
    capabilities: {AiCapability.speechSynthesis},
  ),
  AiModel(
    id: 'gpt-transcribe',
    provider: 'openai',
    protocol: AiProtocol.openaiAsr,
    capabilities: {AiCapability.speechRecognition, AiCapability.audioInput},
  ),
  AiModel(
    id: 'gpt-realtime-2.1-mini',
    provider: 'openai',
    protocol: AiProtocol.openaiTts,
    capabilities: {AiCapability.speechSynthesis},
    context: 128000,
    maxOutput: 32000,
  ),
];

AiCapability capabilityForTask(String task) => switch (task) {
  'business_intent' => AiCapability.structuredOutput,
  'speech_recognition' => AiCapability.speechRecognition,
  'speech_synthesis' => AiCapability.speechSynthesis,
  'image_understanding' => AiCapability.imageInput,
  _ => AiCapability.textGeneration,
};

/// No routing retries or implicit fallback after an upstream request.
AiModel routeAiTask(
  String task,
  List<AiModel> models,
  List<AiProviderConfig> providers, {
  String? provider,
  String? model,
  Map<String, dynamic> routes = const {},
}) {
  if (!aiTasks.contains(task)) throw const AiFailure('INVALID_REQUEST');
  final explicit = routes[task] as Map?;
  provider ??= explicit?['provider'] as String?;
  model ??= explicit?['model'] as String?;
  final enabled = providers.where((p) => p.enabled).map((p) => p.id).toSet();
  final compatible = models
      .where(
        (m) =>
            enabled.contains(m.provider) &&
            !m.deprecated &&
            m.has(capabilityForTask(task)) &&
            (provider == null || m.provider == provider) &&
            (model == null || m.id == model),
      )
      .toList();
  if (compatible.isEmpty) throw const AiFailure('MODEL_NOT_SUPPORTED');
  // A single enabled provider works for every compatible task. On an ambiguous
  // configuration the UI must choose; never silently send data to another one.
  if (provider == null &&
      compatible.map((m) => m.provider).toSet().length > 1) {
    throw const AiFailure('SELECT_PROVIDER');
  }
  final preferred = providers
      .where((p) => p.id == compatible.first.provider)
      .first
      .model;
  return compatible.where((m) => m.id == preferred).firstOrNull ??
      compatible.first;
}

Uri validateAiBase(String value) {
  final uri = Uri.tryParse(value);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.path.contains('..') ||
      uri.host == 'world-workshop.cn' ||
      uri.host.endsWith('.world-workshop.cn')) {
    throw const AiFailure('INVALID_BASE_URL');
  }
  return uri.replace(path: uri.path.replaceAll(RegExp(r'/+$'), ''));
}
