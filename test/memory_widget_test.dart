import 'package:fly/l10n/fly_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/features/ai/presentation/ai_client.dart';
import 'package:fly/features/ai/presentation/ai_memory_panel.dart';
import 'package:fly/shared/design_system/app_theme.dart';

class _Client implements AiClient {
  final calls = <String>[];
  bool enabled = true;
  final rows = <Json>[];
  @override
  Never get service => throw UnsupportedError('not used');
  @override
  Future<Json> call(String method, String path, {Json? body}) async {
    calls.add('$method $path');
    if (path == 'configuration') {
      return {'providers': <Json>[], 'models': <Json>[]};
    }
    if (path == 'memory/configuration') {
      if (method == 'PUT') enabled = body!['enabled'] as bool;
      return {
        'identity': {'user': 'user-a', 'workspace': 'workspace-a'},
        'enabled': enabled,
      };
    }
    if (path == 'memory/list') {
      return {'items': rows.toList(), 'total': rows.length};
    }
    if (path == 'memory/mutate') {
      if (body!['action'] == 'create') {
        final draft = body['draft'] as Json;
        rows.add({
          'id': 'memory-a',
          'type': 'user',
          'subject_type': 'user',
          'subject_id': 'user-a',
          'semantic_key': draft['semanticKey'],
          'title': draft['title'],
          'content': draft['content'],
          'knowledge_type': draft['knowledgeType'],
          'confirmation': 'confirmed',
          'freshness': 'current',
          'lifecycle': 'active',
          'version': 1,
          'locked': 0,
          'pinned': 0,
          'updated_at': '2026-11-25',
          'permissions': ['memory'],
        });
      } else if (body['action'] == 'confirm') {
        rows.single['confirmation'] = 'confirmed';
        rows.single['version'] = 2;
      } else if (body['action'] == 'delete') {
        rows.clear();
      }
      return {'id': 'memory-a', 'version': 1};
    }
    if (path == 'memory/items/memory-a') {
      return {
        ...rows.single,
        'origin': {'manual': true},
        'sources': <Json>[],
        'revisions': <Json>[],
      };
    }
    throw StateError('unexpected request $path');
  }
}

void main() {
  const capture = bool.fromEnvironment('FLY_UPDATE_SCREENSHOTS');
  final captureKey = GlobalKey();
  Future<void> screenshot(WidgetTester tester, String name) async {
    if (!capture) return;
    await tester.runAsync(() async {
      final boundary =
          captureKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      await File('.buildlog/p0-stage04-$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
    });
  }

  Future<void> boot(
    WidgetTester tester,
    _Client client, {
    Locale locale = const Locale('zh'),
  }) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    if (capture && Platform.isWindows) {
      await tester.runAsync(() async {
        final font = await File(
          '${Platform.environment['WINDIR'] ?? 'C:/Windows'}/Fonts/msyh.ttc',
        ).readAsBytes();
        await (FontLoader(
          'Microsoft YaHei UI',
        )..addFont(Future.value(ByteData.sublistView(font)))).load();
        final icons = await File(
          'D:/ProgramData/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ).readAsBytes();
        await (FontLoader(
          'MaterialIcons',
        )..addFont(Future.value(ByteData.sublistView(icons)))).load();
      });
    }
    await tester.pumpWidget(
      RepaintBoundary(
        key: captureKey,
        child: MaterialApp(
          locale: locale,
          supportedLocales: FlyLocalizations.supportedLocales,
          localizationsDelegates: const [
            FlyLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: FlyTheme.light(),
          home: Scaffold(body: AiMemoryPanel(client: client)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'opening local memory and disabled mode require no provider or paid requests',
    (tester) async {
      final client = _Client();
      await boot(tester, client);
      expect(find.text('Fly Memory'), findsOneWidget);
      expect(client.calls.any((c) => c.contains('requests')), isFalse);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(client.enabled, isFalse);
      expect(find.textContaining('长期记忆已停用'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'manual profile entry is explicit, saves locally and appears without AI',
    (tester) async {
      final client = _Client();
      await boot(tester, client);
      await tester.tap(find.text('人工记忆'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, '标题 *'), '沟通风格');
      await tester.enterText(
        find.widgetWithText(TextField, '业务内容 *'),
        '回复保持简短，先确认采购规格。',
      );
      await tester.tap(find.text('确认保存'));
      await tester.pumpAndSettle();
      expect(find.text('回复保持简短，先确认采购规格。'), findsOneWidget);
      expect(client.rows.single['confirmation'], 'confirmed');
      await screenshot(tester, 'manual-memory');
      expect(client.calls.any((c) => c.contains('requests')), isFalse);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'candidates can be confirmed and permanent deletion needs a visible confirmation',
    (tester) async {
      final client = _Client();
      client.rows.add({
        'id': 'memory-a',
        'type': 'user',
        'subject_type': 'user',
        'subject_id': 'user-a',
        'semantic_key': 'work.preference',
        'title': '工作偏好',
        'content': '候选建议，需要核对',
        'knowledge_type': 'inference',
        'confirmation': 'proposed',
        'freshness': 'current',
        'lifecycle': 'active',
        'version': 1,
        'locked': 0,
        'pinned': 0,
        'permissions': ['memory'],
      });
      await boot(tester, client);
      await screenshot(tester, 'candidate');
      tester.view.physicalSize = const Size(1000, 720);
      await tester.pumpAndSettle();
      await screenshot(tester, 'compact');
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect(client.rows.single['confirmation'], 'confirmed');
      await tester.tap(find.byTooltip('记忆操作'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('永久删除'));
      await tester.pumpAndSettle();
      expect(client.rows, hasLength(1));
      expect(find.text('永久删除记忆？'), findsOneWidget);
      await tester.tap(find.text('确认'));
      await tester.pumpAndSettle();
      expect(client.rows, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('English memory labels preserve verbatim business text', (
    tester,
  ) async {
    final client = _Client();
    client.rows.add({
      'id': 'memory-a',
      'type': 'user',
      'subject_type': 'user',
      'subject_id': 'user-a',
      'semantic_key': 'work.preference',
      'title': '客户记忆',
      'content': '偏好 {date}',
      'knowledge_type': 'preference',
      'confirmation': 'confirmed',
      'freshness': 'current',
      'lifecycle': 'active',
      'version': 1,
      'locked': 0,
      'pinned': 0,
      'permissions': ['memory'],
    });
    await boot(tester, client, locale: const Locale('en'));
    expect(find.text('Customer memory'), findsOneWidget);
    expect(
      find.text('Preference · Confirmed · Source current'),
      findsOneWidget,
    );
    expect(find.text('客户记忆'), findsOneWidget);
    expect(find.text('偏好 {date}'), findsOneWidget);
    await tester.tap(find.text('Manual memory'));
    await tester.pumpAndSettle();
    expect(find.text('Add manual memory'), findsAtLeastNWidgets(1));
    expect(find.text('新增人工记忆'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Incremental update / extract'));
    await tester.pumpAndSettle();
    expect(find.text('Extract and update'), findsOneWidget);
    expect(find.text('提取与智能更新'), findsNothing);
    await tester.tap(find.text('Close').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Memory actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete permanently'));
    await tester.pumpAndSettle();
    expect(find.text('Permanently delete this memory?'), findsOneWidget);
    expect(find.textContaining('Only memory is deleted'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(
      client.calls.where((call) => call.endsWith('memory/mutate')),
      isEmpty,
    );
    expect(client.rows.single['content'], '偏好 {date}');
    expect(client.calls.any((call) => call.contains('requests')), isFalse);
    expect(tester.takeException(), isNull);
  });
}
