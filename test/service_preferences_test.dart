import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/desktop_service_controller.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/core/local_service/service_preferences.dart';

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
  test(
    'first-run defaults persist in background and start on user login',
    () async {
      final support = await Directory.systemTemp.createTemp('fly-preferences-');
      try {
        final initial = await ServicePreferences.load(support);
        expect(initial.keepRunning, isTrue);
        expect(initial.loginStartup, isTrue);
        await const ServicePreferences(
          keepRunning: false,
          loginStartup: false,
        ).save(support);
        final saved = await ServicePreferences.load(support);
        expect(saved.keepRunning, isFalse);
        expect(saved.loginStartup, isFalse);
        await File('${support.path}/local-service-settings.json')
            .writeAsString(jsonEncode({'keepRunning': false}));
        final partial = await ServicePreferences.load(support);
        expect(partial.keepRunning, isFalse);
        expect(partial.loginStartup, isTrue);
      } finally {
        await support.delete(recursive: true);
      }
    },
  );

  test(
    'startup registration retries safely, honors opt-out and manual stop',
    () async {
      final root = await Directory.systemTemp.createTemp('fly-startup-test-');
      final vault = _Vault();
      final server = await LocalBusinessServer.start(root.path, vault: vault);
      final client = await ServiceClient.connect(
        root.path,
        vault: vault,
        launch: false,
      );
      final registrations = <bool>[];
      var fail = true;
      final controller = DesktopServiceController(
        client: client,
        support: Directory('${root.path}/support'),
        preferences: const ServicePreferences(),
        executable: 'C:/Program Files/Fly/fly_service.exe',
        reconnect: () async {},
        backup: (_) async => null,
        startupRegistrar:
            ({required enabled, required executable, required root}) async {
              expect(executable, 'C:/Program Files/Fly/fly_service.exe');
              expect(root, client.root);
              registrations.add(enabled);
              if (fail) throw const FileSystemException('registration denied');
            },
      );
      try {
        await controller.initializeLoginStartup();
        expect(controller.startupError, isNotNull);
        expect((await client.request('GET', '/v1/health'))['status'], 'ready');
        fail = false;
        await controller.setPreferences(loginStartup: true);
        expect(controller.startupError, isNull);
        await controller.setPreferences(loginStartup: false);
        await controller.initializeLoginStartup();
        expect(registrations, [true, true, false]);
        expect(
          (await ServicePreferences.load(controller.support)).loginStartup,
          isFalse,
        );
        await controller.stop();
        expect(controller.connected, isFalse);
      } finally {
        controller.dispose();
        client.dispose();
        await server.close();
        await root.delete(recursive: true);
      }
    },
  );
}
