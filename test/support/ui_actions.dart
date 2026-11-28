import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';
import 'package:fly/features/files/presentation/file_name_label.dart';

/// Assert the full accessible filename even when the on-screen label elides.
Finder fileNameLabel(String name) => find.byWidgetPredicate(
  (widget) => widget is FileNameLabel && widget.name == name,
);

Future<void> revealMobileFile(WidgetTester tester, Finder file) async {
  if (file.evaluate().isEmpty) {
    final scrollable = find
        .descendant(
          of: find.byKey(const ValueKey('mobile-files-content')),
          matching: find.byType(Scrollable),
        )
        .first;
    // A view-mode switch retains position. Search lazily built rows from the
    // start rather than assuming the requested row is below the old offset.
    tester.state<ScrollableState>(scrollable).position.jumpTo(0);
    await tester.pump();
    await tester.scrollUntilVisible(file, 140, scrollable: scrollable);
  }
  await tester.ensureVisible(file);
  await tester.pump();
}

Future<void> openDesktopFile(WidgetTester tester, Finder file) async {
  await tester.tap(file);
  await tester.pump(const Duration(milliseconds: 50));
  await tester.tap(file);
}
