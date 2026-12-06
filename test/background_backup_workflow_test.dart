import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/desktop_repositories.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/features/files/data/managed_file_repository.dart';
import 'package:fly/features/files/data/managed_file_storage.dart';
import 'package:fly/shared/backup/backup_service.dart';

class _Vault implements CredentialVault {
  final entries = <String, String>{};
  @override
  String? read(String key) => entries[key];
  @override
  void write(String key, String value) {
    entries[key] = value;
  }

  @override
  void delete(String key) {
    entries.remove(key);
  }
}

void main() {
  test('automatic backup keeps desktop attached and writable, restores frozen records and 20 MiB media', () async {
    final root = await Directory.systemTemp.createTemp(
      'fly-background-backup-',
    );
    final vault = _Vault();
    final server = await LocalBusinessServer.start(root.path, vault: vault);
    final client = await ServiceClient.connect(
      root.path,
      vault: vault,
      launch: false,
    );
    final desktop = AppDatabase(await client.databaseConnection());
    final tasks = DesktopTaskRepository(desktop, client);
    PreparedRestore? prepared;
    try {
      final task = await tasks.createTask(title: 'before snapshot');
      final input = File('${root.path}/test-video.mp4');
      final bytes = Uint8List(20 * 1024 * 1024);
      bytes[0] = 15;
      bytes[bytes.length - 1] = 20;
      await input.writeAsBytes(bytes);
      final storage = ManagedFileStorage(root.path);
      final copied = await storage.import(input.path);
      await ManagedFileRepository(server.database).commit(copied);
      await input.delete();
      final status = await client.request('GET', '/v1/status');
      expect(status['features'], contains('backup.background.v1'));
      final timer = Stopwatch()..start();
      await client.request('POST', '/internal/backup/automatic', body: {});
      expect(timer.elapsed, lessThan(const Duration(seconds: 2)));
      var sawFiles = false;
      var polls = 0;
      while (polls++ < 1000) {
        final state =
            ((await client.request('GET', '/v1/status'))['automaticBackup']
                as Map)['state'];
        if (state == 'files') {
          sawFiles = true;
          break;
        }
        expect(state, isNot('failed'));
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(sawFiles, isTrue);
      final write = Stopwatch()..start();
      await tasks.saveTask(task.copyWith(title: 'edited during backup'));
      expect(write.elapsed, lessThan(const Duration(seconds: 2)));
      expect(
        (await tasks.watchTask(task.id).first)!.title,
        'edited during backup',
      );
      // Repeated queue requests don't create another competing worker.
      await client.request('POST', '/internal/backup/automatic', body: {});
      String? state;
      for (var i = 0; i < 2000; i++) {
        state =
            ((await client.request('GET', '/v1/status'))['automaticBackup']
                    as Map)['state']
                as String;
        if (state == 'succeeded' || state == 'failed') break;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(state, 'succeeded');
      final backup = FlyBackupService(
        database: desktop,
        dataRootPath: root.path,
      );
      final files = await backup.listBackups();
      expect(files, hasLength(1));
      prepared = await backup.prepareRestore(files.single.path);
      final recovered = AppDatabase(
        NativeDatabase(File('${prepared.directory.path}/fly.db')),
      );
      try {
        final row = await (recovered.select(
          recovered.tasks,
        )..where((t) => t.id.equals(task.id))).getSingle();
        expect(row.title, 'before snapshot');
        expect(
          await File('${prepared.directory.path}/${copied.relativePath}')
              .readAsBytes(),
          bytes,
        );
      } finally {
        await recovered.close();
      }
      final noAuth = HttpClient();
      try {
        final response = await (await noAuth.postUrl(
          server.endpoint.resolve('/internal/backup/automatic'),
        )).close();
        expect(response.statusCode, 401);
        await response.drain<void>();
      } finally {
        noAuth.close(force: true);
      }
    } finally {
      await prepared?.dispose();
      await desktop.close();
      client.dispose();
      await server.close();
      await root.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('missing snapshot file fails closed and never advances the successful backup date', () async {
    final root = await Directory.systemTemp.createTemp(
      'fly-background-missing-',
    );
    final vault = _Vault();
    final server = await LocalBusinessServer.start(root.path, vault: vault);
    final client = await ServiceClient.connect(
      root.path,
      vault: vault,
      launch: false,
    );
    try {
      await ManagedFileRepository(server.database).commit(
        const ImportedFile(
          id: 'missing',
          relativePath: 'files/not-downloaded.pdf',
          name: 'not-downloaded.pdf',
          size: 20,
          sha256: 'expected-but-not-downloaded',
        ),
      );
      await client.request('POST', '/internal/backup/automatic', body: {});
      Map? result;
      for (var i = 0; i < 1000; i++) {
        result =
            (await client.request('GET', '/v1/status'))['automaticBackup']
                as Map;
        if (result['state'] == 'failed' || result['state'] == 'succeeded') {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(result!['state'], 'failed');
      expect(result['error'], 'backup_source_unavailable');
      expect(
        await FlyBackupService(
          database: server.database,
          dataRootPath: root.path,
        ).listBackups(),
        isEmpty,
      );
      expect(
        await FlyBackupService(
          database: server.database,
          dataRootPath: root.path,
        ).automaticBackupDue(),
        isTrue,
      );
    } finally {
      client.dispose();
      await server.close();
      await root.delete(recursive: true);
    }
  });
}
