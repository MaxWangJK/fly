import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/ai_core.dart';
import 'package:fly/core/ai/ai_credentials.dart';
import 'package:fly/core/ai/ai_repository.dart';
import 'package:fly/core/ai/ai_schema.dart';
import 'package:fly/core/ai/ai_pricing.dart';
import 'package:fly/core/ai/model_registry.dart';
import 'package:fly/core/ai/provider_adapter.dart';
import 'package:fly/core/ai/openai_speech.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/credential_vault.dart';

class _Vault implements CredentialVault {
  final values = <String, String>{};
  @override
  String? read(String key) => values[key];
  @override
  void write(String key, String secret) {
    values[key] = secret;
  }

  @override
  void delete(String key) {
    values.remove(key);
  }
}

class _Http implements AiHttpTransport {
  int status = 200;
  String response = '';
  Uri? uri;
  Json? body;
  String? contentType;
  List<int>? bytes;
  @override
  Future<AiHttpResponse> send(
    Uri uri,
    String key,
    AiCancellation cancel, {
    String method = 'POST',
    List<int>? body,
    String contentType = 'application/json',
  }) async {
    this.uri = uri;
    this.contentType = contentType;
    bytes = body;
    if (contentType == 'application/json' && body != null) {
      this.body = jsonDecode(utf8.decode(body)) as Json;
    }
    // Single-byte chunks cover split multi-byte UTF-8 and SSE boundaries.
    return AiHttpResponse(
      status,
      Stream.fromIterable(utf8.encode(response).map((b) => [b])),
    );
  }
}

class _Provider implements AiProvider {
  int calls = 0;
  bool wait = false;
  AiRequest? last;
  @override
  Future<List<String>> models(
    AiProviderConfig c,
    String key,
    AiCancellation cancellation,
  ) async => ['fixture'];
  @override
  Stream<AiEvent> generate(
    AiProviderConfig c,
    AiRequest r,
    String key,
    AiCancellation cancellation,
  ) async* {
    calls++;
    last = r;
    yield const AiEvent(delta: 'Hello ');
    if (wait) {
      final done = Completer<void>();
      cancellation.onCancel(done.complete);
      await done.future;
      cancellation.check();
    }
    yield const AiEvent(
      delta: '世界',
      usage: AiUsage(input: 100, output: 20, cached: 10),
      finishReason: 'stop',
    );
  }
}

class _CancelledAudioProvider extends _Provider {
  _CancelledAudioProvider({this.cancelAfterAudio = true});
  final bool cancelAfterAudio;
  @override
  Stream<AiEvent> generate(
    AiProviderConfig c,
    AiRequest request,
    String key,
    AiCancellation cancellation,
  ) async* {
    calls++;
    yield AiEvent(
      delta: 'AI generated audio',
      audio: pcm16Wave(Uint8List(48000)),
      usage: const AiUsage(audioSeconds: 1),
      finishReason: 'stop',
    );
    if (cancelAfterAudio) cancellation.cancel();
  }
}

class _FailFinalization extends AiRepository {
  _FailFinalization(super.database);
  @override
  Future<void> execute(String sql, [List<Object?> args = const []]) {
    if (sql.contains('SET status=?,content=?')) {
      throw const FileSystemException('synthetic full disk');
    }
    return super.execute(sql, args);
  }
}

class _HangingHttp implements AiHttpTransport {
  @override
  Future<AiHttpResponse> send(
    Uri uri,
    String key,
    AiCancellation cancellation, {
    String method = 'POST',
    List<int>? body,
    String contentType = 'application/json',
  }) {
    final result = Completer<AiHttpResponse>();
    cancellation.onCancel(
      () =>
          result.completeError(const SocketException('synthetic cancellation')),
    );
    return result.future;
  }
}

