import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'ai_types.dart';
import 'model_registry.dart';
import 'openai_speech.dart';

class AiHttpResponse {
  const AiHttpResponse(this.status, this.bytes, {this.contentType = ''});
  final int status;
  final Stream<List<int>> bytes;
  final String contentType;
}

abstract interface class AiHttpTransport {
  Future<AiHttpResponse> send(
    Uri uri,
    String key,
    AiCancellation cancel, {
    String method = 'POST',
    List<int>? body,
    String contentType = 'application/json',
  });
}

class NativeAiHttpTransport implements AiHttpTransport {
  @override
  Future<AiHttpResponse> send(
    Uri uri,
    String key,
    AiCancellation cancel, {
    String method = 'POST',
    List<int>? body,
    String contentType = 'application/json',
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    cancel.onCancel(() => client.close(force: true));
    try {
      cancel.check();
      final request = await client.openUrl(method, uri);
      request.followRedirects = false;
      request.persistentConnection = false;
      if (key.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $key');
      }
      request.headers.set(HttpHeaders.contentTypeHeader, contentType);
      if (body != null) {
        request.contentLength = body.length;
        request.add(body);
      }
      final response = await request.close();
      Stream<List<int>> consume() async* {
        try {
          yield* response;
        } finally {
          client.close(force: true);
        }
      }

      return AiHttpResponse(
        response.statusCode,
        consume(),
        contentType: response.headers.contentType?.mimeType ?? '',
      );
    } catch (_) {
      client.close(force: true);
      rethrow;
    }
  }
}

/// Incremental UTF-8, CRLF and multi-line SSE, with bounded event sizes.
Stream<Json> decodeAiSse(Stream<List<int>> bytes) async* {
  Stream<List<int>> bounded() async* {
    var total = 0;
    await for (final chunk in bytes) {
      total += chunk.length;
      if (total > 16 * 1024 * 1024) throw const AiFailure('PROVIDER_ERROR');
      yield chunk;
    }
  }

  var data = <String>[];
  var size = 0;
  await for (final line
      in bounded().transform(utf8.decoder).transform(const LineSplitter())) {
    if (line.isEmpty) {
      if (data.isNotEmpty) {
        final value = data.join('\n');
        if (value == '[DONE]') {
          yield {'_done': true};
        } else {
          final parsed = jsonDecode(value);
          if (parsed is! Json) throw const AiFailure('PROVIDER_ERROR');
          yield parsed;
        }
      }
      data = [];
      size = 0;
    } else if (line.startsWith('data:')) {
      final value = line.substring(5).replaceFirst(RegExp(r'^ '), '');
      size += value.length;
      if (size > 1024 * 1024) throw const AiFailure('PROVIDER_ERROR');
      data.add(value);
    }
  }
  // An unfinished event is never silently considered a successful completion.
  if (data.isNotEmpty) throw const AiFailure('STREAM_INTERRUPTED');
}

Future<Uint8List> _bounded(
  Stream<List<int>> bytes, [
  int max = 16 * 1024 * 1024,
]) async {
  final result = BytesBuilder();
  await for (final chunk in bytes) {
    if (result.length + chunk.length > max) {
      throw const AiFailure('PROVIDER_ERROR');
    }
    result.add(chunk);
  }
  return result.takeBytes();
}

AiFailure mapAiHttpError(int status, Json body) {
  final error = body['error'] as Map?;
  final code = '${error?['code'] ?? body['code'] ?? ''}'.toLowerCase();
  if (code.contains('quota') ||
      code.contains('balance') ||
      code.contains('insufficient')) {
    return const AiFailure('INSUFFICIENT_QUOTA');
  }
  if (code.contains('context') || code.contains('max_tokens')) {
    return const AiFailure('CONTEXT_TOO_LONG');
  }
  return AiFailure(switch (status) {
    401 => 'INVALID_API_KEY',
    402 => 'INSUFFICIENT_QUOTA',
    403 => 'MODEL_ACCESS_DENIED',
    404 => 'MODEL_NOT_FOUND',
    429 => 'RATE_LIMIT',
    400 || 422 => 'INVALID_REQUEST',
    _ => 'PROVIDER_ERROR',
  });
}

AiUsage parseAiUsage(Json j, {bool responses = false}) {
  final inputDetails =
      (j['input_tokens_details'] ?? j['prompt_tokens_details']) as Map? ?? {};
  final outputDetails =
      (j['output_tokens_details'] ?? j['completion_tokens_details']) as Map? ??
      {};
  return AiUsage(
    input: (j['input_tokens'] ?? j['prompt_tokens']) as int?,
    output: (j['output_tokens'] ?? j['completion_tokens']) as int?,
    cached:
        (inputDetails['cached_tokens'] ?? j['prompt_cache_hit_tokens']) as int?,
    reasoning: outputDetails['reasoning_tokens'] as int?,
    imageTokens: inputDetails['image_tokens'] as int?,
    audioInputTokens: inputDetails['audio_tokens'] as int?,
    audioOutputTokens: outputDetails['audio_tokens'] as int?,
    audioSeconds: ((j['duration'] ?? j['seconds']) as num?)?.toDouble(),
    characters: j['characters'] as int?,
  );
}

/// Separate wire protocols share HTTP plumbing only; no universal parameter bag.
class OfficialAiProvider implements AiProvider {
  OfficialAiProvider({AiHttpTransport? transport})
    : transport = transport ?? NativeAiHttpTransport();
  final AiHttpTransport transport;

