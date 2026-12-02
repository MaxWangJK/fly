import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/local_service/browser_workspace_business.dart';
import 'package:fly/core/local_service/business_service.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:uuid/uuid.dart';

class _Vault implements CredentialVault {
  final values = <String, String>{};
  @override
  String? read(String key) => values[key];
  @override
  void write(String key, String value) => values[key] = value;
  @override
  void delete(String key) => values.remove(key);
}

void main() {
  test('Workspace fixed previews bind object/version/principal and commit through original commands', () async {
    final root = await Directory.systemTemp.createTemp('fly-browser-business-');
    final server = await LocalBusinessServer.start(root.path, vault: _Vault());
    final ext = 'a' * 32, profile = '1' * 32, second = '2' * 32;
    void approve(String profile) {
      server.browser.enable();
      final pending = server.browser.native('pair', ext, profile);
      server.browser.desktop('approve', {
        'code': pending['code'],
        'scopes': [
          'workspace.business.read',
          'customers.read',
          'customers.create',
          'customers.update',
          'tasks.read',
          'tasks.create',
          'tasks.update',
        ],
      });
    }

    Future<Map<String, Object?>> call(
      String view,
      Map<String, dynamic> payload, [
      String? client,
    ]) => server.workspaceBusiness.handle(
      {'view': view, 'payload': payload},
      ext,
      client ?? profile,
    );
    Matcher failure(String code) =>
        throwsA(isA<BusinessFailure>().having((e) => e.code, 'code', code));
    Map<String, dynamic> preview(
      String kind,
      Map<String, dynamic> fields, {
      String? id,
      int version = 0,
    }) => {
      'kind': kind,
      'id': id,
      'expectedVersion': version,
      'fields': fields,
      'requestId': const Uuid().v4(),
    };
    try {
      approve(profile);
      approve(second);
      final create = preview('customers', {
        'name': 'Synthetic Harbor',
        'country': 'Australia',
      });
      final plan = await call('business_preview', create);
      expect(
        (await call('business_preview', create))['previewId'],
        plan['previewId'],
      );
      await expectLater(
        call('business_commit', {
          'previewId': plan['previewId'],
          'confirmed': true,
        }, second),
        failure('preview_expired'),
      );
      final result = await call('business_commit', {
        'previewId': plan['previewId'],
        'confirmed': true,
      });
      expect(
        await call('business_commit', {
          'previewId': plan['previewId'],
          'confirmed': true,
        }),
        result,
      );
      final id = result['id'] as String;
      final details = await call('business_detail', {
        'kind': 'customers',
        'id': id,
      });
      expect((details['fields'] as Map).keys, isNot(contains('email')));
      expect((details['fields'] as Map).keys, isNot(contains('notes')));
      final change = await call(
        'business_preview',
        preview(
          'customers',
          {'name': 'Updated Harbor'},
          id: id,
          version: result['version'] as int,
        ),
      );
      final updated = await call('business_commit', {
        'previewId': change['previewId'],
        'confirmed': true,
      });
      expect((await server.business.customer(id))!['name'], 'Updated Harbor');
      await expectLater(
        call(
          'business_preview',
          preview(
            'customers',
            {'name': 'Stale'},
            id: id,
            version: result['version'] as int,
          ),
        ),
        failure('version_conflict'),
      );
      await expectLater(
        call(
          'business_preview',
          preview(
            'customers',
            {'deletedAt': '2026-01-01'},
            id: id,
            version: updated['version'] as int,
          ),
        ),
        failure('invalid_field'),
      );
      final stalePlan = await call(
        'business_preview',
        preview(
          'customers',
          {'country': 'Canada'},
          id: id,
          version: updated['version'] as int,
        ),
      );
      await server.business.command(
        commandId: const Uuid().v4(),
        operation: 'customer.patch',
        id: id,
        body: {
          'expectedVersion': updated['version'],
          'patch': {'country': 'Germany'},
        },
      );
      await expectLater(
        call('business_commit', {
          'previewId': stalePlan['previewId'],
          'confirmed': true,
        }),
        failure('version_conflict'),
      );
      expect((await server.business.customer(id))!['country'], 'Germany');
      final taskPlan = await call(
        'business_preview',
        preview('tasks', {
          'title': 'Confirm dimensions',
          'dueDate': '2026-12-05',
        }),
      );
      final task = await call('business_commit', {
        'previewId': taskPlan['previewId'],
        'confirmed': true,
      });
      expect(
        await call('business_commit', {
          'previewId': taskPlan['previewId'],
          'confirmed': true,
        }),
        task,
      );
      final done = await call(
        'business_preview',
        preview(
          'tasks',
          {'completed': true},
          id: task['id'] as String,
          version: task['version'] as int,
        ),
      );
      await call('business_commit', {
        'previewId': done['previewId'],
        'confirmed': true,
      });
      final stored = (await server.business.task(task['id'] as String))!;
      expect(stored['status'], 'completed');
      expect(stored['completedAt'], isNotNull);
      final lists = await call('business_options', {'kind': 'tasks'});
      expect((lists['lists'] as List), isNotEmpty);
      var now = DateTime.utc(2026, 12, 2);
      final expiring = BrowserWorkspaceBusiness(
        server.business,
        server.browser,
        clock: () => now,
      );
      final expires = await expiring.handle(
        {
          'view': 'business_preview',
          'payload': preview('tasks', {'title': 'Must not be created'}),
        },
        ext,
        profile,
      );
      now = now.add(const Duration(minutes: 6));
      await expectLater(
        expiring.handle(
          {
            'view': 'business_commit',
            'payload': {'previewId': expires['previewId'], 'confirmed': true},
          },
          ext,
          profile,
        ),
        failure('preview_expired'),
      );
      server.browser.desktop('revoke', {'id': '$ext:$profile'});
      await expectLater(
        call('business_detail', {'kind': 'customers', 'id': id}),
        failure('browser_unpaired'),
      );
      expect(server.database.schemaVersion, 26);
    } finally {
      await server.close();
      await root.delete(recursive: true);
    }
  });
}
