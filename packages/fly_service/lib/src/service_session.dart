import 'dart:convert';
import 'dart:math';

/// An ephemeral capability for health.read only. Never persist or log the token.
final class ServiceSession {
  ServiceSession({
    required String token,
    required this.expiresAt,
    DateTime Function()? clock,
  }) : _token = _decode(token),
       _clock = clock ?? DateTime.now {
    final remaining = expiresAt.difference(_clock().toUtc());
    if (!expiresAt.isUtc ||
        remaining <= Duration.zero ||
        remaining > maximumLifetime) {
      throw const FormatException('Invalid service session');
    }
  }

  static const maximumLifetime = Duration(minutes: 10);
  final List<int> _token;
  final DateTime expiresAt;
  final DateTime Function() _clock;
  bool _revoked = false;

  static String generateToken() {
    final random = Random.secure();
    return base64Url
        .encode(List<int>.generate(32, (_) => random.nextInt(256)))
        .replaceAll('=', '');
  }

  static List<int> _decode(String token) {
    if (!RegExp(r'^[A-Za-z0-9_-]{43}$').hasMatch(token)) {
      throw const FormatException('Invalid service session');
    }
    final bytes = base64Url.decode(base64Url.normalize(token));
    if (bytes.length != 32 ||
        base64Url.encode(bytes).replaceAll('=', '') != token) {
      throw const FormatException('Invalid service session');
    }
    return bytes;
  }

  bool get active => !_revoked && _clock().toUtc().isBefore(expiresAt);
  Duration get remaining => expiresAt.difference(_clock().toUtc());

  bool authenticates(String? authorization) {
    if (!active ||
        authorization == null ||
        !authorization.startsWith('Bearer ')) {
      return false;
    }
    List<int> supplied;
    try {
      supplied = _decode(authorization.substring(7));
    } on FormatException {
      return false;
    }
    var difference = 0;
    for (var i = 0; i < _token.length; i++) {
      difference |= _token[i] ^ supplied[i];
    }
    return difference == 0;
  }

  void revoke() {
    _revoked = true;
    _token.fillRange(0, _token.length, 0);
  }
}
