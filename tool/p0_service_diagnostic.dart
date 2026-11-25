import 'dart:io';

import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/service_identity.dart';

// Dedicated synthetic directory only. Never use this diagnostic on user data.
Future<void> main() async {
  final root = await Directory.systemTemp.createTemp('fly-native-diagnostic-');
  final canonical = await root.resolveSymbolicLinks();
  try {
    final service = await LocalBusinessServer.start(root.path);
    stdout.writeln('startup passed');
    await service.close();
  } catch (e, stack) {
    stderr.writeln('$e\n$stack');
    exitCode = 1;
  } finally {
    CredentialVault.system().delete(ServiceIdentity.key(canonical));
    try {
      await root.delete(recursive: true);
    } catch (_) {
      /* Retain on lock. */
    }
  }
}
