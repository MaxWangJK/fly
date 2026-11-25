import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/shared/backup/backup_service.dart';
import 'package:fly/features/ai/presentation/ai_client.dart';

class _Vault implements CredentialVault {
  final values = <String, String>{};
  @override
  String? read(String key) => values[key];
  @override
  void write(String key, String value) {
    values[key] = value;
  }

  @override
  void delete(String key) {
    values.remove(key);
  }
}

class _Provider implements AiProvider {
  int requests = 0;
  @override
  Future<List<String>> models(
    AiProviderConfig c,
    String key,
    AiCancellation cancellation,
  ) async => ['deepseek-flash'];
  @override
  Stream<AiEvent> generate(
    AiProviderConfig c,
    AiRequest r,
    String key,
    AiCancellation cancellation,
  ) async* {
    requests++;
    yield const AiEvent(
      delta: 'Saved local result',
      usage: AiUsage(input: 12, output: 6),
      finishReason: 'stop',
    );
  }
}

void main() {
  test(
    'schema23 draft upgrades to25 and backfills usage without losing AI result',
    () async {
      final root = await Directory.systemTemp.createTemp('fly-ai-schema23-');
      final db = AppDatabase(NativeDatabase(File('${root.path}/fly.db')));
      final conversation = const Uuid().v4(),
          request = const Uuid().v4(),
          now = DateTime.now().toUtc().toIso8601String();
      await db.ensureBuiltInData();
      await db.customStatement(
        'INSERT INTO ai_conversations(id,title,created_at) VALUES(?,?,?)',
        [conversation, 'retained conversation', now],
      );
      await db.customStatement(
        '''INSERT INTO ai_jobs(id,request_hash,conversation_id,provider,model,task,status,content,created_at,prompt_version,options_json)
      VALUES(?,?,?,?,?,?,?,?,?,?,?)''',
        [
          request,
          'fixture-hash',
          conversation,
          'deepseek',
          'deepseek-flash',
          'general_chat',
          'succeeded',
          'retained answer',
          now,
          'fixture',
          '{}',
        ],
      );
      await db.customStatement('DROP TABLE ai_usage_ledger');
      await db.customStatement('PRAGMA user_version=23');
      await db.close();
      try {
        final server = await LocalBusinessServer.start(
          root.path,
          vault: _Vault(),
        );
        try {
          expect(server.database.schemaVersion, 25);
          expect(
            (await server.ai.getJob(request))['content'],
            'retained answer',
          );
          expect((await server.ai.repository.usage()).single['id'], request);
          expect(
            (await Directory('${root.path}/backups').list().toList()).any(
              (e) => e.path.contains('BeforeSchema23To25'),
            ),
            true,
          );
        } finally {
          await server.close();
        }
        final snapshot = sqlite.sqlite3.open(
          '${root.path}/fly.db',
          mode: sqlite.OpenMode.readOnly,
        );
        try {
          expect(
            snapshot.select('PRAGMA integrity_check').single.values.single,
            'ok',
          );
        } finally {
          snapshot.close();
        }
      } finally {
        await root.delete(recursive: true);
      }
    },
  );
  test('authenticated API, key redaction, history and attachment survive full backup restore', () async {
    final root = await Directory.systemTemp.createTemp('fly-ai-service-');
    final restored = await Directory.systemTemp.createTemp('fly-ai-restored-');
    final vault = _Vault(), provider = _Provider();
    final server = await LocalBusinessServer.start(
      root.path,
      vault: vault,
      aiProvider: provider,
    );
    final client = await ServiceClient.connect(
      root.path,
      vault: vault,
      launch: false,
    );
    final http = HttpClient();
    AppDatabase? restoredDb;
    try {
      final forbidden = await http.getUrl(
        server.endpoint.resolve('/v1/ai/configuration'),
      );
      forbidden.headers.set(
        'Authorization',
        'Bearer ${server.identity.business}',
      );
      final response = await forbidden.close();
      expect(response.statusCode, 403);
      await response.drain<void>();
      for (final token in [server.identity.business, 'invalid-local-token']) {
        final request = await http.getUrl(
          server.endpoint.resolve('/v1/ai/memory/configuration'),
        );
        request.headers.set('Authorization', 'Bearer $token');
        final denied = await request.close();
        expect(denied.statusCode, anyOf(401, 403));
        await denied.drain<void>();
      }
      final memoryConfig = await client.request(
        'GET',
        '/v1/ai/memory/configuration',
      );
      final identity = memoryConfig['identity'] as Json;
      final manual = await client.request(
        'POST',
        '/v1/ai/memory/mutate',
        body: {
          'commandId': const Uuid().v4(),
          'action': 'create',
          'draft': {
            'type': 'user',
            'subjectType': 'user',
            'subjectId': identity['user'],
            'semanticKey': 'reply.style',
            'title': 'Local style',
            'content': 'Concise polite reply',
            'knowledgeType': 'preference',
          },
        },
      );
      expect(
        (await client.request(
          'GET',
          "/v1/ai/memory/items/${manual['id']}",
        ))['content'],
        'Concise polite reply',
      );
      await expectLater(
        client.request(
          'POST',
          '/v1/ai/memory/mutate',
          body: {
            'commandId': const Uuid().v4(),
            'action': 'delete',
            'id': manual['id'],
            'expectedVersion': 1,
            'permanent': true,
          },
        ),
        throwsA(anything),
      );
      expect(
        (await client.request('POST', '/v1/ai/memory/list', body: {}))['total'],
        1,
      );
      await expectLater(
        client.request(
          'POST',
          '/v1/ai/memory/list',
          body: {'arbitrarySql': 'SELECT * FROM customers'},
        ),
        throwsA(anything),
      );
      expect(provider.requests, 0);
      final initial = await client.request('GET', '/v1/ai/configuration');
      expect(
        (initial['providers'] as List).every((p) => p['enabled'] == false),
        true,
      );
      await client.request(
        'PUT',
        '/v1/ai/providers/deepseek',
        body: {
          'id': 'deepseek',
          'baseUrl': 'https://api.deepseek.com',
          'enabled': true,
          'apiKey': 'synthetic-key-must-not-be-in-backup',
          'model': 'deepseek-flash',
        },
      );
      final config = await client.request('GET', '/v1/ai/configuration');
      final aiClient = AiClient(client);
      final discovered = await aiClient.call(
        'POST',
        'providers/deepseek/models',
      );
      expect(
        discovered['items'],
        contains('deepseek-flash'),
        reason: 'Bodyless UI actions still send the JSON object required by the local API',
      );
      expect(
        jsonEncode(config),
        isNot(contains('synthetic-key-must-not-be-in-backup')),
      );
      final image = await client.request(
        'POST',
        '/v1/ai/attachments',
        body: {
          'name': '中文 图片.png',
          'mime': 'image/png',
          'data': 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aXfoAAAAASUVORK5CYII=',
        },
      );
      final requestId = const Uuid().v4();
      final body = {
        'requestId': requestId,
        'provider': 'deepseek',
        'model': 'deepseek-flash',
        'task': 'general_chat',
        'input': 'explicit input',
        'consent': {
          'provider': 'deepseek',
          'baseUrl': 'https://api.deepseek.com',
          'attachments': [],
          'history': true,
        },
      };
      final started = await client.request(
        'POST',
        '/v1/ai/requests',
        body: body,
      );
      Json job = {};
      for (var i = 0; i < 100; i++) {
        job = await client.request('GET', '/v1/ai/requests/$requestId');
        if (job['status'] == 'succeeded') break;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(job['status'], 'succeeded');
      expect(
        (await aiClient.call(
          'POST',
          'requests/$requestId/cancel',
        ))['cancelRequested'],
        true,
      );
      await client.request('POST', '/v1/ai/requests', body: body);
      expect(provider.requests, 1);
      // Associate the already imported image with a second, vision-capable model
      // request to exercise real file references through backup and deletion.
      await client.request(
        'PUT',
        '/v1/ai/configuration',
        body: {
          'models': [
            AiModel(
              id: 'fixture-vision',
              provider: 'deepseek',
              protocol: AiProtocol.chat,
              capabilities: {
                AiCapability.textGeneration,
                AiCapability.imageInput,
              },
            ).toJson(),
          ],
        },
      );
      final second = const Uuid().v4();
      await client.request(
        'POST',
        '/v1/ai/requests',
        body: {
          ...body,
          'requestId': second,
          'conversationId': started['conversation_id'],
          'model': 'fixture-vision',
          'attachments': [image['id']],
          'consent': {
            'provider': 'deepseek',
            'baseUrl': 'https://api.deepseek.com',
            'attachments': [image['id']],
            'history': false,
          },
        },
      );
      for (var i = 0; i < 100; i++) {
        final row = await client.request('GET', '/v1/ai/requests/$second');
        if (row['status'] == 'succeeded') break;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      final package = await client.request(
        'POST',
        '/internal/backup',
        body: {},
      );
      final path = package['path'] as String;
      final zip = ZipDecoder().decodeBytes(await File(path).readAsBytes());
      for (final file in zip.files.where((f) => f.isFile)) {
        expect(
          latin1.decode(file.content as List<int>),
          isNot(contains('synthetic-key-must-not-be-in-backup')),
        );
      }
      await server.close();
      client.dispose();
      final temporaryDb = AppDatabase(NativeDatabase.memory());
      await temporaryDb.ensureBuiltInData();
      final backup = FlyBackupService(
        database: temporaryDb,
        dataRootPath: restored.path,
      );
      final prepared = await backup.prepareRestore(path);
      await backup.commitRestore(prepared);
      await temporaryDb.close();
      restoredDb = AppDatabase(NativeDatabase(File('${restored.path}/fly.db')));
      expect(
        (await restoredDb
                .customSelect(
                  'SELECT content FROM ai_messages WHERE role=\'assistant\'',
                )
                .get())
            .map((r) => r.read<String>('content')),
        everyElement('Saved local result'),
      );
      expect(
        await File('${restored.path}/attachments/ai/${image['id']}').exists(),
        true,
      );
      final db = restoredDb;
      await db.close();
      restoredDb = null;
      final reopened = await LocalBusinessServer.start(
        restored.path,
        vault: vault,
        aiProvider: provider,
      );
      try {
        await reopened.ai.deleteConversation(
          started['conversation_id'] as String,
        );
        expect(await reopened.ai.repository.conversations(), isEmpty);
        expect(await reopened.ai.repository.usage(), hasLength(2));
        expect(
          await File('${restored.path}/attachments/ai/${image['id']}').exists(),
          false,
        );
      } finally {
        await reopened.close();
      }
    } finally {
      client.dispose();
      http.close(force: true);
      await restoredDb?.close();
      await server.close();
      await root.delete(recursive: true);
      await restored.delete(recursive: true);
    }
  });
}
