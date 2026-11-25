import '../ai_types.dart';

/// A review aid, never proof of semantic accuracy or a substitute for approval.
List<Json> checkBusinessFacts(
  String input,
  String output,
  String language, {
  bool translation = false,
}) {
  final issues = <Json>[];
  void warn(String code, String text) =>
      issues.add({'code': code, 'message': text});
  String normalized(String text) {
    var s = text.toLowerCase().replaceAll(
      RegExp(r'(?<=\d),(?=\d{3}(?:\D|$))'),
      '',
    );
    const cn = {
      '零': 0,
      '一': 1,
      '二': 2,
      '两': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
      '七': 7,
      '八': 8,
      '九': 9,
    };
    s = s.replaceAllMapped(RegExp('[零一二两三四五六七八九十百千]+'), (m) {
      var total = 0, digit = 0;
      for (final rune in m[0]!.split('')) {
        final unit = {'十': 10, '百': 100, '千': 1000}[rune];
        if (unit != null) {
          total += (digit == 0 ? 1 : digit) * unit;
          digit = 0;
        } else {
          digit = cn[rune] ?? 0;
        }
      }
      return '${total + digit}';
    });
    s = s
        .replaceAll('美元', 'usd')
        .replaceAll(r'$', 'usd')
        .replaceAll('欧元', 'eur')
        .replaceAll('€', 'eur')
        .replaceAll('百分之', '%');
    s = s.replaceAllMapped(
      RegExp(r'(\d+(?:\.\d+)?)\s*(厘米|cm)'),
      (m) => '${double.parse(m[1]!) / 100}m',
    );
    s = s.replaceAll('米', 'm').replaceAll('公斤', 'kg');
    return s;
  }

  Set<String> numbers(String s) => RegExp(r'\d+(?:\.\d+)?')
      .allMatches(s)
      .map((m) => num.parse(m[0]!).toString().replaceFirst(RegExp(r'\.0$'), ''))
      .toSet();
  final source = normalized(input), target = normalized(output);
  final before = numbers(source), after = numbers(target);
  if (translation &&
      (before.difference(after).isNotEmpty ||
          after.difference(before).isNotEmpty)) {
    warn('NUMBERS_CHANGED', '数字、日期或数量可能变化，请对照原文核对；等价表达也可能触发提醒。');
  }
  for (final currency in ['usd', 'eur', 'gbp', 'cny', 'jpy']) {
    if (translation && source.contains(currency) != target.contains(currency)) {
      warn('CURRENCY_CHANGED', '币种表达可能变化，请核对。');
      break;
    }
  }
  if (RegExp(
        r'\b(payment (?:has been |was )?received|already paid|guarantee|guaranteed|we (?:will|can) deliver|we accept|confirmed order)\b',
        caseSensitive: false,
      ).hasMatch(output) ||
      RegExp('已付款|已到账|保证|保证交货|已成交|接受账期').hasMatch(output)) {
    warn('COMMERCIAL_COMMITMENT', '含付款状态、成交或承诺措辞，请确认真实依据及公司政策。');
  }
  if (RegExp(
    r'\b(?:S\d+|memory[_-][a-z0-9_-]+)\b|[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9-]{22}',
    caseSensitive: false,
  ).hasMatch(output)) {
    warn('INTERNAL_REFERENCE', '回复可能包含内部来源或记忆标识，请移除后再复制。');
  }
  final chinese = RegExp(r'[\u4e00-\u9fff]').allMatches(output).length;
  if (['english', 'en', '英语', '英文'].contains(language.toLowerCase()) &&
      chinese > 2) {
    warn('TARGET_LANGUAGE', '要求英文，但草稿中包含中文，请核对目标语言。');
  }
  if (['spanish', 'es', '西班牙语'].contains(language.toLowerCase()) &&
      output.length > 30 &&
      !RegExp(
        r'[ñáéíóúü¿¡]|\b(el|la|los|las|usted|su|para|gracias|podría|hola|estimado)\b',
        caseSensitive: false,
      ).hasMatch(output)) {
    warn('TARGET_LANGUAGE', '未识别到明显西班牙语特征，请人工核对；短文本和术语可能误报。');
  }
  return issues;
}
