import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/app/settings/browser_access_panel.dart';
import 'package:fly/core/local_service/local_business_server.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/core/local_service/browser_bridge.dart';

import 'business_workflow_test.dart' show TestWorkflowVault;
import 'input_continuity_widget_test.dart' as fixture;

class _RealHttp extends HttpOverrides {}

void main() {
  testWidgets(
    'Desktop pairing dialog reads real Service state and defaults new sensitive grants off',
    (tester) async {
      fixture.viewport(tester, false);
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      final previous = HttpOverrides.current;
      HttpOverrides.global = _RealHttp();
      final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('fly-browser-panel-'),
      ))!;
      final vault = TestWorkflowVault();
      final server = (await tester.runAsync(
        () => LocalBusinessServer.start(root.path, vault: vault),
      ))!;
      final client = (await tester.runAsync(
        () => ServiceClient.connect(root.path, vault: vault, launch: false),
      ))!;
      final capture = GlobalKey();
      try {
        await tester.runAsync(fixture.fonts);
        server.browser.enable();
        final pending = server.browser.native('pair', 'a' * 32, '1' * 32);
        await tester.pumpWidget(
          fixture.app(
            RepaintBoundary(
              key: capture,
              child: SingleChildScrollView(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: BrowserAccessPanel(client: client),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Chrome 浏览器助手'));
        await fixture.settle(tester);
        await tester.tap(find.text('手动配对与高级设置'));
        await fixture.settle(tester);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await fixture.settle(tester);
        expect(find.text('配对码 ${pending['code']}'), findsOneWidget);
        expect(find.text('拒绝'), findsOneWidget);
        await tester.tap(find.text('核对并授权'));
        await fixture.settle(tester);
        final tiles = tester
            .widgetList<CheckboxListTile>(find.byType(CheckboxListTile))
            .toList();
        expect(tiles.length, browserScopes.length);
        expect(tiles.every((tile) => tile.value == false), true);
        expect(find.text('主动调用付费聊天分析'), findsOneWidget);
        await tester.runAsync(() async {
          final image =
              await (capture.currentContext!.findRenderObject()
                      as RenderRepaintBoundary)
                  .toImage();
          try {
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await File('build/chrome-6e/desktop-manual-pairing.png')
                .writeAsBytes(bytes!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
        await tester.tap(find.widgetWithText(TextButton, '取消'));
        await fixture.settle(tester);
        await tester.tap(find.text('拒绝'));
        await fixture.settle(tester);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await fixture.settle(tester);
        expect(
          (server.browser.desktop('list', {})['pending'] as List),
          isEmpty,
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await fixture.settle(tester);
        client.dispose();
        await tester.runAsync(server.close);
        await tester.runAsync(() => root.delete(recursive: true));
        HttpOverrides.global = previous;
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );
}
