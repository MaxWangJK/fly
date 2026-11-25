import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:stream_channel/stream_channel.dart';

Object? _encode(Object? value) => switch (value) {
  Uint8List() => {'_flyBytes': base64Encode(value)},
  List() => value.map(_encode).toList(),
  Map() => value.map((k, v) => MapEntry('$k', _encode(v))),
  _ => value,
};
Object? _decode(Object? value) => switch (value) {
  Map() when value.length == 1 && value['_flyBytes'] is String => base64Decode(
    value['_flyBytes'] as String,
  ),
  Map() => value.map((k, v) => MapEntry(k, _decode(v))),
  List() => value.map(_decode).toList(),
  _ => value,
};

/// Private native desktop compatibility transport, never a browser grant.
StreamChannel<Object?> websocketChannel(WebSocket socket) {
  final channel = StreamChannelController<Object?>();
  var inboundClosed = false;
  void closeInbound() {
    if (inboundClosed) return;
    inboundClosed = true;
    channel.local.sink.close();
  }

  final input = socket.listen(
    (value) {
      if (inboundClosed) return;
      try {
        channel.local.sink.add(_decode(jsonDecode(value as String)));
      } catch (e, s) {
        channel.local.sink.addError(e, s);
        socket.pingInterval = null;
        socket.close().ignore();
      }
    },
    onDone: closeInbound,
    onError: (Object error, StackTrace stack) {
      if (!inboundClosed) channel.local.sink.addError(error, stack);
      closeInbound();
    },
  );
  void closeSocket() {
    socket.pingInterval = null;
    socket.close().whenComplete(() async {
      closeInbound();
      await input.cancel();
    }).ignore();
  }

  channel.local.stream.listen(
    (value) {
      if (socket.readyState != WebSocket.open) {
        closeInbound();
        return;
      }
      try {
        socket.add(jsonEncode(_encode(value)));
      } catch (_) {
        closeInbound();
        closeSocket();
      }
    },
    onDone: closeSocket,
    onError: (Object _) => closeSocket(),
  );
  return channel.foreign;
}
