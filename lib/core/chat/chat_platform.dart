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
