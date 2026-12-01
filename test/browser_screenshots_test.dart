import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drift/native.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/shared/backup/backup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/browser_chat_bindings.dart';

import 'business_workflow_test.dart' show TestWorkflowVault;

void main() {
  late Directory root;
  late LocalBusinessServer server;
  late TestWorkflowVault vault;
  const ext = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
  final profile = '1' * 32;
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jRZkAAAAASUVORK5CYII=',
  );
  Future<Json> call(String view, [Json payload = const {}]) async => server
      .tools
      .handle({'view': 'screenshots.$view', 'payload': payload}, ext, profile);
  Future<Json> begin({Json extra = const {}, Uint8List? bytes}) =>
      call('begin', {
        'requestId': const Uuid().v4(),
        'name': '截图 test.png',
        'size': (bytes ?? png).length,
        'checksum': sha256.convert(bytes ?? png).toString(),
        'confirmed': true,
        ...extra,
      });
  Future<void> chunk(Json u, {Uint8List? bytes, int offset = 0}) =>
      call('chunk', {
        'uploadId': u['uploadId'],
        'offset': offset,
        'data': base64Encode(bytes ?? png),
        'checksum': sha256.convert(bytes ?? png).toString(),
      }).then((_) {});
  setUp(() async {
    root = await Directory.systemTemp.createTemp('fly-6d-screenshot-');
    server = await LocalBusinessServer.start(
      root.path,
      vault: vault = TestWorkflowVault(),
    );
    server.browser.enable();
    final code = server.browser.native('pair', ext, profile)['code'];
    server.browser.desktop('approve', {
      'code': code,
      'scopes': browserScopes.toList(),
    });
  });
  tearDown(() async {
    await server.close();
    await root.delete(recursive: true);
  });
  test('PNG uses existing managed import, survives actual reopen, save receipt is idempotent', () async {
    final request = const Uuid().v4();
    final u = await begin(extra: {'requestId': request});
    await expectLater(
      call('save', {'uploadId': u['uploadId'], 'confirmed': true}),
      throwsA(anything),
    );
    await chunk(u);
    await chunk(u);
    final saved = await call('save', {
      'uploadId': u['uploadId'],
      'confirmed': true,
    });
    expect(saved['saved'], true);
    final repeat = await begin(extra: {'requestId': request});
    expect(repeat['offset'], png.length);
    await expectLater(
      begin(extra: {'requestId': request, 'name': 'different.png'}),
      throwsA(anything),
    );
    expect(
      await call('save', {'uploadId': u['uploadId'], 'confirmed': true}),
      saved,
    );
    final row = await server.ai.repository.one(
      'SELECT * FROM attachments WHERE id=?',
      [saved['id'] as String],
    );
    expect(row!['owner_type'], 'library');
    expect(
      await File('${root.path}/${row['relative_path']}').readAsBytes(),
      png,
    );
    expect(await server.ai.repository.rows('SELECT * FROM ai_jobs'), isEmpty);
    expect(
      await server.ai.repository.rows('SELECT * FROM ai_attachments'),
      isEmpty,
    );
    await server.close();
    server = await LocalBusinessServer.start(
      root.path,
      vault: TestWorkflowVault(),
    );
    expect(
      (await server.ai.repository.one(
        'SELECT original_name FROM attachments WHERE id=?',
        [saved['id'] as String],
      ))!['original_name'],
      '截图 test.png',
    );
  });
  test('limits, offset, hash, explicit confirmation, grant revocation and corrupt PNG fail closed', () async {
    await expectLater(begin(extra: {'name': '../bad.png'}), throwsA(anything));
    await expectLater(begin(extra: {'confirmed': false}), throwsA(anything));
    await expectLater(
      begin(extra: {'size': 8 * 1024 * 1024}),
      throwsA(anything),
    );
    final u = await begin();
    await expectLater(chunk(u, offset: 1), throwsA(anything));
    await expectLater(
      call('chunk', {
        'uploadId': u['uploadId'],
        'offset': 0,
        'data': base64Encode(png),
        'checksum': '0' * 64,
      }),
      throwsA(anything),
    );
    await call('cancel', {'uploadId': u['uploadId']});
    final bad = Uint8List.fromList(List.filled(30, 0));
    final b = await begin(bytes: bad);
    await chunk(b, bytes: bad);
    await expectLater(
      call('save', {'uploadId': b['uploadId'], 'confirmed': true}),
      throwsA(anything),
    );
    await call('cancel', {'uploadId': b['uploadId']});
    final revoked = await begin();
    server.browser.desktop('update', {
      'id': '$ext:$profile',
      'scopes': ['files.list'],
    });
    await expectLater(chunk(revoked), throwsA(anything));
    expect(
      await server.ai.repository.rows('SELECT * FROM attachments'),
      isEmpty,
    );
  });
  test('customer attachment rechecks binding, cannot silently redirect to another customer', () async {
    final a = (await server.business.customers.createCustomer(
          name: 'Synthetic A',
        )).id,
        b = (await server.business.customers.createCustomer(
          name: 'Synthetic B',
        )).id;
    final identity = {
      'account': '2' * 32,
      'conversation': '3' * 32,
      'platform': 'messenger',
    };
    final bindings = BrowserChatBindings(server.business, server.browser);
    await bindings.handle(
      {
        'view': 'chat_bind',
        ...identity,
        'command': '4' * 32,
        'version': 0,
        'confirmed': true,
        'customerId': a,
      },
      ext,
      profile,
    );
    final u = await begin(
      extra: {
        'customerId': a,
        'target': {...identity, 'bindingVersion': 1},
      },
    );
    await chunk(u);
    await bindings.handle(
      {
        'view': 'chat_bind',
        ...identity,
        'command': '5' * 32,
        'version': 1,
        'confirmed': true,
        'customerId': b,
      },
      ext,
      profile,
    );
    await expectLater(
      call('save', {'uploadId': u['uploadId'], 'confirmed': true}),
      throwsA(anything),
    );
    await call('cancel', {'uploadId': u['uploadId']});
    final v = await begin(
      extra: {
        'customerId': b,
        'target': {...identity, 'bindingVersion': 2},
      },
    );
    await chunk(v);
    final saved = await call('save', {
      'uploadId': v['uploadId'],
      'confirmed': true,
    });
    final row = await server.ai.repository.one(
      'SELECT owner_type,owner_id FROM attachments WHERE id=?',
      [saved['id'] as String],
    );
    expect(row!['owner_type'], 'customer');
    expect(row['owner_id'], b);
  });
  test('customer version changes during upload reject commit', () async {
    final customer = (await server.business.customers.createCustomer(
      name: 'Synthetic version',
    )).id;
    final identity = {'account': '6' * 32, 'conversation': '7' * 32};
    await BrowserChatBindings(server.business, server.browser).handle(
      {
        'view': 'chat_bind',
        ...identity,
        'command': '8' * 32,
        'version': 0,
        'confirmed': true,
        'customerId': customer,
      },
      ext,
      profile,
    );
    final u = await begin(
      extra: {
        'customerId': customer,
        'target': {...identity, 'bindingVersion': 1},
      },
    );
    await chunk(u);
    await server.ai.repository.execute(
      'UPDATE customers SET updated_at=updated_at+1 WHERE id=?',
      [customer],
    );
    await expectLater(
      call('save', {'uploadId': u['uploadId'], 'confirmed': true}),
      throwsA(
        isA<AiFailure>().having(
          (e) => e.code,
          'code',
          'SCREENSHOT_DESTINATION_CHANGED',
        ),
      ),
    );
    expect(
      await server.ai.repository.rows('SELECT id FROM attachments'),
      isEmpty,
    );
  });
  test('saved screenshot survives complete backup and actual restore to another root', () async {
    final u = await begin();
    await chunk(u);
    final saved = await call('save', {
      'uploadId': u['uploadId'],
      'confirmed': true,
    });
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
    final restored = await Directory.systemTemp.createTemp(
      'fly6d-screenshot-restored-',
    );
    LocalBusinessServer? reopened;
    try {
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
      reopened = await LocalBusinessServer.start(
        restored.path,
        vault: TestWorkflowVault(),
      );
      final row = await reopened.ai.repository.one(
        'SELECT * FROM attachments WHERE id=?',
        [saved['id'] as String],
      );
      expect(row!['original_name'], '截图 test.png');
      expect(
        await File('${restored.path}/${row['relative_path']}').readAsBytes(),
        png,
      );
      expect(
        await reopened.ai.repository.rows('SELECT * FROM ai_jobs'),
        isEmpty,
      );
    } finally {
      await reopened?.close();
      await restored.delete(recursive: true);
    }
  });
}
