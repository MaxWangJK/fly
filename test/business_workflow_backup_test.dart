import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/business/business_tools.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/shared/backup/backup_service.dart';

import '../tool/support/business_fixture.dart';
import 'business_workflow_test.dart'
    show TestWorkflowProvider, TestWorkflowVault;

void main() {
  test('M4 actual full backup restores workflow actions, task receipt, review, glossary and schema25', () async {
    final original = await Directory.systemTemp.createTemp(
      'fly-workflow-backup-',
    );
    final restored = await Directory.systemTemp.createTemp(
      'fly-workflow-restore-',
    );
    final vault = TestWorkflowVault(), provider = TestWorkflowProvider();
    var server = await LocalBusinessServer.start(
      original.path,
      vault: vault,
      aiProvider: provider,
    );
    try {
      await seedBusinessFixture(server.database, DateTime.now());
      await server.ai.configureProvider({
        'id': 'deepseek',
        'baseUrl': 'https://api.deepseek.com',
        'enabled': true,
        'model': 'deepseek-flash',
        'apiKey': 'workflow-private-test-secret',
      });
      await server.ai.configureBusiness({
        'provider': 'deepseek',
        'baseUrl': 'https://api.deepseek.com',
        'permissions': businessPermissions.keys.toList(),
      });
      final client = await ServiceClient.connect(
        original.path,
        vault: vault,
        launch: false,
      );
      late String archive;
      late Json command;
      late String jobId;
      try {
        final p = await client.request(
          'POST',
          '/v1/ai/workflows/preview',
          body: {
            'provider': 'deepseek',
            'baseUrl': 'https://api.deepseek.com',
            'workflowType': 'customer_analysis',
            'question': '分析合成客户',
            'object': {'type': 'customer', 'id': 'demo-customer-a'},
          },
        );
        final j = await client.request(
          'POST',
          '/v1/ai/workflows/start',
          body: {
            'workflowPreview': p['workflowPreview'],
            'requestId': const Uuid().v4(),
            'confirmed': true,
            'confirmBudget': true,
          },
        );
        jobId = j['id'] as String;
        for (var i = 0; i < 200; i++) {
          final row = await client.request('GET', '/v1/ai/requests/$jobId');
          if (row['status'] == 'succeeded') break;
          if (!['queued', 'running'].contains(row['status'])) {
            fail('workflow failed');
          }
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
        final row = await server.ai.repository.job(jobId);
        final action =
            server.ai.workflows.options(row!)['workflow']['actions'].single
                as Json;
        await client.request(
          'PUT',
          '/v1/ai/workflows/configuration',
          body: {'taskWritesEnabled': true},
        );
        final preview = await client.request(
          'POST',
          '/v1/ai/workflows/actions/preview',
          body: {
            'jobId': jobId,
            'actionId': action['id'],
            'expectedVersion': 1,
          },
        );
        command = {
          'commandId': const Uuid().v4(),
          'jobId': jobId,
          'actionId': action['id'],
          'expectedVersion': 1,
          'operation': 'execute',
          'approvalPreview': preview['approvalPreview'],
          'confirmed': true,
        };
        await client.request(
          'POST',
          '/v1/ai/workflows/actions/mutate',
          body: command,
        );
        await server.ai.glossary.mutate({
          'commandId': const Uuid().v4(),
          'action': 'create',
          'confirmed': true,
          'term': {'zh': '测试术语', 'en': 'Synthetic term', 'mandatory': false},
        });
        await server.ai.workflows.annotate({
          'commandId': const Uuid().v4(),
          'jobId': jobId,
          'expectedVersion': 2,
          'action': 'review',
          'text': '仅合成复盘记录，未证明成交',
          'confirmed': true,
        });
        await server.ai.workflows.annotate({
          'commandId': const Uuid().v4(),
          'jobId': jobId,
          'expectedVersion': 3,
          'action': 'reply',
          'text': 'Please confirm sample details.',
          'confirmed': true,
        });
        archive =
            (await client.request('POST', '/internal/backup', body: {}))['path']
                as String;
      } finally {
        client.dispose();
      }
      await server.close();
      final temporary = AppDatabase(NativeDatabase.memory());
      await temporary.ensureBuiltInData();
      try {
        final backup = FlyBackupService(
          database: temporary,
          dataRootPath: restored.path,
        );
        await backup.commitRestore(await backup.prepareRestore(archive));
      } finally {
        await temporary.close();
      }
      server = await LocalBusinessServer.start(
        restored.path,
        vault: vault,
        aiProvider: provider,
      );
      final replay = await server.ai.workflows.actions.mutate(command);
      final task = await server.business.task(replay['taskId'] as String);
      expect(task, isNotNull);
      expect((await server.business.query('tasks'))['items'], hasLength(5));
      expect((await server.ai.glossary.list({}))['items'], hasLength(1));
      final row = (await server.ai.repository.job(jobId))!;
      expect(
        server.ai.workflows.options(row)['workflow']['review']['text'],
        contains('合成复盘'),
      );
      expect(
        server.ai.workflows.options(row)['workflow']['replyDraft']['text'],
        'Please confirm sample details.',
      );
      expect(
        (await server.database.customSelect('PRAGMA user_version').getSingle())
            .data
            .values
            .single,
        25,
      );
      expect(
        (await server.database
                .customSelect('PRAGMA integrity_check')
                .getSingle())
            .data
            .values
            .single,
        'ok',
      );
      expect(
        jsonEncode(await server.ai.configuration()),
        isNot(contains('workflow-private-test-secret')),
      );
      expect(
        ((await server.ai.configuration())['providers'] as List).every(
          (c) => c['hasKey'] == false,
        ),
        true,
      );
      expect(provider.requests, hasLength(1));
    } finally {
      await server.close();
      await original.delete(recursive: true);
      await restored.delete(recursive: true);
    }
  });

  test('M4 workflow writers reject business identity, browser origin and unauthenticated HTTP', () async {
    final root = await Directory.systemTemp.createTemp('fly-workflow-auth-');
    final server = await LocalBusinessServer.start(
      root.path,
      vault: TestWorkflowVault(),
      aiProvider: TestWorkflowProvider(),
    );
    try {
      for (final scenario in ['none', 'business', 'browser']) {
        final http = HttpClient();
        try {
          final request = await http.postUrl(
            server.endpoint.resolve('/v1/ai/workflows/actions/mutate'),
          );
          request.headers.contentType = ContentType.json;
          if (scenario != 'none') {
            request.headers.set(
              'authorization',
              'Bearer ${scenario == 'business' ? server.identity.business : server.identity.desktop}',
            );
          }
          if (scenario == 'browser') {
            request.headers.set('Origin', 'https://example.invalid');
          }
          request.write('{}');
          final response = await request.close();
          expect(response.statusCode, isIn([401, 403]));
          await response.drain<void>();
        } finally {
          http.close(force: true);
        }
      }
      expect((await server.business.query('tasks'))['items'], isEmpty);
    } finally {
      await server.close();
      await root.delete(recursive: true);
    }
  });
}
