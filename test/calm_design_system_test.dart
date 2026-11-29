import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/l10n/fly_localizations.dart';
import 'package:fly/shared/design_system/app_theme.dart';
import 'package:fly/shared/design_system/design_tokens.dart';
import 'package:fly/shared/design_system/fly_color_scheme.dart';
import 'package:fly/shared/design_system/priority.dart';
import 'package:fly/shared/design_system/workspace_components.dart';
import 'package:fly/shared/domain/priority.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return ((x > y ? x : y) + .05) / ((x > y ? y : x) + .05);
}

void main() {
  for (final dark in [false, true]) {
    test('Calm text, button and selected pairs meet contrast dark=$dark', () {
      final theme = dark ? FlyTheme.dark() : FlyTheme.light();
      final c = theme.extension<FlyColorScheme>()!;
      for (final pair in [
        (c.textPrimary, c.surface),
        (c.navigationText, c.navigationSurface),
        (c.onJade, c.jade),
        (Colors.white, c.inkSurface),
        (c.textSecondary, c.surface),
        (c.textMuted, c.surface),
        (c.textPrimary, c.selected),
        (theme.colorScheme.onPrimary, c.accent),
        (c.warning, c.surface),
        (c.danger, c.surface),
      ]) {
        expect(contrast(pair.$1, pair.$2), greaterThanOrEqualTo(4.5));
      }
      expect(theme.textTheme.bodyMedium!.fontSize, 14);
      expect(
        c.canvas,
        dark ? const Color(0xFF151B18) : const Color(0xFFF5F5F0),
      );
    });
    testWidgets(
      'shared controls support narrow, scaled, reduced-motion English dark=$dark',
      (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        PriorityLevel selected = PriorityLevel.low;
        await tester.pumpWidget(
          MaterialApp(
            theme: dark ? FlyTheme.dark() : FlyTheme.light(),
            locale: const Locale('en'),
            supportedLocales: FlyLocalizations.supportedLocales,
            localizationsDelegates: const [
              FlyLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(1.5),
                  disableAnimations: true,
                ),
                child: Scaffold(
                  body: StatefulBuilder(
                    builder: (context, setState) => ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        FlyPageHeader(
                          title: 'Today and business workspace',
                          subtitle: 'Real work, clearly organized',
                          actions: [
                            TextButton(
                              onPressed: () {},
                              child: const Text('Create customer'),
                            ),
                          ],
                        ),
                        PrioritySelector(
                          value: selected,
                          onChanged: (v) => setState(() => selected = v),
                        ),
                        const FlyStatusChip(
                          label: 'Payment outstanding',
                          tone: FlyStatusTone.attention,
                          icon: Icons.schedule,
                        ),
                        const FlyMoneyText('USD 12,345,678.90'),
                        Builder(
                          builder: (context) {
                            expect(FlyMotion.duration(context), Duration.zero);
                            return const SizedBox();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('High'), findsOneWidget);
        expect(find.text('高'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('priority-high')));
        await tester.pump();
        expect(selected, PriorityLevel.high);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
