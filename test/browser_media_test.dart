import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/openai_speech.dart' show pcm16Wave;
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/local_business_server.dart';

import 'business_workflow_test.dart' show TestWorkflowVault;

class MediaTestProvider implements AiProvider {
  @override
  Future<List<String>> models(
    AiProviderConfig config,
    String key,
    AiCancellation cancellation,
  ) async => ['synthetic-media'];
  int calls = 0;
  Completer<void>? barrier;
  final requests = <AiRequest>[];
  @override
  Stream<AiEvent> generate(
    AiProviderConfig config,
    AiRequest request,
    String key,
    AiCancellation cancellation,
  ) async* {
    calls++;
    requests.add(request);
    if (barrier != null) await barrier!.future;
    cancellation.check();
    yield const AiEvent(
      delta: 'Synthetic image result; verify the original.',
      usage: AiUsage(input: 15, output: 10),
      finishReason: 'stop',
    );
  }
}

void main() {
  late Directory root;
  late LocalBusinessServer server;
  late MediaTestProvider provider;
  late TestWorkflowVault vault;
  const ext = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
  final profile = '1' * 32;
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a8V8AAAAASUVORK5CYII=',
  );
  Future<Json> call(String view, [Json payload = const {}]) async => server
      .tools
      .handle({'view': 'media.$view', 'payload': payload}, ext, profile);
  Future<Json> upload([Uint8List? data, String mime = 'image/png']) async {
    final bytes = data ?? png,
        created = await call('upload_create', {
          'requestId': const Uuid().v4(),
          'name': mime.startsWith('audio/') ? 'Selected.wav' : 'Selected.png',
          'mime': mime,
          'size': bytes.length,
          'checksum': sha256.convert(bytes).toString(),
          'confirmed': true,
        });
    for (var off = 0; off < bytes.length; off += 16384) {
      final b = bytes.sublist(off, (off + 16384).clamp(0, bytes.length));
      await call('upload_chunk', {
        'uploadId': created['uploadId'],
        'offset': off,
        'data': base64Encode(b),
        'checksum': sha256.convert(b).toString(),
      });
    }
    return call('upload_finish', {'uploadId': created['uploadId']});
  }

  Future<Json> preview(Json asset) => call('preview', {
    'assetId': asset['id'],
    'provider': 'openai',
    'model': 'gpt-6.2-astra',
    'task': 'image_understanding',
    'input': 'Describe only what is visible.',
  });
  Future<Json> start(Json p, [String? id]) => call('start', {
    'previewId': p['previewId'],
    'requestId': id ?? const Uuid().v4(),
    'confirmed': true,
    'confirmBudget': true,
  });
  Future<Json> wait(String id) async {
    for (var i = 0; i < 500; i++) {
      final j = await call('job', {'jobId': id});
      if (!{'queued', 'running'}.contains(j['status'])) return j;
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    throw StateError('timeout');
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fly-media6c-');
    vault = TestWorkflowVault();
    provider = MediaTestProvider();
    server = await LocalBusinessServer.start(
      root.path,
      vault: vault,
      aiProvider: provider,
    );
    server.browser.enable();
    final code = server.browser.native('pair', ext, profile)['code'];
    server.browser.desktop('approve', {
      'code': code,
      'scopes': browserScopes.toList(),
    });
    await server.ai.configureProvider({
      'id': 'openai',
      'baseUrl': 'https://api.openai.com/v1',
      'model': 'gpt-6.2-astra',
      'enabled': true,
      'apiKey': 'synthetic-only',
    });
  });
  tearDown(() async {
    if (provider.barrier != null && !provider.barrier!.isCompleted) {
      provider.barrier!.complete();
    }
    await server.close();
    await root.delete(recursive: true);
  });
  test('bounded chunks verify hash and retry without duplicate bytes; import is offline and uses original attachment storage', () async {
    final data = Uint8List.fromList([...png, ...List<int>.filled(50000, 0)]),
        id = const Uuid().v4(),
        spec = {
          'requestId': id,
          'name': 'Product.png',
          'mime': 'image/png',
          'size': data.length,
          'checksum': sha256.convert(data).toString(),
          'confirmed': true,
        };
    final created = await call('upload_create', spec);
    expect(
      (await call('upload_create', spec))['uploadId'],
      created['uploadId'],
    );
    await expectLater(
      call('upload_chunk', {
        'uploadId': created['uploadId'],
        'offset': 0,
        'data': base64Encode(data.sublist(0, 16)),
        'checksum': '0' * 64,
      }),
      throwsA(isA<AiFailure>()),
    );
    for (var off = 0; off < data.length; off += 16384) {
      final part = data.sublist(off, (off + 16384).clamp(0, data.length)),
          body = {
            'uploadId': created['uploadId'],
            'offset': off,
            'data': base64Encode(part),
            'checksum': sha256.convert(part).toString(),
          };
      expect((await call('upload_chunk', body))['offset'], off + part.length);
      expect((await call('upload_chunk', body))['offset'], off + part.length);
    }
    final asset = await call('upload_finish', {
      'uploadId': created['uploadId'],
    });
    expect(
      (await call('upload_finish', {'uploadId': created['uploadId']}))['id'],
      asset['id'],
    );
    expect(provider.calls, 0);
    expect(
      await File('${root.path}/attachments/ai/${asset['id']}').readAsBytes(),
      data,
    );
    await call('asset_delete', {'assetId': asset['id'], 'confirmed': true});
    expect(
      await File('${root.path}/attachments/ai/${asset['id']}').exists(),
      false,
    );
  });
  test('actual registered capabilities block unsupported models before any paid request', () async {
    final asset = await upload();
    final models = await call('models');
    expect(models['liveVerified'], false);
    expect(
      (models['models'] as List).any((m) => m['id'] == 'gpt-6.2-astra'),
      true,
    );
    await expectLater(
      call('preview', {
        'assetId': asset['id'],
        'provider': 'openai',
        'model': 'gpt-6.2-astra',
        'task': 'speech_recognition',
      }),
      throwsA(isA<AiFailure>()),
    );
    expect(provider.calls, 0);
    await expectLater(
      call('upload_create', {
        'requestId': const Uuid().v4(),
        'name': 'video.mp4',
        'mime': 'video/mp4',
        'size': 10,
        'checksum': 'a' * 64,
        'confirmed': true,
      }),
      throwsA(isA<AiFailure>()),
    );
    await expectLater(
      call('upload_create', {
        'requestId': const Uuid().v4(),
        'name': 'large.png',
        'mime': 'image/png',
        'size': 8 * 1024 * 1024,
        'checksum': 'a' * 64,
        'confirmed': true,
      }),
      throwsA(isA<AiFailure>()),
    );
  });
  test('media reuses AiCore Job/Usage but reads no customers/history and same preview starts one job', () async {
    await server.business.customers.createCustomer(
      name: 'PRIVATE CUSTOMER NOT AUTHORIZED',
    );
    final asset = await upload(),
        p = await preview(asset),
        id = const Uuid().v4();
    provider.barrier = Completer<void>();
    final jobs = await Future.wait([start(p, id), start(p)]);
    expect(jobs[0]['jobId'], jobs[1]['jobId']);
    provider.barrier!.complete();
    final result = await wait(jobs[0]['jobId'] as String);
    expect(result['status'], 'succeeded');
    expect(result['valid'], true);
    expect(provider.calls, 1);
    expect(provider.requests.single.attachments, hasLength(1));
    expect(
      jsonEncode(provider.requests.single.messages),
      isNot(contains('PRIVATE CUSTOMER')),
    );
    expect(
      (await server.ai.repository.rows('SELECT * FROM memory_items')),
      isEmpty,
    );
    expect(
      await server.ai.repository.rows(
        'SELECT * FROM chat_analysis_checkpoints',
      ),
      isEmpty,
    );
    await expectLater(
      server.tools.handle(
        {
          'view': 'ai.job',
          'payload': {'jobId': jobs[0]['jobId']},
        },
        ext,
        profile,
      ),
      throwsA(isA<AiFailure>()),
    );
    await call('delete', {'jobId': result['id'], 'confirmed': true});
    await call('asset_delete', {'assetId': asset['id'], 'confirmed': true});
    expect(
      await server.ai.repository.rows('SELECT * FROM ai_usage_ledger'),
      hasLength(1),
    );
  });
  test('revocation and changed bytes invalidate result; source file is never sent again automatically', () async {
    final asset = await upload(), p = await preview(asset);
    provider.barrier = Completer<void>();
    final job = await start(p);
    while (provider.calls == 0) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    server.browser.desktop('update', {
      'id': '$ext:$profile',
      'scopes': browserScopes.where((s) => s != 'ai.media.invoke').toList(),
    });
    provider.barrier!.complete();
    expect((await wait(job['jobId'] as String))['status'], 'failed');
    expect(provider.calls, 1);
    server.browser.desktop('update', {
      'id': '$ext:$profile',
      'scopes': browserScopes.toList(),
    });
    await File('${root.path}/attachments/ai/${asset['id']}')
        .writeAsBytes(List<int>.filled(png.length, 0));
    await expectLater(preview(asset), throwsA(isA<AiFailure>()));
    expect(provider.calls, 1);
  });
  test('explicit PCM audio uses the registered speech route without conversation context', () async {
    final audio = pcm16Wave(Uint8List(4800));
    final asset = await upload(audio, 'audio/wav');
    final p = await call('preview', {
      'assetId': asset['id'],
      'provider': 'openai',
      'model': 'gpt-transcribe',
      'task': 'speech_recognition',
      'input': '',
    });
    final job = await start(p);
    expect((await wait(job['jobId'] as String))['status'], 'succeeded');
    expect(provider.calls, 1);
    expect((await server.ai.repository.job(job['jobId'] as String))!['task'], 'speech_recognition');
    expect(provider.requests.single.attachments.single.bytes, audio);
  });
  test('unrelated principal and original text AI permission cannot access media assets or buffers', () async {
    final asset = await upload();
    final other = '9' * 32,
        code = server.browser.native('pair', ext, other)['code'];
    server.browser.desktop('approve', {
      'code': code,
      'scopes': browserScopes.toList(),
    });
    await expectLater(
      server.tools.handle(
        {
          'view': 'media.preview',
          'payload': {
            'assetId': asset['id'],
            'provider': 'openai',
            'model': 'gpt-6.2-astra',
            'task': 'image_understanding',
          },
        },
        ext,
        other,
      ),
      throwsA(isA<AiFailure>()),
    );
    server.browser.desktop('update', {
      'id': '$ext:$profile',
      'scopes': ['ai.quick.read', 'ai.quick.invoke'],
    });
    await expectLater(call('models'), throwsA(anything));
    expect(provider.calls, 0);
  });
}
