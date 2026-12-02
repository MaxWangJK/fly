import 'dart:io';

import 'package:drift/drift.dart' show Variable;

import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/local_service/browser_workspace_preferences.dart';
import 'package:fly/core/local_service/business_service.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/local_business_server.dart';

class _Vault implements CredentialVault {
  final values = <String, String>{};
  @override
  String? read(String key) => values[key];
  @override
  void write(String key, String secret) => values[key] = secret;
  @override
  void delete(String key) => values.remove(key);
}

void main() {
  test('workspace layout is durable, principal-scoped, versioned and narrowly validated', () async {
    final root = await Directory.systemTemp.createTemp('fly-workspace-prefs-');
    final vault = _Vault();
    var server = await LocalBusinessServer.start(root.path, vault: vault);
    final extension = 'a' * 32, first = '1' * 32, second = '2' * 32;
    void approve(String profile, List<String> scopes) {
      server.browser.enable();
      final pending = server.browser.native('pair', extension, profile);
      server.browser.desktop('approve', {
        'code': pending['code'],
        'scopes': scopes,
      });
    }

    Future<Map<String, Object?>> call(
      String profile,
      Map<String, dynamic> data,
    ) => BrowserWorkspacePreferences(
      server.business,
      server.browser,
    ).handle(data, extension, profile);
    Matcher failure(String code) =>
        throwsA(isA<BusinessFailure>().having((e) => e.code, 'code', code));
    try {
      approve(first, [
        'workspace.preferences.read',
        'workspace.preferences.write',
      ]);
      approve(second, ['workspace.preferences.read']);
      final initial = await call(first, {'view': 'workspace_preferences'});
      expect(initial['version'], 0);
      final value = BrowserWorkspacePreferences.defaults();
      value['websites'] = [
        {
          'id': 'mail',
          'title': 'Work mail',
          'url': 'https://example.invalid/mail',
        },
      ];
      final save = {
        'view': 'workspace_preferences_save',
        'expectedVersion': 0,
        'value': value,
      };
      expect((await call(first, save))['version'], 1);
      expect(
        (await call(first, save))['version'],
        1,
        reason: 'lost-reply retry is idempotent',
      );
      expect(
        (await call(second, {'view': 'workspace_preferences'}))['version'],
        0,
      );
      await expectLater(call(second, save), failure('scope_required'));
      await expectLater(
        call(first, {...save, 'value': BrowserWorkspacePreferences.defaults()}),
        failure('binding_conflict'),
      );
      for (final url in [
        'file:///private',
        'javascript:alert(1)',
        'https://user:secret@example.invalid/',
        'https://example.invalid/ bad',
        'https://example.invalid/${'图' * 200}',
      ]) {
        await expectLater(
          call(first, {
            ...save,
            'expectedVersion': 1,
            'value': {
              ...value,
              'websites': [
                {'id': 'bad', 'title': 'Bad', 'url': url},
              ],
            },
          }),
          failure('invalid_preferences'),
        );
      }
      await expectLater(
        call(first, {
          ...save,
          'expectedVersion': 1,
          'value': {...value, 'apiKey': 'not-allowed'},
        }),
        failure('invalid_preferences'),
      );
      await expectLater(
        call(first, {'view': 'workspace_preferences', 'path': root.path}),
        failure('invalid_preferences'),
      );
      await server.close();
      server = await LocalBusinessServer.start(root.path, vault: vault);
      final restored = await call(first, {'view': 'workspace_preferences'});
      expect(restored['version'], 1);
      expect((restored['value'] as Map)['websites'], value['websites']);
      await server.database.customUpdate(
        "UPDATE app_settings SET value=? WHERE key LIKE 'browser.workspace.v1.%'",
        variables: [const Variable('{invalid json')],
      );
      expect(
        (await call(first, {'view': 'workspace_preferences'}))['version'],
        0,
      );
      final corrupt = await server.database
          .customSelect(
            "SELECT value FROM app_settings WHERE key LIKE 'browser.workspace.v1.%'",
          )
          .getSingle();
      expect(
        corrupt.read<String>('value'),
        '{invalid json',
        reason: 'read fallback never deletes/replaces the original record',
      );
      server.browser.desktop('revoke', {'id': '$extension:$first'});
      await expectLater(
        call(first, {'view': 'workspace_preferences'}),
        failure('browser_unpaired'),
      );
    } finally {
      await server.close();
      await root.delete(recursive: true);
    }
  });
}
