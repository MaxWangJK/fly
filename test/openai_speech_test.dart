import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/audio_validation.dart';
import 'package:fly/core/ai/openai_speech.dart';

class _Connector implements AiSpeechConnector {
  final controller = StreamController<String>();
  final sent = <Json>[];
  String? key;
  Uri? uri;
  bool completed = true, cancelTest = false, errorTest = false;
  @override
  Future<AiSpeechSession> connect(
    Uri uri,
    String key,
    AiCancellation cancellation,
  ) async {
    this.uri = uri;
    this.key = key;
    controller.add(jsonEncode({'type': 'session.created'}));
    return _Session(this);
  }
}

class _Session implements AiSpeechSession {
  _Session(this.connector);
  final _Connector connector;
  @override
  Stream<String> get events => connector.controller.stream;
  @override
  void send(Json event) {
    connector.sent.add(event);
    if (event['type'] == 'session.update') {
      connector.controller.add(jsonEncode({'type': 'session.updated'}));
    }
    if (event['type'] == 'response.create') {
      if (connector.cancelTest) return;
      if (connector.errorTest) {
        connector.controller.add(
          '{"type":"error","error":{"code":"insufficient_quota","message":"secret upstream payload"}}',
        );
        return;
      }
      connector.controller.add(
        jsonEncode({
          'type': 'response.output_audio.delta',
          'delta': base64Encode(List.filled(48000, 0)),
        }),
      );
      if (connector.completed) {
        connector.controller.add(
          jsonEncode({
            'type': 'response.done',
            'response': {
              'status': 'completed',
              'usage': {
                'input_tokens': 10,
                'output_tokens': 50,
                'input_token_details': {'cached_tokens': 0},
                'output_token_details': {'audio_tokens': 50},
              },
            },
          }),
        );
      } else {
        unawaited(connector.controller.close());
      }
    }
  }

  @override
  Future<void> close() async {
    if (!connector.controller.isClosed) await connector.controller.close();
  }
}

AiRequest _request({Duration timeout = const Duration(seconds: 5)}) =>
    AiRequest(
      requestId: 'synthetic',
      providerId: 'openai',
      model: const AiModel(
        id: 'gpt-realtime-2.1-mini',
        provider: 'openai',
        protocol: AiProtocol.openaiTts,
        capabilities: {AiCapability.speechSynthesis},
      ),
      taskType: 'speech_synthesis',
      messages: [
        {'role': 'user', 'content': 'Read this exact text.'},
      ],
      timeout: timeout,
      options: {'maxOutput': 2048},
    );
const _config = AiProviderConfig(
  id: 'openai',
  baseUrl: 'https://api.openai.com/v1',
);

void main() {
  test(
    'single text synthesis uses isolated context, no tools and playable WAV',
    () async {
      final connector = _Connector();
      final events = await OpenAiSpeech(connector: connector)
          .synthesize(_config, _request(), 'synthetic-key', AiCancellation())
          .toList();
      expect(connector.uri!.queryParameters, {
        'model': 'gpt-realtime-2.1-mini',
      });
      expect(connector.uri.toString(), isNot(contains('synthetic-key')));
      expect(connector.sent[0]['session']['tools'], isEmpty);
      expect(connector.sent[1]['response']['conversation'], 'none');
      expect(
        connector.sent[1]['response']['input'][0]['content'][0]['text'],
        'Read this exact text.',
      );
      final audio = events.single.audio!;
      expect(
        audioDuration(
          AiAttachment(name: 'audio.wav', mime: 'audio/wav', bytes: audio),
        ),
        1,
      );
      expect(events.single.usage!.audioOutputTokens, 50);
      expect(connector.controller.isClosed, true);
    },
  );
  test('speech stream interruption is not reported as success', () async {
    final connector = _Connector()..completed = false;
    await expectLater(
      OpenAiSpeech(connector: connector)
          .synthesize(_config, _request(), 'synthetic', AiCancellation())
          .toList(),
      throwsA(
        isA<AiFailure>().having((e) => e.code, 'code', 'STREAM_INTERRUPTED'),
      ),
    );
  });
  test('speech timeout cancels active session', () async {
    final connector = _Connector()..cancelTest = true;
    await expectLater(
      OpenAiSpeech(connector: connector)
          .synthesize(
            _config,
            _request(timeout: const Duration(milliseconds: 30)),
            'synthetic',
            AiCancellation(),
          )
          .toList(),
      throwsA(isA<AiFailure>().having((e) => e.code, 'code', 'TIMEOUT')),
    );
  });
  test('speech error exposes safe code only', () async {
    final connector = _Connector()..errorTest = true;
    await expectLater(
      OpenAiSpeech(connector: connector)
          .synthesize(_config, _request(), 'synthetic', AiCancellation())
          .toList(),
      throwsA(
        isA<AiFailure>().having(
          (e) => e.toString(),
          'safe',
          'INSUFFICIENT_QUOTA',
        ),
      ),
    );
  });
  test('WAV conversion rejects odd PCM and insecure native endpoint', () async {
    expect(() => pcm16Wave(Uint8List(3)), throwsA(isA<AiFailure>()));
    await expectLater(
      NativeAiSpeechConnector().connect(
        Uri.parse('http://example.com'),
        'synthetic',
        AiCancellation(),
      ),
      throwsA(isA<AiFailure>()),
    );
  });
}
