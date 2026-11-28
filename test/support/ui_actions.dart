import 'package:flutter_test/flutter_test.dart';

Future<void> openDesktopFile(WidgetTester tester, Finder file) async {
  await tester.tap(file);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tap(file);
}
