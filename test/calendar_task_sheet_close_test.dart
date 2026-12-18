import 'package:fly/app/shell/mobile_details.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';
import 'package:fly/l10n/fly_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final nested in [false, true]) {
    testWidgets('closing task sheet keeps calendar route (nested: $nested)', (
      tester,
    ) async {
      final calendar = Scaffold(
        body: Builder(
          builder: (context) => Column(
            children: [
              const Text('Calendar remains available'),
              TextButton(
                onPressed: () => showTaskDetailSheet(context, 'test-task'),
                child: const Text('Open task'),
              ),
            ],
          ),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            taskProvider('test-task').overrideWith((ref) => Stream.value(null)),
          ],
          child: MaterialApp(
            locale: const Locale('zh', 'CN'),
            supportedLocales: FlyLocalizations.supportedLocales,
            localizationsDelegates: const [
              FlyLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: nested
                ? Navigator(
                    onGenerateRoute: (_) =>
                        MaterialPageRoute<void>(builder: (_) => calendar),
                  )
                : calendar,
          ),
        ),
      );
      await tester.tap(find.text('Open task'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('workspace-sheet-close')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('workspace-sheet-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('workspace-sheet-close')), findsNothing);
      expect(find.text('Calendar remains available'), findsOneWidget);
      await tester.tap(find.text('Open task'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('workspace-sheet-close')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
