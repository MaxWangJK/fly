import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/core/storage/database_safety.dart';
import 'package:fly/shared/backup/backup_service.dart';

import 'business_workflow_test.dart' show TestWorkflowVault;
import 'browser_quick_tools_test.dart' show QuickTestProvider;

void main() {
  test('complete backup actually restores 6C phrases, favorites, results, receipts and media without credentials/cache', () async {
    final root = await Directory.systemTemp.createTemp('fly6c-backup-source-'),
        restored = await Directory.systemTemp.createTemp(
          'fly6c-backup-restored-',
        ),
        vault = TestWorkflowVault();
    var server = await LocalBusinessServer.start(
      root.path,
      vault: vault,
      aiProvider: QuickTestProvider(),
    );
    const ext = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
    final profile = '1' * 32;
    Future<Json> call(String view, [Json body = const {}]) =>
        server.tools.handle({'view': view, 'payload': body}, ext, profile);
    try {
      server.browser.enable();
      final code = server.browser.native('pair', ext, profile)['code'];
      server.browser.desktop('approve', {
        'code': code,
        'scopes': browserScopes.toList(),
      });
      await server.ai.configureProvider({
        'id': 'deepseek',
        'baseUrl': 'https://api.deepseek.com',
        'model': 'deepseek-flash',
        'enabled': true,
        'apiKey': 'synthetic-vault-only-sentinel',
      });
      final customer = await server.business.customers.createCustomer(
        name: '6C preserved customer',
      );
      final task = await server.business.command(
        commandId: const Uuid().v4(),
        operation: 'task.create',
        body: {
          'title': 'Preserved follow-up',
          'description': '[Fly customer: ${customer.id}]',
        },
      );
      final phrase = await call('phrases.mutate', {
        'commandId': const Uuid().v4(),
        'action': 'create',
        'confirmed': true,
        'draft': {
          'title': 'Preserved phrase',
          'category': 'specifications',
          'language': 'English',
          'text': 'Please confirm {{productName}}. USD 15.00, 30%.',
          'favorite': true,
          'sort': 10,
        },
      });
      final file = File('${root.path}/files/恢复 样例.txt');
      await file.parent.create(recursive: true);
      await file.writeAsString('Preserved linked content');
      final now = DateTime.now();
      const fileId = 'backup-file';
      await server.database
          .into(server.database.attachments)
          .insert(
            AttachmentsCompanion.insert(
              id: fileId,
              ownerType: 'library',
              ownerId: fileId,
              fileName: '恢复 样例.txt',
              originalName: '恢复 样例.txt',
              relativePath: 'files/恢复 样例.txt',
              fileSize: await file.length(),
              mimeType: const Value('text/plain'),
              createdAt: now,
              updatedAt: now,
            ),
          );
      await server.files.handle(
        {
          'view': 'favorite',
          'payload': {'fileId': fileId, 'favorite': true},
        },
        ext,
        profile,
      );
      final asset = await server.ai.importAttachment({
        'name': 'One pixel.png',
        'mime': 'image/png',
        'data': 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a8V8AAAAASUVORK5CYII=',
      });
      final p = await call('ai.preview', {
        'task': 'translation',
        'provider': 'deepseek',
        'model': 'deepseek-flash',
        'input': 'Preserve USD 15.00, 30%.',
        'targetLanguage': 'English',
      });
      final start = await call('ai.start', {
        'previewId': p['previewId'],
        'requestId': const Uuid().v4(),
        'confirmed': true,
        'confirmBudget': true,
      });
      for (var i = 0; i < 500; i++) {
        final j = await call('ai.job', {'jobId': start['jobId']});
        if (j['status'] == 'succeeded') break;
        if (j['status'] == 'failed') fail('synthetic job failed');
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect((await call('ai.job', {'jobId': start['jobId']}))['valid'], true);
      final originalJob = (await server.ai.repository.job(
        start['jobId'] as String,
      ))!;
      final cache = File('${root.path}/cache/do-not-back-up.txt');
      await cache.parent.create(recursive: true);
      await cache.writeAsString('temporary sentinel');
      final client = await ServiceClient.connect(
        root.path,
        vault: vault,
        launch: false,
      );
      late String archive;
      try {
        archive =
            (await client.request('POST', '/internal/backup', body: {}))['path']
                as String;
      } finally {
        client.dispose();
      }
      await server.close();
      final db = AppDatabase(NativeDatabase.memory());
      await db.ensureBuiltInData();
      try {
        final backups = FlyBackupService(
          database: db,
          dataRootPath: restored.path,
        );
        await backups.commitRestore(await backups.prepareRestore(archive));
      } finally {
        await db.close();
      }
      expect(DatabaseSafety.inspect('${restored.path}/fly.db'), 26);
      server = await LocalBusinessServer.start(
        restored.path,
        vault: vault,
        aiProvider: QuickTestProvider(),
      );
      expect(
        (await server.business.customers.readCustomer(customer.id))!.name,
        '6C preserved customer',
      );
      expect(
        (await server.business.tasks.readTask(task['id'] as String))!.title,
        'Preserved follow-up',
      );
      final phrases = await server.ai.repository.one(
        "SELECT value FROM app_settings WHERE key='business.phrases.v1'",
      );
      expect(
        (jsonDecode(phrases!['value'] as String) as List).any(
          (v) => v['id'] == phrase['id'] && v['favorite'] == true,
        ),
        true,
      );
      final prefs = await server.ai.repository.rows(
        "SELECT value FROM app_settings WHERE key LIKE 'browser.files.v1.%'",
      );
      expect(prefs.single['value'], contains(fileId));
      final job = (await server.ai.repository.job(start['jobId'] as String))!;
      expect(job['content'], originalJob['content']);
      expect(job['options_json'], originalJob['options_json']);
      expect(
        await server.ai.repository.rows('SELECT * FROM ai_usage_ledger'),
        hasLength(1),
      );
      expect(
        await File('${restored.path}/files/恢复 样例.txt').readAsString(),
        'Preserved linked content',
      );
      expect(
        await File('${restored.path}/attachments/ai/${asset['id']}')
            .readAsBytes(),
        await File('${root.path}/attachments/ai/${asset['id']}').readAsBytes(),
      );
      expect(
        await File('${restored.path}/cache/do-not-back-up.txt').exists(),
        false,
      );
      final config = await server.ai.configuration();
      expect(
        (config['providers'] as List).firstWhere(
          (p) => p['id'] == 'deepseek',
        )['hasKey'],
        false,
      );
      expect(
        server.browser.native('status', ext, profile)['state'],
        isNot('connected'),
      );
    } finally {
      await server.close();
      await root.delete(recursive: true);
      await restored.delete(recursive: true);
    }
  });
}
