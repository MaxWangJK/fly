import 'package:fly/features/customers/presentation/customer_create_dialog.dart';
import 'package:fly/features/orders/presentation/order_create_dialog.dart';
import 'package:flutter/gestures.dart';
import 'package:fly/app/shell/desktop_window_frame.dart';
import 'package:fly/features/files/data/thumbnail_cache.dart';
import 'package:crypto/crypto.dart';
import 'package:fly/core/storage/data_root_providers.dart';
import 'package:fly/features/files/data/managed_file_repository.dart';
import 'package:fly/features/files/data/managed_file_storage.dart';
import 'package:fly/shared/data/workspace_folder_repository.dart';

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
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/features/ai/presentation/ai_client.dart';
import 'package:fly/features/ai/presentation/ai_memory_panel.dart';
import 'package:fly/shared/search/quick_capture.dart';
import 'package:fly/shared/design_system/fly_color_scheme.dart';
import 'package:fly/shared/dev/first_run_demo_seeder.dart';

// Presentation-only source fixture. It cannot start requests or mutate memory.
class _MemoryCaptureClient implements AiClient {
  @override
  Never get service => throw UnsupportedError('capture source only');
  @override
  Future<Json> call(String method, String path, {Json? body}) async {
    if (!((method == 'GET' &&
            {'configuration', 'memory/configuration'}.contains(path)) ||
        (method == 'POST' && path == 'memory/list'))) {
      throw StateError('capture_must_not_write');
    }
    return switch (path) {
      'configuration' => {'providers': <Json>[], 'models': <Json>[]},
      'memory/configuration' => {
        'identity': {
          'user': 'synthetic-user',
          'workspace': 'synthetic-workspace',
        },
        'enabled': true,
      },
      'memory/list' => {
        'total': 1,
        'items': <Json>[
          {
            'id': 'synthetic-memory',
            'type': 'user',
            'subject_type': 'user',
            'subject_id': 'synthetic-user',
            'semantic_key': 'communication.style',
            'title': '沟通偏好 · 合成示例',
            'content': '先确认产品规格，再整理清晰、简短的商务回复。',
            'knowledge_type': 'preference',
            'confirmation': 'confirmed',
            'freshness': 'current',
            'lifecycle': 'active',
            'version': 1,
            'locked': 0,
            'pinned': 0,
            'permissions': ['memory'],
          },
        ],
      },
      _ => throw StateError('unexpected_capture_read'),
    };
  }
}

