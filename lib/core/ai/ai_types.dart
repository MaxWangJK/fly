import 'dart:convert';
import 'dart:typed_data';

typedef Json = Map<String, dynamic>;

enum AiCapability {
  textGeneration,
  reasoning,
  streaming,
  imageInput,
  audioInput,
  speechRecognition,
  speechSynthesis,
  structuredOutput,
  toolCalling,
}

enum AiProtocol { chat, responses, qwenAsr, openaiAsr, qwenTts, openaiTts }

const aiTasks = <String>[
  'general_chat',
  'customer_analysis',
  'negotiation_strategy',
  'work_review',
  'task_planning',
  'business_reply',
  'translation',
  'writing_polish',
  'image_understanding',
  'speech_recognition',
  'speech_synthesis',
  'memory_extraction',
  'product_analysis',
  'business_intent',
  'memory_initial_extraction',
  'memory_incremental_update',
  'user_profile_extraction',
  'customer_summary',
  'memory_reanalysis',
  'memory_conflict_resolution',
];

class AiFailure implements Exception {
  const AiFailure(this.code);
  final String code;
  @override
  String toString() => code; // Never include upstream body, URL or credentials.
}

class AiModel {
  const AiModel({
    required this.id,
    required this.provider,
    required this.protocol,
    required this.capabilities,
    this.context = 32000,
    this.maxOutput = 4096,
    this.temperature = false,
    this.efforts = const [],
    this.deprecated = false,
  });
  final String id, provider;
  final AiProtocol protocol;
  final Set<AiCapability> capabilities;
  final int context, maxOutput;
  final bool temperature, deprecated;
  final List<String> efforts;
  bool has(AiCapability capability) => capabilities.contains(capability);
  Json toJson() => {
    'id': id,
    'provider': provider,
    'protocol': protocol.name,
    'capabilities': capabilities.map((e) => e.name).toList(),
    'context': context,
    'maxOutput': maxOutput,
    'temperature': temperature,
    'efforts': efforts,
    'deprecated': deprecated,
  };
  factory AiModel.fromJson(Json j) => AiModel(
    id: j['id'] as String,
    provider: j['provider'] as String,
    protocol: AiProtocol.values.byName(j['protocol'] as String),
    capabilities: (j['capabilities'] as List)
        .map((e) => AiCapability.values.byName(e as String))
        .toSet(),
    context: j['context'] as int? ?? 32000,
    maxOutput: j['maxOutput'] as int? ?? 4096,
    temperature: j['temperature'] == true,
    efforts: (j['efforts'] as List? ?? []).cast<String>(),
    deprecated: j['deprecated'] == true,
  );
}

class AiProviderConfig {
  const AiProviderConfig({
    required this.id,
    required this.baseUrl,
    this.enabled = false,
    this.model = '',
    this.workspace = '',
    this.systemPrompt = '',
    this.options = const {},
  });
  final String id, baseUrl, model, workspace, systemPrompt;
  final bool enabled;
  final Json options;
  Json toJson() => {
    'id': id,
    'baseUrl': baseUrl,
    'enabled': enabled,
    'model': model,
    'workspace': workspace,
    'systemPrompt': systemPrompt,
    'options': options,
  };
  factory AiProviderConfig.fromJson(Json j) => AiProviderConfig(
    id: j['id'] as String,
    baseUrl: j['baseUrl'] as String,
    enabled: j['enabled'] == true,
    model: j['model'] as String? ?? '',
    workspace: j['workspace'] as String? ?? '',
    systemPrompt: j['systemPrompt'] as String? ?? '',
    options: (j['options'] as Map? ?? {}).cast<String, dynamic>(),
  );
}

class AiAttachment {
  const AiAttachment({
    required this.name,
    required this.mime,
    required this.bytes,
  });
  final String name, mime;
  final Uint8List bytes;
  String get dataUrl => 'data:$mime;base64,${base64Encode(bytes)}';
  Json toJson() => {'name': name, 'mime': mime, 'data': base64Encode(bytes)};
  factory AiAttachment.fromJson(Json j) => AiAttachment(
    name: j['name'] as String,
    mime: j['mime'] as String,
    bytes: base64Decode(j['data'] as String),
  );
}

class AiUsage {
  const AiUsage({
    this.input,
    this.output,
    this.cached,
    this.reasoning,
    this.audioSeconds,
    this.imageTokens,
    this.audioInputTokens,
    this.audioOutputTokens,
    this.characters,
  });
  final int? input,
      output,
      cached,
      reasoning,
      imageTokens,
      audioInputTokens,
      audioOutputTokens,
      characters;
  final double? audioSeconds;
  bool get known =>
      input != null ||
      output != null ||
      audioSeconds != null ||
      characters != null;
  Json toJson() => {
    'input': input,
    'output': output,
    'cached': cached,
    'reasoning': reasoning,
    'audioSeconds': audioSeconds,
    'imageTokens': imageTokens,
    'audioInputTokens': audioInputTokens,
    'audioOutputTokens': audioOutputTokens,
    'characters': characters,
    'known': known,
  };
  factory AiUsage.fromJson(Json j) => AiUsage(
    input: j['input'] as int?,
    output: j['output'] as int?,
    cached: j['cached'] as int?,
    reasoning: j['reasoning'] as int?,
    imageTokens: j['imageTokens'] as int?,
    audioInputTokens: j['audioInputTokens'] as int?,
    audioOutputTokens: j['audioOutputTokens'] as int?,
    characters: j['characters'] as int?,
    audioSeconds: (j['audioSeconds'] as num?)?.toDouble(),
  );
}

class AiRequest {
  const AiRequest({
    required this.requestId,
    required this.providerId,
    required this.model,
    required this.taskType,
    required this.messages,
    this.systemPrompt = '',
    this.attachments = const [],
    this.options = const {},
    this.timeout = const Duration(seconds: 120),
    this.stream = true,
  });
  final String requestId, providerId, taskType, systemPrompt;
  final AiModel model;
  final List<Json> messages;
  final List<AiAttachment> attachments;
  final Json options;
  final Duration timeout;
  final bool stream;
}

class AiEvent {
  const AiEvent({this.delta = '', this.usage, this.finishReason, this.audio});
  final String delta;
  final AiUsage? usage;
  final String? finishReason;
  final Uint8List? audio;
}

class AiCancellation {
  bool _cancelled = false;
  final _listeners = <void Function()>[];
  bool get cancelled => _cancelled;
  void onCancel(void Function() listener) {
    if (_cancelled) {
      listener();
    } else {
      _listeners.add(listener);
    }
  }

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final listener in _listeners) {
      listener();
    }
    _listeners.clear();
  }

  void check() {
    if (_cancelled) throw const AiFailure('USER_CANCELLED');
  }
}

abstract interface class AiProvider {
  Stream<AiEvent> generate(
    AiProviderConfig config,
    AiRequest request,
    String key,
    AiCancellation cancellation,
  );
  Future<List<String>> models(
    AiProviderConfig config,
    String key,
    AiCancellation cancellation,
  );
}
