import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'credential_vault.dart';

final class ServiceIdentity {
  ServiceIdentity(this.business, this.desktop);
  final String business;
  final String desktop;
  static String key(String canonicalRoot) =>
      'Fly.Service.v1.${sha256.convert(utf8.encode(Platform.isWindows ? canonicalRoot.toLowerCase() : canonicalRoot))}';
  static ServiceIdentity loadOrCreate(String root, CredentialVault vault) {
    final stored = vault.read(key(root));
    if (stored != null) {
      final value = jsonDecode(stored) as Map;
      return ServiceIdentity(
        value['business'] as String,
        value['desktop'] as String,
      );
    }
    String token() =>
        base64UrlEncode(List.generate(32, (_) => Random.secure().nextInt(256)));
    final identity = ServiceIdentity(token(), token());
    vault.write(
      key(root),
      jsonEncode({'business': identity.business, 'desktop': identity.desktop}),
    );
    return identity;
  }

  static bool matches(String? value, String token) {
    final expected = 'Bearer $token';
    if (value == null || value.length != expected.length) return false;
    var difference = 0;
    for (var i = 0; i < expected.length; i++) {
      difference |= value.codeUnitAt(i) ^ expected.codeUnitAt(i);
    }
    return difference == 0;
  }
}
