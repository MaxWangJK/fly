import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../local_service/credential_vault.dart';
import 'ai_types.dart';
import 'model_registry.dart';

class AiCredentialManager {
  AiCredentialManager(this.vault, this.root);
  final CredentialVault vault;
  final String root;
  String reference(AiProviderConfig config) =>
      'Fly.AI.${sha256.convert(utf8.encode('$root|${config.id}|${validateAiBase(config.baseUrl)}'))}';
  bool exists(AiProviderConfig config) => vault.read(reference(config)) != null;
  String obtain(AiProviderConfig config) {
    final key = vault.read(reference(config));
    if (key == null || key.isEmpty) throw const AiFailure('INVALID_API_KEY');
    return key;
  }

  void set(AiProviderConfig config, String key) {
    if (key.isEmpty ||
        key.length > 2048 ||
        !RegExp(r'^[\x21-\x7e]+$').hasMatch(key) ||
        key.contains(RegExp(r'[\r\n\x00]'))) {
      throw const AiFailure('INVALID_API_KEY');
    }
    vault.write(reference(config), key);
  }

  void delete(AiProviderConfig config) => vault.delete(reference(config));
}