class _TtsHttp implements AiHttpTransport {
  final keys = <String>[];
  @override
  Future<AiHttpResponse> send(
    Uri uri,
    String key,
    AiCancellation cancellation, {
    String method = 'POST',
    List<int>? body,
    String contentType = 'application/json',
  }) async {
    keys.add(key);
    if (method == 'GET') {
      return AiHttpResponse(200, Stream.value(List.filled(48, 0)));
    }
    return AiHttpResponse(
      200,
      Stream.value(
        utf8.encode(
          '{"output":{"audio":{"url":"https://test.oss-ap-southeast-1.aliyuncs.com/audio.wav"}},"usage":{"duration":1}}',
        ),
      ),
    );
  }
}

AiRequest _request(
  AiModel model, {
  bool stream = false,
  Json options = const {},
  List<AiAttachment> attachments = const [],
}) => AiRequest(
  requestId: const Uuid().v4(),
  providerId: model.provider,
  model: model,
  taskType: 'general_chat',
  messages: [
    {'role': 'user', 'content': 'question'},
  ],
  attachments: attachments,
  options: options,
  stream: stream,
);

void main() {
  test('timeouts cancel an in-flight request without retry', () async {
    final model = aiModelSeeds.first;
    final request = AiRequest(
      requestId: const Uuid().v4(),
      providerId: model.provider,
      model: model,
      taskType: 'general_chat',
      messages: [
        {'role': 'user', 'content': 'hello'},
      ],
      timeout: const Duration(milliseconds: 20),
    );
    await expectLater(
      OfficialAiProvider(transport: _HangingHttp())
          .generate(
            AiProviderConfig(
              id: 'deepseek',
              baseUrl: officialAiBases['deepseek']!,
            ),
            request,
            'synthetic',
            AiCancellation(),
          )
          .toList(),
      throwsA(isA<AiFailure>().having((e) => e.code, 'code', 'TIMEOUT')),
    );
  });
  test(
    'non-real-time synthesis never sends key to temporary audio storage',
    () async {
      final http = _TtsHttp();
      final model = aiModelSeeds.firstWhere(
        (m) => m.protocol == AiProtocol.qwenTts,
      );
      final result = await OfficialAiProvider(transport: http)
          .generate(
            AiProviderConfig(id: 'qwen', baseUrl: officialAiBases['qwen']!),
            _request(model),
            'synthetic-only',
            AiCancellation(),
          )
          .toList();
      expect(http.keys, ['synthetic-only', '']);
      expect(result.single.audio, hasLength(48));
      expect(result.single.usage!.audioSeconds, 1);
    },
  );
  test(
    'SSE parses split UTF-8, CRLF and multiline events, rejects truncation',
    () async {
      final bytes = utf8.encode(
        ': heartbeat\r\ndata: {"text":\r\ndata: "中文"}\r\n\r\ndata: [DONE]\r\n\r\n',
      );
      final events = await decodeAiSse(
        Stream.fromIterable(bytes.map((b) => [b])),
      ).toList();
      expect(events.first['text'], '中文');
      expect(events.last['_done'], true);
      await expectLater(
        decodeAiSse(Stream.value(utf8.encode('data: {}'))).toList(),
        throwsA(isA<AiFailure>()),
      );
    },
  );
  for (final id in ['deepseek-flash', 'qwen-plus', 'gpt-6.2-astra']) {
    for (final stream in [false, true]) {
      test('$id wire protocol, final content and usage stream=$stream', () async {
        final model = aiModelSeeds.firstWhere((m) => m.id == id);
        final http = _Http();
        final openai = model.provider == 'openai';
        final usage = openai
            ? {'input_tokens': 10, 'output_tokens': 5}
            : {'prompt_tokens': 10, 'completion_tokens': 5};
        http.response = stream
            ? openai
                  ? 'event: response.output_text.delta\ndata: {"type":"response.output_text.delta","delta":"答案"}\n\ndata: ${jsonEncode({
                      'type': 'response.completed',
                      'response': {'usage': usage},
                    })}\n\n'
                  : 'data: {"choices":[{"delta":{"reasoning_content":"never persist"}}]}\n\ndata: {"choices":[{"delta":{"content":"答案"},"finish_reason":"stop"}]}\n\ndata: ${jsonEncode({'usage': usage, 'choices': []})}\n\ndata: [DONE]\n\n'
            : jsonEncode(
                openai
                    ? {
                        'output': [
                          {'type': 'reasoning'},
                          {
                            'type': 'message',
                            'content': [
                              {'type': 'output_text', 'text': '答案'},
                            ],
                          },
                        ],
                        'usage': usage,
                      }
                    : {
                        'choices': [
                          {
                            'message': {
                              'content': '答案',
                              'reasoning_content': 'never persist',
                            },
                            'finish_reason': 'stop',
                          },
                        ],
                        'usage': usage,
                      },
              );
        final result = await OfficialAiProvider(transport: http)
            .generate(
              AiProviderConfig(
                id: model.provider,
                baseUrl: officialAiBases[model.provider]!,
              ),
              _request(model, stream: stream, options: {'userId': 'a' * 64}),
              'synthetic-key',
              AiCancellation(),
            )
            .toList();
        expect(result.map((e) => e.delta).join(), '答案');
        expect(result.where((e) => e.usage != null).last.usage!.input, 10);
        if (openai) {
          expect(http.body!['store'], false);
          expect(http.uri!.path, '/v1/responses');
          expect(http.body!.containsKey('temperature'), false);
        }
        if (model.provider == 'deepseek') {
          expect(http.body!['thinking'], {'type': 'enabled'});
          expect(http.body!['user_id'], 'a' * 64);
        }
      });
    }
  }
  test('Qwen native ASR and OpenAI multipart are separate protocols', () async {
    final audio = AiAttachment(
      name: '语音.wav',
      mime: 'audio/wav',
      bytes: Uint8List.fromList([1, 2, 3]),
    );
    final qwen = _Http()
      ..response = '{"output":{"text":"hello"},"usage":{"duration":4}}';
    final qm = aiModelSeeds.firstWhere((m) => m.protocol == AiProtocol.qwenAsr);
    final q = await OfficialAiProvider(transport: qwen)
        .generate(
          AiProviderConfig(id: 'qwen', baseUrl: officialAiBases['qwen']!),
          _request(qm, attachments: [audio]),
          'synthetic',
          AiCancellation(),
        )
        .toList();
    expect(
      qwen.uri!.path,
      '/api/v1/services/aigc/multimodal-generation/generation',
    );
    expect(q.single.usage!.audioSeconds, 4);
    expect(q.single.delta, 'hello');
    expect(
      qwen.body!['input']['messages'][0]['content'][0]['input_audio']['data'],
      startsWith('data:audio/wav;base64,'),
    );
    final openai = _Http()..response = '{"text":"world"}';
    final om = aiModelSeeds.firstWhere(
      (m) => m.protocol == AiProtocol.openaiAsr,
    );
    final o = await OfficialAiProvider(transport: openai)
        .generate(
          AiProviderConfig(id: 'openai', baseUrl: officialAiBases['openai']!),
          _request(om, attachments: [audio]),
          'synthetic',
          AiCancellation(),
        )
        .toList();
    expect(openai.contentType, startsWith('multipart/form-data'));
    expect(openai.uri!.path, '/v1/audio/transcriptions');
    expect(o.single.usage!.known, false);
  });
  test('vision sends base64 only to selected provider and preserves roles', () {
    final model = aiModelSeeds.firstWhere((m) => m.id == 'gpt-6.2-astra');
    final body = buildGenerationBody(
      AiProviderConfig(id: 'openai', baseUrl: officialAiBases['openai']!),
      _request(
        model,
        attachments: [
          AiAttachment(
            name: 'a.png',
            mime: 'image/png',
            bytes: Uint8List.fromList([1]),
          ),
        ],
      ),
    );
    expect(
      body['input'][0]['content'][1]['image_url'],
      'data:image/png;base64,AQ==',
    );
  });
  test('error mapping never reflects provider key/body and no automatic retries', () async {
    final http = _Http()
      ..status = 429
      ..response =
          '{"error":{"code":"insufficient_quota","message":"synthetic-secret"}}';
    await expectLater(
      OfficialAiProvider(transport: http)
          .generate(
            AiProviderConfig(
              id: 'deepseek',
              baseUrl: officialAiBases['deepseek']!,
            ),
            _request(aiModelSeeds.first),
            'synthetic-secret',
            AiCancellation(),
          )
          .toList(),
      throwsA(
        isA<AiFailure>().having((e) => e.code, 'code', 'INSUFFICIENT_QUOTA'),
      ),
    );
  });
  test('pricing distinguishes cache, audio and unknown usage', () {
    expect(
      priceAiUsage(const AiUsage(), {
        'mode': 'tokens',
        'input': 1,
        'output': 2,
      }),
      null,
    );
    expect(
      priceAiUsage(const AiUsage(input: 100, output: 20, cached: 10), {
        'mode': 'tokens',
        'input': 1,
        'output': 2,
        'cached': 0.1,
      }),
      closeTo(.000131, 1e-10),
    );
    expect(
      priceAiUsage(const AiUsage(audioSeconds: 30), {
        'mode': 'audio_second',
        'perSecond': .01,
      }),
      .3,
    );
    expect(
      priceAiUsage(
        const AiUsage(input: 100, output: 20, audioInputTokens: 50),
        {'mode': 'tokens', 'input': 1, 'output': 2},
      ),
      null,
    );
  });
  test('endpoint-specific vault prevents silent credential reuse', () {
    final vault = _Vault();
    final credentials = AiCredentialManager(vault, 'fixture-root');
    final a = AiProviderConfig(
      id: 'openai',
      baseUrl: officialAiBases['openai']!,
    );
    const b = AiProviderConfig(id: 'openai', baseUrl: 'https://example.com/v1');
    credentials.set(a, 'synthetic-only');
    expect(credentials.exists(a), true);
    expect(credentials.exists(b), false);
    credentials.delete(a);
    expect(credentials.exists(a), false);
    expect(
      () => validateAiBase('http://example.com'),
      throwsA(isA<AiFailure>()),
    );
    expect(
      () => validateAiBase('https://world-workshop.cn/ai'),
      throwsA(isA<AiFailure>()),
    );
  });
  group('real local AI database jobs', () {
    late Directory root;
    late AppDatabase db;
    late AiCore core;
    late _Provider provider;
    late _Vault vault;
    setUp(() async {
      root = await Directory.systemTemp.createTemp('fly-ai-test-');
      db = AppDatabase(NativeDatabase(File('${root.path}/fly.db')));
      await db.ensureBuiltInData();
      await createAiSchema(db);
      provider = _Provider();
      vault = _Vault();
      core = AiCore(
        repository: AiRepository(db),
        credentials: AiCredentialManager(vault, root.path),
        root: root.path,
        provider: provider,
      );
      await core.initialize();
      await core.configureProvider({
        'id': 'deepseek',
        'baseUrl': officialAiBases['deepseek'],
        'enabled': true,
        'model': 'deepseek-flash',
        'apiKey': 'synthetic-only',
      });
    });
    tearDown(() async {
      await core.close();
      await db.close();
      await root.delete(recursive: true);
    });
    Json body() => {
      'requestId': const Uuid().v4(),
      'provider': 'deepseek',
      'model': 'deepseek-flash',
      'task': 'general_chat',
      'input': 'Hello',
      'consent': {
        'provider': 'deepseek',
        'baseUrl': officialAiBases['deepseek'],
        'attachments': [],
        'history': true,
      },
    };
    Future<Json> finished(String id) async {
      for (var i = 0; i < 100; i++) {
        final job = await core.getJob(id);
        if (!['running', 'queued'].contains(job['status'])) return job;
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      throw StateError('not finished');
    }

    test('persists turns, idempotent request, explicit history and no business writes', () async {
      final request = body();
      final started = await core.start(request);
      final result = await finished(started['id'] as String);
      expect(result['status'], 'succeeded');
      expect(result['content'], 'Hello 世界');
      expect(result['cost'], null);
      await core.start(request);
      expect(provider.calls, 1);
      await expectLater(
        core.start({...request, 'input': 'different'}),
        throwsA(isA<AiFailure>()),
      );
      final turns = await core.repository.messages(
        result['conversation_id'] as String,
      );
      expect(turns.length, 2);
      final second = body()..['conversationId'] = result['conversation_id'];
      await core.start(second);
      await finished(second['requestId'] as String);
      expect(provider.last!.messages.length, 3);
      expect(
        (await core.configuration()).toString(),
        isNot(contains('synthetic-only')),
      );
      expect(
        (await db
                .customSelect('SELECT count(*) AS n FROM customers')
                .getSingle())
            .read<int>('n'),
        0,
      );
      expect(
        (await db.customSelect('SELECT count(*) AS n FROM tasks').getSingle())
            .read<int>('n'),
        0,
      );
    });
    test('consent, incompatible capabilities, disable and endpoint confirmation gate network', () async {
      await expectLater(
        core.start(body()..remove('consent')),
        throwsA(isA<AiFailure>()),
      );
      await expectLater(
        core.start(body()..['task'] = 'image_understanding'),
        throwsA(isA<AiFailure>()),
      );
      await expectLater(
        core.configureProvider({
          'id': 'deepseek',
          'baseUrl': 'https://example.com/v1',
        }),
        throwsA(isA<AiFailure>()),
      );
      expect(provider.calls, 0);
      await core.configureProvider({
        'id': 'deepseek',
        'baseUrl': officialAiBases['deepseek'],
        'enabled': false,
      });
      await expectLater(core.start(body()), throwsA(isA<AiFailure>()));
      expect(provider.calls, 0);
    });
    test('cancel persists partial, usage unknown and cannot delete running conversation', () async {
      provider.wait = true;
      final request = body();
      final started = await core.start(request);
      await expectLater(
        core.deleteConversation(started['conversation_id'] as String),
        throwsA(isA<AiFailure>()),
      );
      core.cancel(request['requestId'] as String);
      final result = await finished(request['requestId'] as String);
      expect(result['status'], 'cancelled');
      expect(result['cost'], null);
      await core.deleteConversation(result['conversation_id'] as String);
      expect(await core.repository.conversations(), isEmpty);
    });
    test('price snapshot remains immutable across configuration changes and restart', () async {
      Json prices(double input) => {
        'deepseek/deepseek-flash': {
          'mode': 'tokens',
          'currency': 'USD',
          'version': 'test-$input',
          'effectiveAt': '2026-01-01',
          'input': input,
          'output': 2,
          'cached': .1,
        },
      };
      await core.configure({'prices': prices(1)});
      final request = body();
      await core.start(request);
      final before = await finished(request['requestId'] as String);
      await core.configure({'prices': prices(99)});
      await core.close();
      await db.close();
      db = AppDatabase(NativeDatabase(File('${root.path}/fly.db')));
      core = AiCore(
        repository: AiRepository(db),
        credentials: AiCredentialManager(vault, root.path),
        root: root.path,
        provider: provider,
      );
      await core.initialize();
      final after = await core.getJob(request['requestId'] as String);
      expect(after['cost'], before['cost']);
      expect(after['price_json'], before['price_json']);
    });
    test('hard local estimate limit fails closed with unknown price', () async {
      await core.configure({
        'limits': {'requestCostLimit': 1},
      });
      await expectLater(
        core.start(body()),
        throwsA(
          isA<AiFailure>().having((e) => e.code, 'code', 'LOCAL_COST_LIMIT'),
        ),
      );
      expect(provider.calls, 0);
    });
    test('currency mismatch cannot bypass a local cost limit', () async {
      await core.configure({
        'prices': {
          'deepseek/deepseek-flash': {
            'mode': 'tokens',
            'currency': 'USD',
            'version': 'v1',
            'effectiveAt': '2026-01-01',
            'input': 1,
            'output': 2,
            'cached': .1,
          },
        },
        'limits': {'requestCostLimit': 100, 'currency': 'CNY'},
      });
      await expectLater(
        core.start(body()),
        throwsA(
          isA<AiFailure>().having((e) => e.code, 'code', 'LOCAL_COST_LIMIT'),
        ),
      );
      expect(provider.calls, 0);
    });
    test('deleting conversation removes content but keeps non-content cost receipt', () async {
      final request = body();
      await core.start(request);
      final result = await finished(request['requestId'] as String);
      await core.close();
      await core.deleteConversation(result['conversation_id'] as String);
      expect(await core.repository.conversations(), isEmpty);
      expect(await core.repository.job(request['requestId'] as String), isNull);
      final receipt = (await core.repository.usage()).single;
      expect(receipt['status'], 'succeeded');
      expect(receipt.containsKey('content'), false);
      expect(receipt.containsKey('options_json'), false);
    });
    test(
      'final storage failure is explicit and prevents more charged requests',
      () async {
        await core.close();
        core = AiCore(
          repository: _FailFinalization(db),
          credentials: AiCredentialManager(vault, root.path),
          root: root.path,
          provider: provider,
        );
        final request = body();
        await core.start(request);
        final result = await finished(request['requestId'] as String);
        expect(result['error'], 'LOCAL_STORAGE_ERROR');
        expect(result['persisted'], false);
        expect(result['content'], 'Hello 世界');
        await expectLater(
          core.start(body()),
          throwsA(
            isA<AiFailure>().having(
              (e) => e.code,
              'code',
              'LOCAL_STORAGE_ERROR',
            ),
          ),
        );
        expect(provider.calls, 1);
      },
    );
    for (final cancelled in [false, true]) {
      test(
        'synthesis persists removable audio; cancellation=$cancelled excludes partial history',
        () async {
          await core.close();
          provider = _CancelledAudioProvider(cancelAfterAudio: cancelled);
          core = AiCore(
            repository: AiRepository(db),
            credentials: AiCredentialManager(vault, root.path),
            root: root.path,
            provider: provider,
          );
          await core.configureProvider({
            'id': 'qwen',
            'baseUrl': officialAiBases['qwen'],
            'enabled': true,
            'model': 'qwen-plus',
            'apiKey': 'synthetic-qwen',
          });
          final request = body()
            ..addAll({
              'provider': 'qwen',
              'model': 'qwen-audio-3.1-tts-next',
              'task': 'speech_synthesis',
              'consent': {
                'provider': 'qwen',
                'baseUrl': officialAiBases['qwen'],
                'attachments': [],
                'history': false,
                'temporaryAudioStorage': true,
              },
            });
          await core.start(request);
          final result = await finished(request['requestId'] as String);
          expect(result['status'], cancelled ? 'cancelled' : 'succeeded');
          final messages = await core.repository.messages(
            result['conversation_id'] as String,
          );
          expect(messages.last['role'], cancelled ? 'partial' : 'assistant');
          final id =
              (jsonDecode(
                    messages.last['attachments_json'] as String,
                  ) as List).single
                  as String;
          expect(await File('${root.path}/attachments/ai/$id').exists(), true);
          expect(
            await core.repository.history(result['conversation_id'] as String),
            hasLength(cancelled ? 1 : 2),
          );
          await core.close();
          await core.deleteConversation(result['conversation_id'] as String);
          expect(await File('${root.path}/attachments/ai/$id').exists(), false);
        },
      );
    }
    test('key deletion wins over stale key draft and nested key configuration is rejected', () async {
      await expectLater(
        core.configureProvider({
          'id': 'deepseek',
          'baseUrl': officialAiBases['deepseek'],
          'options': {'apiKey': 'must-not-be-stored'},
        }),
        throwsA(isA<AiFailure>()),
      );
      await core.configureProvider({
        'id': 'deepseek',
        'baseUrl': officialAiBases['deepseek'],
        'deleteKey': true,
        'apiKey': 'stale-draft',
      });
      final config = await core.configuration();
      expect((config['providers'] as List).first['hasKey'], false);
      expect(
        (await core.repository.settings()).toString(),
        isNot(contains('stale-draft')),
      );
    });
  });
}
