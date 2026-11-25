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
    // A detached Windows helper has no stdout handle. Readiness is discovery +
    // authenticated health, never a successful write to the parent's console.
    if (stdout.hasTerminal) stdout.writeln('fly-service ready ${service.endpoint}');
    if (!Platform.isWindows) {
      ProcessSignal.sigterm.watch().listen((_) => service.close());
      ProcessSignal.sigint.watch().listen((_) => service.close());
    }
    await service.done;
  } on Object catch (error) {
    try {
      stderr.writeln('fly-service startup failed (${error.runtimeType}); data root remains unchanged');
    } catch (_) { /* Detached process has no console. No private payload logged. */ }
    exitCode = 1;
  }
}
