import 'dart:io';

import 'package:fly/core/local_service/local_business_server.dart';

Future<void> main(List<String> arguments) async {
  if (arguments.length != 2 || arguments.first != '--root') {
    stderr.writeln('usage: fly_service --root <data-directory>');
    exitCode = 64;
    return;
  }
  try {
    final service = await LocalBusinessServer.start(arguments[1]);
    // Deliberately only public readiness metadata, never authentication material.
    stdout.writeln('fly-service ready ${service.endpoint}');
    if (!Platform.isWindows) {
      ProcessSignal.sigterm.watch().listen((_) => service.close());
      ProcessSignal.sigint.watch().listen((_) => service.close());
    }
    await service.done;
  } on Object {
    stderr.writeln('fly-service startup failed; data root remains unchanged');
    exitCode = 1;
  }
}
