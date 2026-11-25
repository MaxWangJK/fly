import 'dart:convert';
import 'dart:typed_data';

import 'ai_types.dart';

/// Duration from actual PCM WAV chunks / MPEG layer III frames, not file names.
double audioDuration(AiAttachment file) {
  final b = file.bytes;
  if (file.mime == 'audio/wav') {
    final data = ByteData.sublistView(b);
    var at = 12, rate = 0, size = 0;
    while (at + 8 <= b.length) {
      final tag = ascii.decode(b.sublist(at, at + 4), allowInvalid: true);
      final length = data.getUint32(at + 4, Endian.little);
      if (at + 8 + length > b.length) {
        throw const AiFailure('UNSUPPORTED_FILE_TYPE');
      }
      if (tag == 'fmt ' && length >= 16) {
        final format = data.getUint16(at + 8, Endian.little);
        if (format != 1 && format != 3) {
          throw const AiFailure('UNSUPPORTED_FILE_TYPE');
        }
        rate = data.getUint32(at + 16, Endian.little);
      }
      if (tag == 'data') size += length;
      at += 8 + length + (length % 2);
    }
    if (rate <= 0 || size <= 0) throw const AiFailure('UNSUPPORTED_FILE_TYPE');
    return size / rate;
  }
  if (file.mime == 'audio/mpeg') {
    var at = 0;
    if (b.length >= 10 &&
        ascii.decode(b.sublist(0, 3), allowInvalid: true) == 'ID3') {
      at =
          10 +
          ((b[6] & 127) << 21) +
          ((b[7] & 127) << 14) +
          ((b[8] & 127) << 7) +
          (b[9] & 127);
      if (b[5] & 16 != 0) at += 10;
    }
    var seconds = 0.0, frames = 0;
    while (at + 4 <= b.length) {
      if (at + 128 == b.length &&
          ascii.decode(b.sublist(at, at + 3), allowInvalid: true) == 'TAG') {
        break;
      }
      if (b[at] != 255 || b[at + 1] & 224 != 224) {
        throw const AiFailure('UNSUPPORTED_FILE_TYPE');
      }
      final version = (b[at + 1] >> 3) & 3, layer = (b[at + 1] >> 1) & 3;
      final index = b[at + 2] >> 4,
          frequency = (b[at + 2] >> 2) & 3,
          padding = (b[at + 2] >> 1) & 1;
      if (version == 1 ||
          layer != 1 ||
          index == 0 ||
          index == 15 ||
          frequency == 3) {
        throw const AiFailure('UNSUPPORTED_FILE_TYPE');
      }
      final bitrates = version == 3
          ? [0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320]
          : [0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160];
      final rate =
          [44100, 48000, 32000][frequency] /
          (version == 3
              ? 1
              : version == 2
              ? 2
              : 4);
      final length =
          ((version == 3 ? 144 : 72) * bitrates[index] * 1000 / rate).floor() +
          padding;
      if (length < 4 || at + length > b.length) {
        throw const AiFailure('UNSUPPORTED_FILE_TYPE');
      }
      seconds += (version == 3 ? 1152 : 576) / rate;
      frames++;
      at += length;
    }
    if (frames == 0) throw const AiFailure('UNSUPPORTED_FILE_TYPE');
    return seconds;
  }
  throw const AiFailure('UNSUPPORTED_FILE_TYPE');
}
