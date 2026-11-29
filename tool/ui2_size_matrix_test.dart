// Explicit, slower visual/layout regression matrix; uses only an isolated DB.
import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/app/app.dart';
import 'package:fly/app/settings/navigation_settings.dart';
import 'package:fly/app/settings/settings_center.dart';
import 'package:fly/app/shell/app_shell.dart';
import 'package:fly/app/shell/mobile_details.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/features/customers/data/drift_customer_repository.dart';
import 'package:fly/features/customers/presentation/customer_providers.dart';
import 'package:fly/features/orders/data/drift_order_repository.dart';
import 'package:fly/features/orders/presentation/order_providers.dart';
import 'package:fly/features/tasks/data/drift_task_repository.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';
import 'package:fly/shared/dev/first_run_demo_seeder.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 7; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump(const Duration(milliseconds: 90));
  }
}

void main() {
  var fontsLoaded = false;
  final profiles = <(Size, bool)>[
    for (final size in [
      const Size(2560, 1440),
      const Size(1920, 1080),
      const Size(1440, 900),
      const Size(1366, 768),
      const Size(1280, 720),
      const Size(1024, 768),
      const Size(900, 600),
    ])
      (size, false),
    for (final size in [
      const Size(320, 720),
      const Size(360, 800),
      const Size(390, 844),
      const Size(430, 932),
      const Size(844, 390),
    ])
      (size, true),
  ];
  for (final profile in profiles) {
    for (final variant in [
      ('zh', 1.0, false),
      ('en', 1.25, true),
      ('en', 1.5, false),
      ('zh', 1.5, true),
    ]) {
      testWidgets(
        'layout ${profile.$1} phone=${profile.$2} ${variant.$1} text=${variant.$2} dark=${variant.$3}',
        (tester) async {
          final db = AppDatabase(NativeDatabase.memory());
          ProviderContainer? scope;
          debugDefaultTargetPlatformOverride = profile.$2
              ? TargetPlatform.android
              : TargetPlatform.windows;
          final dpr = profile.$2 ? (variant.$2 >= 1.5 ? 3.0 : 2.0) : variant.$2;
          tester.view.physicalSize = profile.$1 * dpr;
          tester.view.devicePixelRatio = dpr;
          tester.platformDispatcher.textScaleFactorTestValue = variant.$2;
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          try {
            await tester.runAsync(() async {
              if (!fontsLoaded) {
                for (final font in {
                  'Ahem': 'C:/Windows/Fonts/msyh.ttc',
                  'Microsoft YaHei UI': 'C:/Windows/Fonts/msyh.ttc',
                  'Roboto': 'D:/ProgramData/flutter/bin/cache/artifacts/material_fonts/roboto-regular.ttf',
                  'MaterialIcons': 'D:/ProgramData/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
                }.entries) {
                  await (FontLoader(font.key)..addFont(
                        Future.value(
                          ByteData.sublistView(
                            await File(font.value).readAsBytes(),
                          ),
                        ),
                      ))
                      .load();
                }
                fontsLoaded = true;
              }
              await db.ensureBuiltInData();
              await FirstRunDemoSeeder(
                database: db,
                tasks: DriftTaskRepository(db),
                customers: DriftCustomerRepository(db),
                orders: DriftOrderRepository(db),
              ).seedIfEligible();
              final nav = NavigationSettingsController(db);
              await nav.ready;
              await nav.update(
                const NavigationSettings(dashboardVisible: true),
              );
              nav.dispose();
            });
            scope = ProviderContainer(
              overrides: [
                databaseProvider.overrideWithValue(db),
                localeProvider.overrideWith((ref) => Locale(variant.$1)),
                themeModeProvider.overrideWith(
                  (ref) => variant.$3 ? ThemeMode.dark : ThemeMode.light,
                ),
              ],
            );
            await tester.pumpWidget(
              UncontrolledProviderScope(
                container: scope,
                child: const FlyApp(),
              ),
            );
            await _settle(tester);
            final router = scope.read(appRouterProvider);
            final ids = (await tester.runAsync(
              () async => (
                (await db.select(db.customers).get()).first.id,
                (await db.select(db.orders).get()).first.id,
                (await db.select(db.tasks).get()).first.id,
              ),
            ))!;
            scope.read(selectedCustomerIdProvider.notifier).state = ids.$1;
            scope.read(selectedOrderIdProvider.notifier).state = ids.$2;
            scope.read(selectedTaskIdProvider.notifier).state = ids.$3;
            for (final route in [
              '/dashboard',
              '/customers/all',
              '/orders/all',
              '/tasks/today',
              '/calendar',
              '/matrix',
              '/files',
              '/tasks/review',
              '/me',
            ]) {
              router.go(route);
              await _settle(tester);
              expect(tester.takeException(), isNull, reason: route);
            }
            router.go('/customers/all');
            await _settle(tester);
            unawaited(
              showCustomerDetailSheet(
                tester.element(find.byType(AppShell)),
                ids.$1,
              ),
            );
            await _settle(tester);
            expect(tester.takeException(), isNull, reason: 'customer sheet');
            router.routerDelegate.navigatorKey.currentState!.pop();
            await _settle(tester);
            unawaited(
              showOrderDetailSheet(
                tester.element(find.byType(AppShell)),
                ids.$2,
              ),
            );
            await _settle(tester);
            scope.read(orderExtensionProvider.notifier).state =
                OrderExtensionType.financial;
            await _settle(tester);
            expect(tester.takeException(), isNull, reason: 'financial sheet');
            router.routerDelegate.navigatorKey.currentState!.pop();
            await _settle(tester);
            unawaited(
              showTaskDetailSheet(
                tester.element(find.byType(AppShell)),
                ids.$3,
              ),
            );
            await _settle(tester);
            expect(tester.takeException(), isNull, reason: 'task sheet');
            router.routerDelegate.navigatorKey.currentState!.pop();
            await _settle(tester);
            unawaited(
              showDialog<void>(
                context: tester.element(find.byType(AppShell)),
                builder: (_) => const SettingsCenter(),
              ),
            );
            await _settle(tester);
            expect(tester.takeException(), isNull, reason: 'settings');
          } finally {
            await tester.pumpWidget(const SizedBox.shrink());
            scope?.dispose();
            await tester.pump();
            await tester.pump(Duration.zero);
            await tester.runAsync(db.close);
            await tester.pump(Duration.zero);
            debugDefaultTargetPlatformOverride = null;
            tester.view.resetPhysicalSize();
            tester.view.resetDevicePixelRatio();
            tester.platformDispatcher.clearTextScaleFactorTestValue();
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
          }
        },
      );
    }
  }
}
