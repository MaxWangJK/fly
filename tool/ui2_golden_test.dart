// Controlled component goldens; actual full-app captures are in ui2_capture_test.
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/l10n/fly_localizations.dart';
import 'package:fly/shared/design_system/app_theme.dart';
import 'package:fly/shared/design_system/capsule_navigation.dart';
import 'package:fly/shared/design_system/mobile_record_row.dart';

void main() {
  for (final dark in [false, true]) {
    for (final scale in [1.0, 1.5]) {
      testWidgets(
        'Jade Ink controlled mobile rows and navigation dark=$dark text=$scale',
        (tester) async {
          debugDefaultTargetPlatformOverride = TargetPlatform.android;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          tester.view.physicalSize = const Size(390, 520);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.runAsync(() async {
            for (final entry in {
              'Roboto': 'D:/ProgramData/flutter/bin/cache/artifacts/material_fonts/roboto-regular.ttf',
              'MaterialIcons': 'D:/ProgramData/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
            }.entries) {
              await (FontLoader(entry.key)..addFont(
                    Future.value(
                      ByteData.sublistView(
                        await File(entry.value).readAsBytes(),
                      ),
                    ),
                  ))
                  .load();
            }
          });
          final boundary = GlobalKey();
          var selected = 0;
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
                    textScaler: TextScaler.linear(scale),
                    disableAnimations: true,
                  ),
                  child: RepaintBoundary(
                    key: boundary,
                    child: Scaffold(
                      body: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Customers',
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                            const SizedBox(height: 20),
                            FlyMobileRecordRow(
                              title: 'Atlas Materials',
                              subtitle: 'Portugal',
                              status: 'Returning customer',
                              metadata: 'Today',
                              onTap: () {},
                            ),
                            FlyMobileRecordRow(
                              title: 'Cedar Trading',
                              subtitle: 'Canada',
                              status: 'Developing',
                              metadata: 'Yesterday',
                              onTap: () {},
                            ),
                          ],
                        ),
                      ),
                      bottomNavigationBar: StatefulBuilder(
                        builder: (context, update) => FlyCapsuleNavigation(
                          labels: const [
                            'Customers',
                            'Orders',
                            'Tasks',
                            'Files',
                            'Me',
                          ],
                          icons: const [
                            Icons.people_outline,
                            Icons.receipt_long_outlined,
                            Icons.check_box_outlined,
                            Icons.folder_outlined,
                            Icons.person_outline,
                          ],
                          selectedIndex: selected,
                          onSelected: (i) => update(() => selected = i),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await expectLater(
            find.byKey(boundary),
            matchesGoldenFile(
              'goldens/ui2-mobile-${dark ? 'dark' : 'light'}-${scale == 1 ? 'normal' : 'large'}.png',
            ),
          );
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pumpAndSettle();
          debugDefaultTargetPlatformOverride = null;
        },
      );
    }
  }
}
