import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fly_service/fly_service.dart';

/// Parent supplies one bounded JSON bootstrap line over a private stdin pipe.
/// Keep stdin open for the lifetime of the service. EOF stops it immediately.
Future<void> main(List<String> arguments) async {
  if (arguments.isNotEmpty) {
    stderr.writeln('service_configuration_invalid');
    exitCode = 64;
    return;
  }
  LocalHealthService? service;
  final input = StreamIterator<List<int>>(stdin);
  try {
    final bytes = <int>[];
    List<int>? rest;
    await (() async {
      while (await input.moveNext()) {
        final chunk = input.current;
        final newline = chunk.indexOf(10);
        final prefix = newline < 0 ? chunk : chunk.sublist(0, newline);
        if (bytes.length + prefix.length > 1024) {
          throw const FormatException();
        }
        bytes.addAll(prefix);
        if (newline >= 0) {
          rest = chunk.sublist(newline + 1);
          return;
        }
      }
      throw const FormatException();
    })().timeout(const Duration(seconds: 10));
    if (rest?.isNotEmpty ?? false) throw const FormatException();
    final raw = jsonDecode(utf8.decode(bytes));
    if (raw is! Map<String, dynamic> ||
        raw.length != 2 ||
        raw['token'] is! String ||
        raw['expiresAt'] is! String) {
      throw const FormatException();
    }
    final session = ServiceSession(
      token: raw['token'] as String,
      expiresAt: DateTime.parse(raw['expiresAt'] as String),
    );
    bytes.fillRange(0, bytes.length, 0);
    service = await LocalHealthService.start(session: session);
    stdout.writeln(
      jsonEncode({
        'type': 'ready',
        'apiVersion': 1,
        'endpoint': service.endpoint.toString(),
        'capabilities': ['health.read'],
      }),
    );
    await stdout.flush();
    final running = service;
    unawaited(() async {
      try {
        // This prototype accepts no further commands via stdin.
        await input.moveNext();
      } on Object {
        // Parent closed or cancelled its pipe.
      } finally {
        await running.close();
      }
    }());
    await running.done;
  } on Object {
    stderr.writeln('service_start_failed');
    exitCode = 1;
  } finally {
    await service?.close();
    await input.cancel();
  }
}
