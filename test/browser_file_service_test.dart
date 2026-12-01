import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/browser_bridge.dart';
import 'package:fly/core/local_service/browser_file_service.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/browser_chat_bindings.dart';

import 'business_workflow_test.dart' show TestWorkflowVault;

void main() {
  late Directory root;
  late LocalBusinessServer server;
  late TestWorkflowVault vault;
  const extension = 'aedkbfkpaakddjnknbdaehlnlcbfkeia';
  final profile = '1' * 32;
  Future<Json> call(String view, [Json payload = const {}]) => server.files
      .handle({'view': view, 'payload': payload}, extension, profile);
  void scopes(Iterable<String> value) => server.browser.desktop('update', {
    'id': '$extension:$profile',
    'scopes': value.toList(),
  });
  Future<String> file({
    int size = 100003,
    String? relative,
    String? customer,
    String name = '产品目录 example.pdf',
  }) async {
    final id = const Uuid().v4();
    relative ??= 'files/inbox/$id/$name';
    if (!relative.contains('..') &&
        !relative.startsWith('/') &&
        !relative.contains(':') &&
        relative.startsWith('files/')) {
      final local = File('${root.path}/$relative');
      await local.parent.create(recursive: true);
      await local.writeAsBytes(List.generate(size, (i) => i % 251));
    }
    final now = DateTime.now();
    await server.database
        .into(server.database.attachments)
        .insert(
          AttachmentsCompanion.insert(
            id: id,
            ownerType: customer == null ? 'library' : 'customer',
            ownerId: customer ?? id,
            fileName: name,
            originalName: name,
            relativePath: relative,
            fileSize: size,
            mimeType: const Value('application/pdf'),
            createdAt: now,
            updatedAt: now,
          ),
        );
    return id;
  }

  Future<Json> create(String id, {Json extra = const {}}) async {
    final meta = await call('metadata', {'fileId': id});
    final result = await call('transfer_create', {
      'fileId': id,
      'version': meta['version'],
      'requestId': const Uuid().v4(),
      'confirmed': true,
      ...extra,
    });
    for (var i = 0; i < 500; i++) {
      final state = await call('transfer_status', {
        'transferId': result['transferId'],
      });
      if (state['state'] != 'preparing') {
        expect(state['state'], 'authorized', reason: '${state['error']}');
        return state;
      }
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    throw StateError('prepare timeout');
  }

  setUp(() async {
    root = await Directory.systemTemp.createTemp('fly-6c-files-');
    vault = TestWorkflowVault();
    server = await LocalBusinessServer.start(root.path, vault: vault);
    server.browser.enable();
    final code = server.browser.native('pair', extension, profile)['code'];
    server.browser.desktop('approve', {
      'code': code,
      'scopes': browserScopes.toList(),
    });
  });
  tearDown(() async {
    await server.close();
    await root.delete(recursive: true);
  });
  test('transport-bounded long names preserve extension and valid Unicode at both ends', () async {
    for (final name in [
      '${'产品' * 100}最终目录.pdf',
      '${'a' * 149}😀${'b' * 60}😀安装图.png',
      '${'x' * 190}😀${'b' * 22}.pdf',
    ]) {
      final id = await file(
        name: name,
        relative: 'files/long-${const Uuid().v4()}.bin',
      );
      final meta = await call('metadata', {'fileId': id}),
          short = meta['name'] as String;
      expect(short.length, lessThanOrEqualTo(180));
      expect(short, contains('...'));
      expect(short.endsWith(name.endsWith('.pdf') ? '.pdf' : '.png'), true);
      expect(utf8.decode(utf8.encode(short)), short);
    }
  });

  test(
    'list grant never grants content, metadata, customer files or previews',
    () async {
      final id = await file();
      final customer = (await server.business.customers.createCustomer(
        name: 'Synthetic customer',
      )).id;
      await file(customer: customer);
      scopes(['files.list']);
      expect((await call('list'))['total'], 1);
      for (final view in ['metadata', 'thumbnail', 'transfer_create']) {
        await expectLater(call(view, {'fileId': id}), throwsA(anything));
      }
      await expectLater(
        server.files.handle(
          {'view': 'list', 'payload': {}},
          extension,
          '2' * 32,
        ),
        throwsA(anything),
      );
    },
  );
  test('real chunk bytes, sequential offsets, duplicate last chunk, full checksum and explicit recent action', () async {
    final id = await file(size: 1024 * 1024 + 3);
    final transfer = await create(id);
    final bytes = BytesBuilder(copy: false);
    await expectLater(
      call('transfer_read', {
        'transferId': transfer['transferId'],
        'offset': browserFileChunkBytes,
      }),
      throwsA(isA<AiFailure>()),
    );
    for (
      var offset = 0;
      offset < (transfer['totalBytes'] as int);
      offset += browserFileChunkBytes
    ) {
      final chunk = await call('transfer_read', {
        'transferId': transfer['transferId'],
        'offset': offset,
      });
      final data = base64Decode(chunk['data'] as String);
      expect(sha256.convert(data).toString(), chunk['checksum']);
      expect(utf8.encode(jsonEncode(chunk)).length, lessThan(40000));
      if (offset == 0) {
        expect(
          await call('transfer_read', {
            'transferId': transfer['transferId'],
            'offset': offset,
          }),
          chunk,
        );
      }
      bytes.add(data);
    }
    final digest = sha256.convert(bytes.takeBytes()).toString();
    expect(digest, transfer['checksum']);
    final complete = {
      'transferId': transfer['transferId'],
      'size': transfer['totalBytes'],
      'checksum': digest,
      'purpose': 'download',
    };
    expect((await call('transfer_complete', complete))['state'], 'completed');
    expect((await call('transfer_complete', complete))['state'], 'completed');
    final recent = (await call('recent'))['items'] as List;
    expect(recent.single['recent']['action'], 'download');
    expect(recent.single['recent']['sent'], 'unknown');
    expect(
      await Directory('${root.path}/cache/browser-transfers')
          .list()
          .where((e) => e.path.endsWith('.bin'))
          .isEmpty,
      true,
    );
    expect(
      (await server.database.select(server.database.attachments).get())
          .single
          .deletedAt,
      isNull,
    );
  });
  test('concurrent create idempotency, cancellation, revocation and no raw path API', () async {
    final id = await file();
    final meta = await call('metadata', {'fileId': id});
    final request = {
      'fileId': id,
      'version': meta['version'],
      'requestId': const Uuid().v4(),
      'confirmed': true,
    };
    final two = await Future.wait([
      call('transfer_create', request),
      call('transfer_create', request),
    ]);
    expect(two[0]['transferId'], two[1]['transferId']);
    await call('transfer_cancel', {'transferId': two[0]['transferId']});
    expect(
      (await call('transfer_status', {
        'transferId': two[0]['transferId'],
      }))['state'],
      'cancelled',
    );
    final next = await create(id);
    scopes(browserScopes.where((s) => s != 'files.transfer'));
    await expectLater(
      call('transfer_read', {'transferId': next['transferId'], 'offset': 0}),
      throwsA(anything),
    );
    scopes(browserScopes);
    await expectLater(
      call('transfer_read', {'transferId': next['transferId'], 'offset': 0}),
      throwsA(isA<AiFailure>()),
    );
    await expectLater(
      call('metadata', {'fileId': id, 'path': 'C:/Windows/win.ini'}),
      throwsA(isA<AiFailure>()),
    );
  });
  test(
    'indexed absolute, traversal and private database paths are refused',
    () async {
      for (final path in [
        '../outside.pdf',
        '/etc/passwd',
        'C:/Windows/win.ini',
        'fly.db',
        'files/../fly.db',
      ]) {
        final id = await file(relative: path, size: 1);
        await expectLater(create(id), throwsA(isA<AiFailure>()));
      }
    },
  );
  test('changed source, deleted source and incorrect final checksum never become ready', () async {
    final id = await file();
    final t = await create(id);
    await (server.database.update(
      server.database.attachments,
    )..where((r) => r.id.equals(id))).write(
      AttachmentsCompanion(
        updatedAt: Value(DateTime.now().add(const Duration(seconds: 1))),
      ),
    );
    await expectLater(
      call('transfer_read', {'transferId': t['transferId'], 'offset': 0}),
      throwsA(isA<AiFailure>()),
    );
    final second = await create(id);
    await expectLater(
      call('transfer_complete', {
        'transferId': second['transferId'],
        'size': 100003,
        'checksum': '0' * 64,
        'purpose': 'attachment_prepared',
      }),
      throwsA(isA<AiFailure>()),
    );
    await (server.database.update(server.database.attachments)
          ..where((r) => r.id.equals(id)))
        .write(AttachmentsCompanion(deletedAt: Value(DateTime.now())));
    await expectLater(
      call('transfer_read', {'transferId': second['transferId'], 'offset': 0}),
      throwsA(isA<AiFailure>()),
    );
    expect((await call('recent'))['items'], isEmpty);
  });
  test('active progress renews idle TTL while duplicates, idle time and hard cap cannot retain snapshots forever', () async {
    final id = await file();
    final meta = await call('metadata', {'fileId': id});
    var now = DateTime.now();
    final other = BrowserFileService(
      server.business,
      server.browser,
      root.path,
      clock: () => now,
    );
    Future<Json> request(String view, Json payload) =>
        other.handle({'view': view, 'payload': payload}, extension, profile);
    Future<String> start() async {
      final result = await request('transfer_create', {
        'fileId': id,
        'version': meta['version'],
        'requestId': const Uuid().v4(),
        'confirmed': true,
      });
      for (var i = 0; i < 500; i++) {
        final status = await request('transfer_status', {
          'transferId': result['transferId'],
        });
        if (status['state'] == 'authorized') {
          return result['transferId'] as String;
        }
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      throw StateError('preparation timeout');
    }

    try {
      final a = await start();
      now = now.add(const Duration(minutes: 10));
      await request('transfer_read', {'transferId': a, 'offset': 0});
      now = now.add(const Duration(minutes: 10));
      await request('transfer_read', {'transferId': a, 'offset': 16384});
      now = now.add(const Duration(minutes: 10));
      await request('transfer_read', {'transferId': a, 'offset': 16384});
      now = now.add(const Duration(minutes: 6));
      await expectLater(
        request('transfer_read', {'transferId': a, 'offset': 32768}),
        throwsA(
          isA<AiFailure>().having(
            (e) => e.code,
            'code',
            'FILE_TRANSFER_EXPIRED',
          ),
        ),
      );
      final b = await start();
      for (var i = 0; i < 4; i++) {
        now = now.add(const Duration(minutes: 14));
        await request('transfer_read', {'transferId': b, 'offset': i * 16384});
      }
      now = now.add(const Duration(minutes: 5));
      await expectLater(
        request('transfer_read', {'transferId': b, 'offset': 65536}),
        throwsA(
          isA<AiFailure>().having(
            (e) => e.code,
            'code',
            'FILE_TRANSFER_EXPIRED',
          ),
        ),
      );
      expect(
        (await server.database.select(server.database.attachments).get())
            .length,
        1,
      );
    } finally {
      await other.close();
    }
  });

  test(
    'zero bytes and expiry are explicit and do not alter analysis checkpoints',
    () async {
      final id = await file(size: 0);
      final t = await create(id);
      expect(
        (await call('transfer_read', {
          'transferId': t['transferId'],
          'offset': 0,
        }))['endOfFile'],
        true,
      );
      expect(
        (await call('transfer_complete', {
          'transferId': t['transferId'],
          'size': 0,
          'checksum': sha256.convert([]).toString(),
          'purpose': 'download',
        }))['state'],
        'completed',
      );
      var now = DateTime.now();
      final other = BrowserFileService(
        server.business,
        server.browser,
        root.path,
        clock: () => now,
      );
      final meta = await call('metadata', {'fileId': id});
      final first = await other.handle(
        {
          'view': 'transfer_create',
          'payload': {
            'fileId': id,
            'version': meta['version'],
            'requestId': const Uuid().v4(),
            'confirmed': true,
          },
        },
        extension,
        profile,
      );
      now = now.add(const Duration(minutes: 16));
      await expectLater(
        other.handle(
          {
            'view': 'transfer_read',
            'payload': {'transferId': first['transferId'], 'offset': 0},
          },
          extension,
          profile,
        ),
        throwsA(isA<AiFailure>()),
      );
      await other.close();
      expect(
        await server.ai.repository.rows(
          'SELECT * FROM chat_analysis_checkpoints',
        ),
        isEmpty,
      );
    },
  );
  test('cross-customer confirmation cannot override access; binding switch stops continuation', () async {
    final a = (await server.business.customers.createCustomer(
      name: 'Synthetic A',
    )).id;
    final b = (await server.business.customers.createCustomer(
      name: 'Synthetic B',
    )).id;
    final id = await file(customer: a);
    final identity = {'account': '3' * 32, 'conversation': '4' * 32};
    await BrowserChatBindings(server.business, server.browser).handle(
      {
        'view': 'chat_bind',
        ...identity,
        'version': 0,
        'customerId': b,
        'command': '5' * 32,
        'confirmed': true,
      },
      extension,
      profile,
    );
    final target = {...identity, 'bindingVersion': 1, 'customerId': b};
    await expectLater(
      create(id, extra: {'target': target}),
      throwsA(isA<AiFailure>()),
    );
    final t = await create(
      id,
      extra: {'target': target, 'crossCustomerConfirmed': true},
    );
    await BrowserChatBindings(server.business, server.browser).handle(
      {
        'view': 'chat_bind',
        ...identity,
        'version': 1,
        'customerId': a,
        'command': '6' * 32,
        'confirmed': true,
      },
      extension,
      profile,
    );
    await expectLater(
      call('transfer_read', {'transferId': t['transferId'], 'offset': 0}),
      throwsA(isA<AiFailure>()),
    );
    scopes(browserScopes.where((s) => s != 'files.customer.read'));
    await expectLater(
      create(id, extra: {'crossCustomerConfirmed': true}),
      throwsA(anything),
    );
  });
  test('pause blocks reads, resume rechecks and an unknown transfer stays isolated', () async {
    final id = await file();
    final t = await create(id);
    await call('transfer_pause', {'transferId': t['transferId']});
    await expectLater(
      call('transfer_read', {'transferId': t['transferId'], 'offset': 0}),
      throwsA(isA<AiFailure>()),
    );
    expect(
      (await call('transfer_resume', {'transferId': t['transferId']}))['state'],
      'authorized',
    );
    expect(
      (await call('transfer_read', {
        'transferId': t['transferId'],
        'offset': 0,
      }))['offset'],
      0,
    );
    await expectLater(
      call('transfer_read', {'transferId': 'f' * 32, 'offset': 0}),
      throwsA(isA<AiFailure>()),
    );
  });

  test('actual junction or symlink escape cannot read outside files', () async {
    final outside = await Directory.systemTemp.createTemp('fly-6c-outside-');
    final junction = '${root.path}/files/escape';
    await Directory('${root.path}/files').create();
    try {
      if (Platform.isWindows) {
        final result = await Process.run('powershell.exe', [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          "New-Item -ItemType Junction -Path '${junction.replaceAll("'", "''")}' -Target '${outside.path.replaceAll("'", "''")}' | Out-Null",
        ]);
        expect(
          result.exitCode,
          0,
          reason: 'Junction setup must be real: ${result.stderr}',
        );
      } else {
        await Link(junction).create(outside.path);
      }
      final id = await file(relative: 'files/escape/source.pdf');
      final source = File('${outside.path}/source.pdf');
      final before = await source.readAsBytes();
      await expectLater(create(id), throwsA(isA<AiFailure>()));
      expect(await source.readAsBytes(), before);
    } finally {
      // Non-recursive removal of this exact test link, never its target.
      if (await FileSystemEntity.type(junction, followLinks: false) !=
          FileSystemEntityType.notFound) {
        if (Platform.isWindows) {
          await Directory(junction).delete();
        } else {
          await Link(junction).delete();
        }
      }
      await outside.delete(recursive: true);
    }
  });

  test('favorites persist in existing settings and new Service cannot resume stale transfer IDs', () async {
    final id = await file();
    await call('favorite', {'fileId': id, 'favorite': true});
    final t = await create(id);
    await server.close();
    server = await LocalBusinessServer.start(root.path, vault: vault);
    expect((await call('favorites'))['items'], hasLength(1));
    await expectLater(
      call('transfer_status', {'transferId': t['transferId']}),
      throwsA(isA<AiFailure>()),
    );
    expect(
      await Directory('${root.path}/cache/browser-transfers')
          .list()
          .where((e) => e.path.endsWith('.bin'))
          .isEmpty,
      true,
    );
  });
}
