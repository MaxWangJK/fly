import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/app/settings/workspace_preferences.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';
import 'package:fly/l10n/fly_localizations.dart';
import 'package:fly/shared/design_system/adaptive_workspace.dart';
import 'package:fly/shared/design_system/app_theme.dart';
import 'package:fly/shared/design_system/resizable_pane.dart';

void main() {
  testWidgets(
    'adaptive panes use available space, preserve ratio, reset and close/full/reopen',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1600, 900);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = AppDatabase(NativeDatabase.memory());
      await tester.runAsync(() => db.ensureBuiltInData());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(
            theme: FlyTheme.light(),
            locale: const Locale('en'),
            localizationsDelegates: const [
              FlyLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: FlyLocalizations.supportedLocales,
            home: const Scaffold(
              body: FlyAdaptiveWorkspace(
                module: 'customers',
                recordId: 'a',
                list: Center(child: Text('List A')),
                detail: Center(child: Text('Record A')),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final initial = tester.getSize(find.byType(FlyResizablePane)).width;
      expect(initial, greaterThan(800));
      await tester.drag(
        find.byKey(const ValueKey('resize-list-handle')),
        const Offset(80, 0),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(FlyResizablePane)).width,
        greaterThan(initial),
      );
      tester.view.physicalSize = const Size(960, 768);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(FlyResizablePane)).width,
        lessThanOrEqualTo(580),
      );
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = const Size(1600, 900);
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(FlyResizablePane)).width,
        greaterThan(initial),
      );
      await tester.tap(find.byKey(const ValueKey('resize-list-handle')));
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(find.byKey(const ValueKey('resize-list-handle')));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(FlyResizablePane)).width,
        closeTo(initial, 1),
      );
      await tester.tap(find.byKey(const ValueKey('workspace-detail-full')));
      await tester.pumpAndSettle();
      expect(find.text('List A'), findsNothing);
      expect(find.text('Record A'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('workspace-detail-full')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('workspace-detail-close')));
      await tester.pumpAndSettle();
      expect(find.text('Record A'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('workspace-detail-reopen')));
      await tester.pumpAndSettle();
      expect(find.text('Record A'), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(FlyAdaptiveWorkspace)),
      );
      final restored = WorkspacePreferences(db);
      await tester.runAsync(() => restored.ready);
      expect(restored.ratio('customers'), closeTo(.55, .001));
      expect(container.read(workspacePreferencesProvider).ratio('orders'), .55);
      restored.dispose();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.runAsync(() => db.close());
    },
  );
}
