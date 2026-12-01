import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../ai/ai_types.dart';

const chatPlatforms = {
  'whatsapp',
  'messenger',
  'facebook',
  'facebook_business',
};

/// Omission retains the pre-6D WhatsApp identity and all existing record IDs.
String chatPlatform(Object? value) {
  final platform = value ?? 'whatsapp';
  if (platform is! String || !chatPlatforms.contains(platform)) {
    throw const AiFailure('CHAT_PLATFORM_UNSUPPORTED');
  }
  return platform;
}

/// One canonical key shared by bindings and derived-memory source validation.
/// The legacy WhatsApp byte representation is deliberately unchanged.
String chatBindingKey(Object? platform, String account, String conversation) =>
    'browser.chatBinding.v1.${sha256.convert(utf8.encode(jsonEncode([chatPlatform(platform), account, conversation])))}';