  @override
  Future<List<String>> models(
    AiProviderConfig config,
    String key,
    AiCancellation cancellation,
  ) async {
    final base = validateAiBase(config.baseUrl);
    final timer = Timer(const Duration(seconds: 20), cancellation.cancel);
    try {
      final response = await transport.send(
        base.replace(path: '${base.path}/models'),
        key,
        cancellation,
        method: 'GET',
      );
      final body =
          jsonDecode(utf8.decode(await _bounded(response.bytes))) as Json;
      if (response.status != 200) throw mapAiHttpError(response.status, body);
      return (body['data'] as List)
          .map((e) => (e as Map)['id'] as String)
          .toList();
    } on AiFailure {
      rethrow;
    } catch (_) {
      throw const AiFailure('NETWORK_ERROR');
    } finally {
      timer.cancel();
    }
  }

  @override
  Stream<AiEvent> generate(
    AiProviderConfig config,
    AiRequest request,
    String key,
    AiCancellation cancellation,
  ) async* {
    if (request.providerId != config.id ||
        request.model.provider != config.id) {
      throw const AiFailure('INVALID_REQUEST');
    }
    if (request.model.protocol == AiProtocol.openaiTts) {
      yield* OpenAiSpeech().synthesize(config, request, key, cancellation);
      return;
    }
    var timedOut = false;
    final timer = Timer(request.timeout, () {
      timedOut = true;
      cancellation.cancel();
    });
    try {
      cancellation.check();
      final base = validateAiBase(config.baseUrl);
      final protocol = request.model.protocol;
      var path =
          '${base.path}/${protocol == AiProtocol.responses ? 'responses' : 'chat/completions'}';
      var contentType = 'application/json';
      List<int> bytes;
      if (protocol == AiProtocol.openaiAsr) {
        path = '${base.path}/audio/transcriptions';
        final boundary = 'fly-${request.requestId.replaceAll('-', '')}';
        contentType = 'multipart/form-data; boundary=$boundary';
        final builder = BytesBuilder();
        builder.add(
          utf8.encode(
            '--$boundary\r\nContent-Disposition: form-data; name="model"\r\n\r\n${request.model.id}\r\n',
          ),
        );
        if (request.options['language'] is String &&
            request.options['language'] != 'auto') {
          builder.add(
            utf8.encode(
              '--$boundary\r\nContent-Disposition: form-data; name="languages[]"\r\n\r\n${request.options['language']}\r\n',
            ),
          );
        }
        final audio = request.attachments.single;
        builder.add(
          utf8.encode(
            '--$boundary\r\nContent-Disposition: form-data; name="file"; filename="audio.${audio.mime == 'audio/wav' ? 'wav' : 'mp3'}"\r\nContent-Type: ${audio.mime}\r\n\r\n',
          ),
        );
        builder.add(audio.bytes);
        builder.add(utf8.encode('\r\n--$boundary--\r\n'));
        bytes = builder.takeBytes();
      } else if (protocol == AiProtocol.qwenAsr) {
        // Native ASR has a distinct endpoint and body, not Chat Completions.
        path =
            '${base.path.replaceFirst(RegExp(r'/compatible-mode/v1$'), '/api/v1')}/services/aigc/multimodal-generation/generation';
        bytes = utf8.encode(
          jsonEncode({
            'model': request.model.id,
            'input': {
              'messages': [
                {
                  'role': 'user',
                  'content': [
                    {
                      'type': 'input_audio',
                      'input_audio': {
                        'data': request.attachments.single.dataUrl.replaceFirst(
                          'data:audio/mpeg;',
                          'data:audio/mp3;',
                        ),
                      },
                    },
                  ],
                },
              ],
            },
            'parameters': {
              if (request.options['language'] is String &&
                  request.options['language'] != 'auto')
                'language_hints': [request.options['language']],
              'format': request.attachments.single.mime == 'audio/wav'
                  ? 'wav'
                  : 'mp3',
            },
          }),
        );
      } else if (protocol == AiProtocol.qwenTts) {
        path =
            '${base.path.replaceFirst(RegExp(r'/compatible-mode/v1$'), '/api/v1')}/services/audio/tts/SpeechSynthesizer';
        bytes = utf8.encode(
          jsonEncode({
            'model': request.model.id,
            'input': {
              'text_prompt': request.messages.last['content'],
              'format': 'wav',
              'sample_rate': 24000,
              'channels': 1,
              'enable_aigc_tag': true,
            },
          }),
        );
      } else {
        bytes = utf8.encode(jsonEncode(buildGenerationBody(config, request)));
      }
      final response = await transport.send(
        base.replace(path: path),
        key,
        cancellation,
        body: bytes,
        contentType: contentType,
      );
      if (response.status != 200) {
        Json body = {};
        try {
          body = jsonDecode(
            utf8.decode(await _bounded(response.bytes, 1024 * 1024)),
          ) as Json;
        } catch (_) {
          /* Safe code only. */
        }
        throw mapAiHttpError(response.status, body);
      }
      if (request.stream &&
          (protocol == AiProtocol.chat || protocol == AiProtocol.responses)) {
        var finished = false;
        await for (final event in decodeAiSse(response.bytes)) {
          cancellation.check();
          if (event['_done'] == true) {
            finished = true;
            continue;
          }
          if (event['error'] != null ||
              event['type'] == 'error' ||
              event['type'] == 'response.failed') {
            throw mapAiHttpError(500, event);
          }
          if (protocol == AiProtocol.responses) {
            if (event['type'] == 'response.output_text.delta' ||
                event['type'] == 'response.refusal.delta') {
              yield AiEvent(delta: event['delta'] as String? ?? '');
            }
            if (event['type'] == 'response.completed' ||
                event['type'] == 'response.incomplete') {
              final result = event['response'] as Json;
              yield AiEvent(
                usage: parseAiUsage(
                  (result['usage'] as Json?) ?? {},
                  responses: true,
                ),
                finishReason: event['type'] == 'response.incomplete'
                    ? 'length'
                    : 'stop',
              );
              finished = true;
            }
          } else {
            for (final choice in event['choices'] as List? ?? []) {
              // Never display or persist intermediate reasoning_content.
              yield AiEvent(
                delta: (choice['delta'] as Map?)?['content'] as String? ?? '',
                finishReason: choice['finish_reason'] as String?,
              );
              if (choice['finish_reason'] != null) finished = true;
            }
            if (event['usage'] is Json) {
              yield AiEvent(usage: parseAiUsage(event['usage'] as Json));
            }
          }
        }
        if (!finished) throw const AiFailure('STREAM_INTERRUPTED');
      } else {
        final body =
            jsonDecode(utf8.decode(await _bounded(response.bytes))) as Json;
        if (body['code'] != null && body['output'] == null) {
          throw mapAiHttpError(500, body);
        }
        final usage = body['usage'] as Json? ?? {};
        if (protocol == AiProtocol.qwenTts) {
          final audio = ((body['output'] as Map)['audio'] as Map);
          final uri = Uri.parse(audio['url'] as String);
          // Provider-owned temporary storage only; never send the API key to it.
          if (uri.scheme != 'https' ||
              !uri.host.endsWith('.aliyuncs.com') ||
              uri.userInfo.isNotEmpty ||
              uri.hasFragment) {
            throw const AiFailure('AUDIO_DOWNLOAD_NOT_ALLOWED');
          }
          final download = await transport.send(
            uri,
            '',
            cancellation,
            method: 'GET',
          );
          if (download.status != 200) throw const AiFailure('PROVIDER_ERROR');
          yield AiEvent(
            delta: 'AI 生成语音（非真人录音）',
            audio: await _bounded(download.bytes, 7 * 1024 * 1024),
            usage: parseAiUsage(usage),
            finishReason: 'stop',
          );
        } else if (protocol == AiProtocol.openaiAsr) {
          yield AiEvent(
            delta: body['text'] as String,
            usage: parseAiUsage(usage),
            finishReason: 'stop',
          );
        } else if (protocol == AiProtocol.qwenAsr) {
          yield AiEvent(
            delta: (body['output'] as Map)['text'] as String,
            usage: parseAiUsage(usage),
            finishReason: 'stop',
          );
        } else if (protocol == AiProtocol.responses) {
          final text = <String>[];
          for (final item in body['output'] as List? ?? []) {
            if (item['type'] != 'message') continue;
            for (final content in item['content'] as List? ?? []) {
              if (content['type'] == 'output_text') {
                text.add(content['text'] as String);
              }
              if (content['type'] == 'refusal') {
                text.add(content['refusal'] as String);
              }
            }
          }
          yield AiEvent(
            delta: text.join(),
            usage: parseAiUsage(usage, responses: true),
            finishReason: body['status'] == 'incomplete' ? 'length' : 'stop',
          );
        } else {
          final choice = (body['choices'] as List).first as Map;
          yield AiEvent(
            delta: (choice['message'] as Map)['content'] as String? ?? '',
            usage: parseAiUsage(usage),
            finishReason: choice['finish_reason'] as String? ?? 'stop',
          );
        }
      }
      cancellation.check();
    } on AiFailure {
      if (timedOut) throw const AiFailure('TIMEOUT');
      rethrow;
    } on Object {
      if (timedOut) throw const AiFailure('TIMEOUT');
      if (cancellation.cancelled) throw const AiFailure('USER_CANCELLED');
      throw const AiFailure('NETWORK_ERROR');
    } finally {
      timer.cancel();
    }
  }
}

Json buildGenerationBody(AiProviderConfig config, AiRequest request) {
  final responses = request.model.protocol == AiProtocol.responses;
  final messages = request.messages
      .map((m) => <String, dynamic>{'role': m['role'], 'content': m['content']})
      .toList();
  if (request.attachments.isNotEmpty) {
    final last = messages.last;
    last['content'] = [
      {'type': responses ? 'input_text' : 'text', 'text': last['content']},
      for (final file in request.attachments)
        if (responses)
          {'type': 'input_image', 'image_url': file.dataUrl}
        else
          {
            'type': 'image_url',
            'image_url': {'url': file.dataUrl},
          },
    ];
  }
  final body = <String, dynamic>{
    'model': request.model.id,
    if (config.id == 'deepseek' &&
        request.options['userId'] is String &&
        RegExp(r'^[a-f0-9]{64}$').hasMatch(request.options['userId'] as String))
      'user_id': request.options['userId'],
    'stream': request.stream,
    if (responses) ...{
      'store': false,
      'instructions': request.systemPrompt,
      'input': messages,
      'max_output_tokens': request.options['maxOutput'] ?? 2048,
    } else ...{
      'messages': [
        if (request.systemPrompt.isNotEmpty)
          {'role': 'system', 'content': request.systemPrompt},
        ...messages,
      ],
      'max_tokens': request.options['maxOutput'] ?? 2048,
      if (request.stream) 'stream_options': {'include_usage': true},
    },
  };
  if (request.model.has(AiCapability.reasoning)) {
    if (responses && request.model.efforts.isNotEmpty) {
      body['reasoning'] = {
        'effort': request.options['effort'] ?? request.model.efforts.first,
      };
    } else if (config.id == 'deepseek') {
      body['thinking'] = {
        'type': request.options['thinking'] == false ? 'disabled' : 'enabled',
      };
      if (request.options['thinking'] != false) {
        body['reasoning_effort'] = request.options['effort'] ?? 'high';
      }
    } else if (config.id == 'qwen') {
      body['enable_thinking'] = request.options['thinking'] == true;
    }
  }
  if (request.model.temperature &&
      request.options['temperature'] != null &&
      !(config.id == 'deepseek' && request.options['thinking'] != false)) {
    body['temperature'] = request.options['temperature'];
  }
  if (config.id == 'deepseek' && request.options['workflowSchema'] != null ||
      request.taskType == 'business_intent' ||
      config.id == 'deepseek' &&
          {
            'memory_initial_extraction',
            'memory_incremental_update',
            'user_profile_extraction',
            'customer_summary',
            'memory_reanalysis',
            'memory_conflict_resolution',
          }.contains(request.taskType)) {
    if (config.id != 'deepseek' ||
        !request.model.has(AiCapability.structuredOutput) ||
        request.model.protocol != AiProtocol.chat) {
      throw const AiFailure('MODEL_NOT_SUPPORTED');
    }
    body['response_format'] = {'type': 'json_object'};
  }
  return body;
}
