import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/app/app.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/storage/data_root_providers.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';
import 'package:fly/features/files/presentation/files_workspace.dart';

import 'input_continuity_widget_test.dart' as ui;

void main() {
  testWidgets(
    'desktop palette reuses the workspace and returns to the original route',
    (tester) async {
      tester.view.physicalSize = const Size(850, 470);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const channel = MethodChannel('fly/file_palette');
      final nativeCalls = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
        call,
      ) async {
        nativeCalls.add(call.method);
        return call.method == 'consumeOpen' ? false : null;
      });
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final db = AppDatabase(NativeDatabase.memory());
      final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('fly-palette-widget-'),
      ))!;
      await tester.runAsync(db.ensureBuiltInData);
      final scope = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          dataRootPathProvider.overrideWithValue(root.path),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(container: scope, child: const FlyApp()),
      );
      await ui.settle(tester);
      final router = scope.read(appRouterProvider);
      final original = router.routeInformationProvider.value.uri;
      Future<void> native(String method) async {
        // Simulate only the existing native UI notification, never Service access.
        // ignore: deprecated_member_use
        tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'fly/file_palette',
          const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
          (_) {},
        );
        await ui.settle(tester);
      }

      await native('open');
      expect(find.byType(FilesWorkspace), findsOneWidget);
      expect(nativeCalls, contains('show'));
      expect(router.routeInformationProvider.value.uri, original);
      await native('open');
      expect(find.byType(FilesWorkspace), findsOneWidget);
      await native('close');
      expect(find.byType(FilesWorkspace), findsNothing);
      expect(nativeCalls, contains('restore'));
      expect(router.routeInformationProvider.value.uri, original);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      scope.dispose();
      await ui.settle(tester);
      await tester.runAsync(() async {
        await db.close();
        await root.delete(recursive: true);
      });
    },
    skip: !Platform.isWindows,
  );
}
