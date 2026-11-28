import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/l10n/fly_localizations.dart';
import 'package:fly/l10n/system_copy.dart';
import 'package:fly/features/ai/presentation/ai_client.dart';
import 'package:fly/features/ai/presentation/ai_memory_panel.dart';

void main() {
  test(
    'fixed system copy is translated without changing unknown business content',
    () {
      const zh = FlyLocalizations(Locale('zh'));
      const en = FlyLocalizations(Locale('en'));
      for (final label in memoryTypeLabels.values) {
        expect(
          RegExp(r'[\u4e00-\u9fff]').hasMatch(en.systemCopy(label)),
          isFalse,
        );
      }
      for (final label in ['偏好', '已确认', '来源有效', '选择客户', '新增人工记忆']) {
        expect(en.systemCopy(label), isNot(label));
      }
      expect(
        en.systemFormat('{type}：{name}', {
          'type': en.systemCopy('客户'),
          'name': '客户自己的公司名称 {date}',
        }),
        'Customers: 客户自己的公司名称 {date}',
      );
      expect(aiStatusLabel('succeeded', localize: en.systemCopy), 'Completed');
      expect(
        aiTaskLabel('customer_analysis', localize: en.systemCopy),
        'Customer analysis',
      );
      expect(
        aiUsageLabel({'input': 42}, localize: en.systemCopy),
        'Input tokens 42',
      );
      expect(
        en.systemCopy(aiError('INVALID_API_KEY')),
        'The API key is invalid, missing or deleted.',
      );
      expect(
        en.systemFormat('已排除：{name}', {'name': '客户自己的公司名称'}),
        'Excluded: 客户自己的公司名称',
      );
      expect(
        en.systemFormat('已排除：{name}', {'name': '{count}'}),
        'Excluded: {count}',
      );
      expect(flySystemEnglish.length, greaterThanOrEqualTo(524));
      for (final entry in flySystemEnglish.entries) {
        expect(zh.systemCopy(entry.key), entry.key);
        expect(en.systemCopy(entry.key), entry.value);
        expect(entry.value.trim(), isNotEmpty);
        expect(
          RegExp(r'[\u4e00-\u9fff]').hasMatch(entry.value),
          isFalse,
          reason: entry.key,
        );
      }
      for (final userText in [
        '客户自己的公司名称',
        '门/木门/安装视频',
        'My customer invoice.pdf',
        '客户备注：下周确认颜色',
      ]) {
        expect(en.systemCopy(userText), userText);
        expect(zh.systemCopy(userText), userText);
      }
    },
  );
}