void main() {
  const phase = String.fromEnvironment(
    'FLY_UI_PHASE',
    defaultValue: 'ui2-after',
  );
  const language = String.fromEnvironment(
    'FLY_UI_LANGUAGE',
    defaultValue: 'zh',
  );
  final textScale = double.parse(
    const String.fromEnvironment('FLY_UI_TEXT_SCALE', defaultValue: '1'),
  );
  const samplesOnly = bool.fromEnvironment('FLY_UI_SAMPLES');
  const v3 = bool.fromEnvironment('FLY_UI_V3');
  const width = int.fromEnvironment('FLY_UI_WIDTH');
  const height = int.fromEnvironment('FLY_UI_HEIGHT');
  const device = String.fromEnvironment('FLY_UI_DEVICE');
  for (final value in [width, height]) {
    assert(value >= 0);
  }
  for (final phone in [false, true]) {
    if (device == (phone ? 'desktop' : 'phone')) continue;
    for (final dark in [false, true]) {
      testWidgets('actual app captures $phase phone=$phone dark=$dark', (
        tester,
      ) async {
        // Golden-test shadow suppression paints black physical-layer edges.
        // Capture the production shadow instead, then restore test defaults.
        final previousShadows = debugDisableShadows;
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = previousShadows);
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          DesktopWindowFrame.channel,
          (call) async => call.method == 'enable' ? true : null,
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            DesktopWindowFrame.channel,
            null,
          ),
        );
        debugDefaultTargetPlatformOverride = phone
            ? TargetPlatform.android
            : TargetPlatform.windows;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = width > 0 && height > 0
            ? Size(width.toDouble(), height.toDouble())
            : phone
            ? const Size(390, 844)
            : const Size(1440, 900);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.runAsync(() async {
          const materialFonts = String.fromEnvironment('FLY_UI_MATERIAL_FONTS');
          for (final entry
              in (Platform.isMacOS
                      ? {
                          'Ahem': '/Library/Fonts/Arial Unicode.ttf',
                          'SF Pro Text': '/Library/Fonts/Arial Unicode.ttf',
                          'Roboto': '/Library/Fonts/Arial Unicode.ttf',
                          'Segoe UI': '/Library/Fonts/Arial Unicode.ttf',
                          'Segoe UI Variable':
                              '/Library/Fonts/Arial Unicode.ttf',
                          '.SF Pro Text': '/Library/Fonts/Arial Unicode.ttf',
                          '.SF UI Text': '/Library/Fonts/Arial Unicode.ttf',
                          '.AppleSystemUIFont':
                              '/Library/Fonts/Arial Unicode.ttf',
                          'MaterialIcons':
                              '$materialFonts/MaterialIcons-Regular.otf',
                        }
                      : {
                          'Ahem': r'C:\Windows\Fonts\msyh.ttc',
                          'Noto Sans SC': r'C:\Windows\Fonts\msyh.ttc',
                          'SF Pro Text': r'C:\Windows\Fonts\msyh.ttc',
                          'Roboto': r'D:\ProgramData\flutter\bin\cache\artifacts\material_fonts\roboto-regular.ttf',
                          'Segoe UI': r'C:\Windows\Fonts\segoeui.ttf',
                          'Microsoft YaHei UI': r'C:\Windows\Fonts\msyh.ttc',
                          'MaterialIcons': r'D:\ProgramData\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf',
                        })
                  .entries) {
            final loader = FontLoader(entry.key)
              ..addFont(
                Future.value(
                  ByteData.sublistView(await File(entry.value).readAsBytes()),
                ),
              );
            await loader.load();
          }
        });
        final fixtureRoot = await tester.runAsync(
          () => Directory.systemTemp.createTemp('fly-ui2-capture-'),
        );
        Future<void> disposeFixture() async {
          final fixture = fixtureRoot!;
          final prefix =
              Directory.systemTemp.absolute.path + Platform.pathSeparator;
          if (!fixture.absolute.path.startsWith(prefix) ||
              !fixture.path.contains('fly-ui2-capture-')) {
            throw StateError('unsafe fixture cleanup');
          }
          if (await fixture.exists()) await fixture.delete(recursive: true);
        }

        final thumbnails = <File>[];
        final db = AppDatabase(NativeDatabase.memory());
        var dbClosed = false;
        addTearDown(() async {
          if (!dbClosed) {
            await db.close();
          }
          await disposeFixture();
        });
        await tester.runAsync(() async {
          await db.ensureBuiltInData();
          await FirstRunDemoSeeder(
            database: db,
            tasks: DriftTaskRepository(db),
            customers: DriftCustomerRepository(db),
            orders: DriftOrderRepository(db),
          ).seedIfEligible();
          final folders = WorkspaceFolderRepository(
            db,
            WorkspaceFolderKind.files,
          );
          for (final name in [
            'Product library',
            'Samples',
            'Order documents',
          ]) {
            await folders.create(name);
          }
          final files = ManagedFileRepository(db);
          for (var n = 0; n < 3; n++) {
            final recorder = ui.PictureRecorder();
            final canvas = Canvas(recorder);
            canvas.drawRect(
              const Rect.fromLTWH(0, 0, 360, 240),
              Paint()..color = const Color(0xFFF0EEE6),
            );
            for (var x = 0; x < 9; x++) {
              canvas.drawRRect(
                RRect.fromRectAndRadius(
                  Rect.fromLTWH(45 + x * 30, 22, 24, 196),
                  const Radius.circular(3),
                ),
                Paint()
                  ..color = [
                    const Color(0xFFB7C5B8),
                    const Color(0xFFC9B79F),
                    const Color(0xFFB7C4CF),
                  ][n],
              );
            }
            final picture = recorder.endRecording();
            final img = await picture.toImage(360, 240);
            picture.dispose();
            final bytes = (await img.toByteData(
              format: ui.ImageByteFormat.png,
            ))!.buffer.asUint8List();
            img.dispose();
            final name = 'Material sample ${n + 1}.png';
            final file = File('${fixtureRoot!.path}/files/$name');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes);
            await files.commit(
              ImportedFile(
                id: 'capture-file-$n',
                relativePath: 'files/$name',
                name: name,
                size: bytes.length,
                sha256: sha256.convert(bytes).toString(),
              ),
            );
          }
          final document = File(
            '${fixtureRoot!.path}/files/Quotation specification.pdf',
          );
          final documentBytes = '%PDF-1.4\n% Synthetic UI metadata fixture; not opened in this capture.\n%%EOF'
              .codeUnits;
          await document.writeAsBytes(documentBytes);
          await files.commit(
            ImportedFile(
              id: 'capture-document',
              relativePath: 'files/Quotation specification.pdf',
              name: 'Quotation specification.pdf',
              size: documentBytes.length,
              sha256: sha256.convert(documentBytes).toString(),
            ),
          );
          final cache = ThumbnailCache(ManagedFileStorage(fixtureRoot.path));
          for (var n = 0; n < 3; n++) {
            final thumbnail = await cache.get(
              (await files.find('capture-file-$n'))!,
            );
            expect(
              thumbnail,
              isNotNull,
              reason: 'real synthetic PNG must decode',
            );
            thumbnails.add(thumbnail!);
          }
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
              dataRootPathProvider.overrideWithValue(fixtureRoot!.path),
              localeProvider.overrideWith((ref) => const Locale(language)),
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
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 8)),
            );
            await tester.pump(const Duration(milliseconds: 80));
          }
        }

        await settle();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(FlyApp)),
        );
        final router = container.read(appRouterProvider);
        await tester.runAsync(() async {
          for (final thumbnail in thumbnails) {
            await precacheImage(
              ResizeImage(FileImage(thumbnail), width: 240),
              tester.element(find.byType(FlyApp)),
            ).timeout(const Duration(seconds: 10));
          }
        });
        final customer = await tester.runAsync(
          () => (db.select(db.customers)..limit(1)).getSingle(),
        );
        final order = await tester.runAsync(
          () => (db.select(db.orders)..limit(1)).getSingle(),
        );
        final task = await tester.runAsync(
          () => (db.select(db.tasks)..limit(1)).getSingle(),
        );
        final scenario = v3
            ? '-${tester.view.physicalSize.width.toInt()}x${tester.view.physicalSize.height.toInt()}-${(textScale * 100).round()}'
            : '';
        final folder =
            'docs/ui/screenshots/$phase/${phone ? 'phone' : 'desktop'}-${dark ? 'dark' : 'light'}$scenario';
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
          if (v3 && phone && samplesOnly && entry.key != 'customers') continue;
          if (v3 && phone && {'dashboard', 'review'}.contains(entry.key)) {
            continue;
          }
          if (samplesOnly && !{'dashboard', 'customers'}.contains(entry.key)) {
            continue;
          }
          router.go(entry.value);
          await capture(entry.key);
          if (entry.key == 'dashboard' && !phone && !v3) {
            final mouse = await tester.createGesture(
              kind: PointerDeviceKind.mouse,
            );
            await mouse.addPointer(location: Offset.zero);
            await mouse.moveTo(
              tester.getCenter(
                find.byKey(const ValueKey('dashboard-metric-outstanding-hero')),
              ),
            );
            await capture('dashboard-hover');
            await mouse.removePointer();
          }
          if (entry.key == 'dashboard' && !samplesOnly && !v3) {
            for (final kind in ['customers', 'tasks']) {
              final metric = find.byKey(ValueKey('dashboard-metric-$kind'));
              await tester.ensureVisible(metric);
              await settle();
              await tester.tap(metric);
              await capture('dashboard-$kind-drawer');
              await tester.tap(
                find.byKey(const ValueKey('dashboard-queue-close')),
              );
              await settle();
            }
          }
          if (entry.key == 'files' && !phone && !samplesOnly && !v3) {
            await tester.tap(find.byKey(const ValueKey('files-settings')));
            await capture('file-settings');
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await settle();
            final file = find.byKey(const ValueKey('file-item-capture-file-0'));
            await tester.tap(file, buttons: kSecondaryMouseButton);
            await capture('file-context-menu');
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await settle();
            await tester.tap(find.byKey(const ValueKey('files-multi-select')));
            await settle();
            await tester.tap(file);
            await capture('file-batch-selection');
            await tester.tap(
              find.descendant(
                of: find.byKey(const ValueKey('files-selection-bar')),
                matching: find.text('取消'),
              ),
            );
            await settle();
            await tester.tap(find.text('我的文件').first);
            await capture('files-root');
          }
          if (entry.key == 'files' && phone && !samplesOnly && !v3) {
            await tester.tap(
              find.byKey(const ValueKey('mobile-file-folder-unfiled')),
            );
            await capture('file-gallery');
            await tester.longPress(
              find.byKey(const ValueKey('file-item-capture-file-0')),
            );
            await capture('file-actions');
            router.routerDelegate.navigatorKey.currentState!.pop();
            await settle();
          }
        }
        if (samplesOnly) {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          await tester.pump(Duration.zero);
          await tester.runAsync(db.close);
          dbClosed = true;
          await tester.runAsync(disposeFixture);
          await tester.pump(Duration.zero);
          debugDefaultTargetPlatformOverride = null;
          debugDisableShadows = previousShadows;
          return;
        }
        router.go('/customers/all');
        await settle();
        container.read(selectedCustomerIdProvider.notifier).state =
            customer!.id;
        for (final creation in <String, Widget>{
          'new-customer-dialog': const CustomerCreateDialog(),
          'new-order-dialog': OrderCreateDialog(
            customerId: customer.id,
            customerName: customer.name,
          ),
        }.entries) {
          unawaited(
            showDialog<void>(
              context: tester.element(find.byType(AppShell)),
              builder: (_) => creation.value,
            ),
          );
          await capture(creation.key);
          router.routerDelegate.navigatorKey.currentState!.pop();
          await settle();
        }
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
        if (v3) {
          if (phone) {
            router.routerDelegate.navigatorKey.currentState!.pop();
            await settle();
          }
          router.go('/me');
          await settle();
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
          await tester.pump(Duration.zero);
          await tester.runAsync(db.close);
          dbClosed = true;
          await tester.runAsync(disposeFixture);
          await tester.pump(Duration.zero);
          return;
        }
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
        unawaited(showQuickCapture(tester.element(find.byType(AppShell))));
        await capture('quick-capture');
        router.routerDelegate.navigatorKey.currentState!.pop();
        await settle();
        unawaited(
          showFlyMemory(
            tester.element(find.byType(AppShell)),
            client: _MemoryCaptureClient(),
          ),
        );
        await settle();
        expect(find.text('沟通偏好 · 合成示例'), findsOneWidget);
        await capture('memory-management-synthetic-source');
        router.routerDelegate.navigatorKey.currentState!.pop();
        await settle();
        unawaited(showAiAssistant(tester.element(find.byType(AppShell))));
        await capture('ai-assistant-service-unavailable');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.pump(Duration.zero);
        await tester.runAsync(db.close);
        dbClosed = true;
        await tester.runAsync(disposeFixture);
        await tester.pump(Duration.zero);
        debugDefaultTargetPlatformOverride = null;
        debugDisableShadows = previousShadows;
      });
    }
  }
}
