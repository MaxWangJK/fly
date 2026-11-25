import 'ai_types.dart';

/// Price snapshots belong to each request. Missing metrics/rates remain unknown.
double? priceAiUsage(AiUsage usage, Json price) {
  double? rate(String key) => (price[key] as num?)?.toDouble();
  final mode = price['mode'];
  if (mode == 'audio_second') {
    return usage.audioSeconds == null || rate('perSecond') == null
        ? null
        : usage.audioSeconds! * rate('perSecond')!;
  }
  if (mode == 'characters') {
    return usage.characters == null || rate('perMillionCharacters') == null
        ? null
        : usage.characters! * rate('perMillionCharacters')! / 1000000;
  }
  if (mode != 'tokens' ||
      usage.input == null ||
      usage.output == null ||
      rate('input') == null ||
      rate('output') == null) {
    return null;
  }
  if (usage.audioInputTokens != null || usage.audioOutputTokens != null) {
    // Audio token prices differ from text. Require explicit component rates.
    if ((usage.audioInputTokens ?? 0) > 0 && rate('audioInput') == null ||
        (usage.audioOutputTokens ?? 0) > 0 && rate('audioOutput') == null) {
      return null;
    }
  }
  final cached = usage.cached ?? 0;
  if (cached > 0 && rate('cached') == null) return null;
  final audioIn = usage.audioInputTokens ?? 0,
      audioOut = usage.audioOutputTokens ?? 0;
  if (cached + audioIn > usage.input! || audioOut > usage.output!) return null;
  return ((usage.input! - cached - audioIn) * rate('input')! +
          cached * (rate('cached') ?? 0) +
          (usage.output! - audioOut) * rate('output')! +
          audioIn * (rate('audioInput') ?? 0) +
          audioOut * (rate('audioOutput') ?? 0)) /
      1000000;
}

Json validateAiPrice(Json price) {
  if (price.isEmpty) return {};
  if (price.keys.any(
    (key) => !{
      'mode',
      'currency',
      'version',
      'effectiveAt',
      'input',
      'output',
      'cached',
      'audioInput',
      'audioOutput',
      'perSecond',
      'perMillionCharacters',
    }.contains(key),
  )) {
    throw const AiFailure('INVALID_PRICE');
  }
  if (!['tokens', 'audio_second', 'characters'].contains(price['mode']) ||
      !['USD', 'CNY'].contains(price['currency']) ||
      price['version'] is! String ||
      (price['version'] as String).isEmpty ||
      DateTime.tryParse(price['effectiveAt'] as String? ?? '') == null) {
    throw const AiFailure('INVALID_PRICE');
  }
  for (final name in [
    'input',
    'output',
    'cached',
    'audioInput',
    'audioOutput',
    'perSecond',
    'perMillionCharacters',
  ]) {
    final value = price[name];
    if (value != null &&
        (value is! num || !value.isFinite || value < 0 || value > 1000000)) {
      throw const AiFailure('INVALID_PRICE');
    }
  }
  return price;
}
