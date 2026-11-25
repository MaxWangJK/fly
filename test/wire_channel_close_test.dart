import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/local_service/wire_channel.dart';

void main() {
  test('closing native channel permits peer acknowledgement before fallback and cancels heartbeat', () async {
    for (var n = 0; n < 5; n++) {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final peerDone = Completer<void>();
      WebSocket? peer;
      server.listen((request) async {
        peer = await WebSocketTransformer.upgrade(request);
        peer!.listen(
          (_) {},
          onDone: () {
            if (!peerDone.isCompleted) peerDone.complete();
          },
        );
      });
      final socket = await WebSocket.connect('ws://127.0.0.1:${server.port}');
      socket.pingInterval = const Duration(seconds: 45);
      final channel = websocketChannel(socket);
      final done = channel.stream.drain<void>();
      try {
        await channel.sink.close();
        await done.timeout(const Duration(seconds: 2));
        await peerDone.future.timeout(const Duration(seconds: 2));
        // StreamChannel closes its public stream when its sink is closed.
        // Wait for the actual socket's peer acknowledgement, not sink.done;
        // one second is below the SDK's five-second fallback close timer.
        final clock = Stopwatch()..start();
        while (socket.readyState != WebSocket.closed &&
            clock.elapsed < const Duration(seconds: 1)) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        expect(socket.readyState, WebSocket.closed);
        expect(socket.closeCode, WebSocketStatus.normalClosure);
        expect(socket.pingInterval, isNull);
      } finally {
        await socket.close();
        await peer?.close();
        await server.close(force: true);
      }
    }
  });
}
