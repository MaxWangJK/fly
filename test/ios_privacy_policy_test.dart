import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/features/account/presentation/ios_privacy_policy.dart';

import 'input_continuity_widget_test.dart' as ui;

void main() {
  testWidgets('iOS privacy policy is bundled and readable offline', (
    tester,
  ) async {
    await tester.pumpWidget(ui.app(const IosPrivacyPolicy()));
    await ui.settle(tester);
    expect(find.text('隐私政策'), findsOneWidget);
    final policy = tester.widget<SelectableText>(find.byType(SelectableText));
    expect(policy.data, contains('Fly iPhone 与 iPad 版隐私政策'));
    expect(policy.data, contains('Fly Privacy Policy for iPhone and iPad'));
    expect(find.text('查看在线版本'), findsNothing);
  });
}
