// Explicit visual evidence harness. Runs the actual app with an isolated DB.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
import 'package:fly/features/ai/presentation/ai_assistant.dart';
import 'package:fly/shared/design_system/fly_color_scheme.dart';
import 'package:fly/shared/dev/first_run_demo_seeder.dart';

void main() {
  const phase = String.fromEnvironment('FLY_UI_PHASE', defaultValue: 'after');
  for (final phone in [false, true]) {
    for (final dark in [false, true]) {
      testWidgets('actual app captures $phase phone=$phone dark=$dark', (
        tester,
      ) async {
        debugDefaultTargetPlatformOverride = phone
            ? TargetPlatform.android
            : TargetPlatform.windows;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = phone
            ? const Size(390, 844)
            : const Size(1440, 900);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.runAsync(() async {
          for (final entry in {
            'Roboto': r'D:\ProgramData\flutter\bin\cache\artifacts\material_fonts\roboto-regular.ttf',
            'Segoe UI': r'C:\Windows\Fonts\segoeui.ttf',
            'Microsoft YaHei UI': r'C:\Windows\Fonts\msyh.ttc',
            'MaterialIcons': r'D:\ProgramData\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf',
          }.entries) {
            final loader = FontLoader(entry.key)
              ..addFont(
                Future.value(
                  ByteData.sublistView(await File(entry.value).readAsBytes()),
                ),
              );
            await loader.load();
          }
        });
        final db = AppDatabase(NativeDatabase.memory());
        var dbClosed = false;
        addTearDown(() async {
          if (!dbClosed) {
            await db.close();
          }
        });
        await tester.runAsync(() async {
          await db.ensureBuiltInData();
          await FirstRunDemoSeeder(
            database: db,
            tasks: DriftTaskRepository(db),
            customers: DriftCustomerRepository(db),
            orders: DriftOrderRepository(db),
          ).seedIfEligible();
          final nav = NavigationSettingsController(db);
          await nav.ready;
          await nav.update(const NavigationSettings(dashboardVisible: true));
          nav.dispose();
        });
        final boundary = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              databaseProvider.overrideWithValue(db),
              flyPaletteProvider.overrideWith((ref) => FlyPaletteId.flyDefault),
              themeModeProvider.overrideWith(
                (ref) => dark ? ThemeMode.dark : ThemeMode.light,
              ),
            ],
            child: RepaintBoundary(key: boundary, child: const FlyApp()),
          ),
        );
        Future<void> settle() async {
          for (var i = 0; i < 20; i++) {
            await tester.pump(const Duration(milliseconds: 80));
          }
        }

        await settle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(FlyApp)),
        );
        final router = container.read(appRouterProvider);
        final customer = await tester.runAsync(
          () => (db.select(db.customers)..limit(1)).getSingle(),
        );
        final order = await tester.runAsync(
          () => (db.select(db.orders)..limit(1)).getSingle(),
        );
        final task = await tester.runAsync(
          () => (db.select(db.tasks)..limit(1)).getSingle(),
        );
        final folder =
            'docs/ui/screenshots/$phase/${phone ? 'phone' : 'desktop'}-${dark ? 'dark' : 'light'}';
        Future<void> capture(String name) async {
          await settle();
          await tester.runAsync(() async {
            final render =
                boundary.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await render.toImage(pixelRatio: 1);
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            image.dispose();
            final file = File('$folder/$name.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
          });
          expect(tester.takeException(), isNull, reason: name);
        }

        for (final entry in {
          'dashboard': '/dashboard',
          'customers': '/customers/all',
          'orders': '/orders/all',
          'tasks': '/tasks/today',
          'calendar': '/calendar',
          'matrix': '/matrix',
          'files': '/files',
          'review': '/tasks/review',
          'me': '/me',
        }.entries) {
          router.go(entry.value);
          await capture(entry.key);
        }
        router.go('/customers/all');
        await settle();
        container.read(selectedCustomerIdProvider.notifier).state =
            customer!.id;
        if (phone) {
          unawaited(
            showCustomerDetailSheet(
              tester.element(find.byType(AppShell)),
              customer.id,
            ),
          );
        }
        await capture('customer-detail');
        container.read(customerDetailExtensionProvider.notifier).state =
            DetailExtensionType.followUps;
        await capture('customer-timeline');
        if (phone) {
          await tester.tap(find.byKey(const ValueKey('workspace-sheet-close')));
          await settle();
        }
        router.go('/orders/all');
        await settle();
        container.read(selectedOrderIdProvider.notifier).state = order!.id;
        if (phone) {
          unawaited(
            showOrderDetailSheet(
              tester.element(find.byType(AppShell)),
              order.id,
            ),
          );
        }
        await capture('order-detail');
        container.read(orderExtensionProvider.notifier).state =
            OrderExtensionType.financial;
        await capture('financial-ledger');
        if (phone) {
          await tester.tap(find.byKey(const ValueKey('workspace-sheet-close')));
          await settle();
        }
        router.go('/tasks/today');
        await settle();
        container.read(selectedTaskIdProvider.notifier).state = task!.id;
        if (phone) {
          unawaited(
            showTaskDetailSheet(tester.element(find.byType(AppShell)), task.id),
          );
        }
        await capture('task-detail');
        if (phone) {
          await tester.tap(find.byKey(const ValueKey('workspace-sheet-close')));
          await settle();
        }
        unawaited(
          showDialog<void>(
            context: tester.element(find.byType(AppShell)),
            builder: (_) => const SettingsCenter(),
          ),
        );
        await capture('settings');
        // Close the real settings route before opening the existing assistant.
        router.routerDelegate.navigatorKey.currentState!.pop();
        await settle();
        unawaited(showAiAssistant(tester.element(find.byType(AppShell))));
        await capture('ai-assistant-service-unavailable');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.pump(Duration.zero);
        await tester.runAsync(db.close);
        dbClosed = true;
        await tester.pump(Duration.zero);
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }
}
