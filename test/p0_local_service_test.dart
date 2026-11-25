import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/local_service/business_service.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/desktop_repositories.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/core/storage/database_safety.dart';
import 'package:uuid/uuid.dart';
import 'package:drift/native.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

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

void main() {
  test('failed schema upgrade restores the original snapshot and releases root ownership', () async {
    final root = await Directory.systemTemp.createTemp(
      'fly-p0-upgrade-failure-',
    );
    final db = AppDatabase(NativeDatabase(File('${root.path}/fly.db')));
    await db.ensureBuiltInData();
    final task = await LocalBusinessService(db).tasks
        .createTask(title: 'before-upgrade');
    await db.customStatement('DROP TABLE service_commands');
    await db.customStatement(
      'CREATE VIEW service_commands AS SELECT 1 AS marker',
    );
    await db.customStatement('PRAGMA user_version=21');
    await db.close();
    try {
      await expectLater(
        LocalBusinessServer.start(root.path, vault: _Vault()),
        throwsA(anything),
      );
      expect(DatabaseSafety.inspect('${root.path}/fly.db'), 21);
      final original = sqlite.sqlite3.open(
        '${root.path}/fly.db',
        mode: sqlite.OpenMode.readOnly,
      );
      try {
        expect(
          original.select('SELECT title FROM tasks WHERE id=?', [
            task.id,
          ]).single['title'],
          'before-upgrade',
        );
      } finally {
        original.close();
      }
      expect(await File('${root.path}/.fly-service.json').exists(), isFalse);
      final files = await Directory('${root.path}/backups').list().toList();
      expect(
        files.any((file) => file.path.contains('BeforeSchema21To25')),
        isTrue,
      );
      expect(files.any((file) => file.path.contains('FailedUpgrade-')), isTrue);
    } finally {
      await root.delete(recursive: true);
    }
  });
  test(
    'OS credential store persists and deletes an isolated synthetic secret',
    () {
      if (!Platform.isWindows && !Platform.isMacOS) return;
      final vault = CredentialVault.system();
      final key = 'Fly.P0.Test.${const Uuid().v4()}';
      try {
        expect(vault.read(key), isNull);
        vault.write(key, 'synthetic-${const Uuid().v4()}');
        final value = vault.read(key);
        expect(value, startsWith('synthetic-'));
        vault.write(key, 'replaced');
        expect(vault.read(key), 'replaced');
        vault.delete(key);
        expect(vault.read(key), isNull);
      } finally {
        vault.delete(key);
      }
    },
  );

  test('real loopback service authenticates, serializes desktop/API writes and survives a client close', () async {
    final root = await Directory.systemTemp.createTemp('fly-p0-http-');
    final vault = _Vault();
    final server = await LocalBusinessServer.start(root.path, vault: vault);
    final client = await ServiceClient.connect(
      root.path,
      vault: vault,
      launch: false,
    );
    AppDatabase? desktop;
    final http = HttpClient();
    try {
      final unauthorized = await http.getUrl(
        server.endpoint.resolve('/v1/customers'),
      );
      final denied = await unauthorized.close();
      expect(denied.statusCode, 401);
      await denied.drain<void>();
      final origin = await http.getUrl(
        server.endpoint.resolve('/v1/customers'),
      );
      origin.headers.set('Authorization', 'Bearer ${server.identity.desktop}');
      origin.headers.set('Origin', 'https://untrusted.example');
      final blocked = await origin.close();
      expect(blocked.statusCode, 403);
      await blocked.drain<void>();
      await expectLater(
        LocalBusinessServer.start(root.path, vault: vault),
        throwsStateError,
      );
      desktop = AppDatabase(await client.databaseConnection());
      final customers = DesktopCustomerRepository(desktop, client);
      final tasks = DesktopTaskRepository(desktop, client);
      final created = await customers.createCustomer(name: '桌面客户');
      expect((await customers.watchCustomer(created.id).first)!.name, '桌面客户');
      await customers.saveCustomer(created.copyWith(companyName: 'Company'));
      final latest = await customers.watchCustomer(created.id).first;
      expect(latest!.companyName, 'Company');
      final futures = List.generate(
        12,
        (i) => tasks.createTask(title: 'task $i'),
      );
      await Future.wait(futures);
      expect(
        (await client.request('GET', '/v1/tasks'))['items'],
        hasLength(12),
      );
      await expectLater(
        client.request('POST', '/v1/sql', body: {'sql': 'DROP TABLE tasks'}),
        throwsA(isA<BusinessFailure>()),
      );
      final text = await File('${root.path}/.fly-service.json').readAsString();
      expect(text, isNot(contains(server.identity.desktop)));
      expect(jsonDecode(text)['protocol'], 1);
      await desktop.close();
      desktop = null;
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(
        (await client.request('GET', '/v1/status'))['desktopConnections'],
        0,
      );
      final backup = await client.request(
        'POST',
        '/internal/backup',
        body: {'databaseOnly': true},
      );
      expect(DatabaseSafety.inspect(backup['path'] as String), 25);
      final again = AppDatabase(await client.databaseConnection());
      expect(await again.select(again.tasks).get(), hasLength(12));
      await again.close();
    } finally {
      await desktop?.close();
      http.close(force: true);
      client.dispose();
      await server.close();
      await root.delete(recursive: true);
    }
  }, timeout: const Timeout(Duration(minutes: 2)));
}
