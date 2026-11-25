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
  var closing = false;
  void closeInbound() {
    if (inboundClosed) return;
    inboundClosed = true;
    channel.local.sink.close();
  }

  void closeSocket() {
    if (closing) {
      return;
    }
    closing = true;
    socket.pingInterval = null;
    // WebSocket.done means the outbound sink is flushed, not that the peer's
    // close frame has arrived. Keep reading until onDone so the SDK can cancel
    // its close timer and release the connection through the full handshake.
    socket.close(WebSocketStatus.normalClosure).ignore();
  }

  socket.listen(
    (value) {
      if (inboundClosed) return;
      try {
        channel.local.sink.add(_decode(jsonDecode(value as String)));
      } catch (e, s) {
        channel.local.sink.addError(e, s);
        closeSocket();
      }
    },
    onDone: closeInbound,
    onError: (Object error, StackTrace stack) {
      if (!inboundClosed) channel.local.sink.addError(error, stack);
      closeInbound();
    },
  );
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
