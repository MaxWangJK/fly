import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:fly/l10n/fly_localizations.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/model_registry.dart';
import 'package:fly/core/ai/business/business_access.dart';
import 'package:fly/core/ai/business/business_tools.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/features/ai/presentation/ai_assistant.dart';
import 'package:fly/features/ai/presentation/ai_business_panel.dart';
import 'package:fly/features/ai/presentation/ai_client.dart';
import 'package:fly/shared/design_system/app_theme.dart';

class _Client implements AiClient {
  final called = <String>[];
  Json? sent, grant;
  bool hasConversation = false;
  bool supportsBusiness = true;
  final provider = <String, dynamic>{
    'id': 'deepseek',
    'baseUrl': 'https://api.deepseek.com',
    'enabled': true,
    'hasKey': true,
    'model': 'deepseek-flash',
  };
  Json get business => {
    'grants': {
      if (grant != null)
        BusinessAccess.target(
          AiProviderConfig(
            id: 'deepseek',
            baseUrl: provider['baseUrl'] as String,
          ),
        ): {
          'permissions': grant!['permissions'],
        },
    },
    'templates': <String, dynamic>{},
    'retainContext': true,
  };
  final job = <String, dynamic>{
    'id': 'job-fixture',
    'conversation_id': 'conversation-fixture',
    'provider': 'deepseek',
    'model': 'deepseek-flash',
    'task': 'customer_analysis',
    'status': 'succeeded',
    'content': '已知事实：两条任务。推测与建议需人工核实。',
    'usage_json': '{"input":40,"output":20}',
    'options_json': '{}',
  };
  @override
  ServiceClient get service =>
      throw UnimplementedError('UI fixture does not use native transport');
  @override
  Future<Json> call(String method, String path, {Json? body}) async {
    called.add('$method $path');
    if (path == 'configuration') {
      return {
        'providers': [provider],
        'models': aiModelSeeds.map((m) => m.toJson()).toList(),
        'tasks': aiTasks,
        if (supportsBusiness) 'businessAccessVersion': BusinessAccess.version,
        'promptDefaults': <String, dynamic>{},
      };
    }
    if (path == 'business/configuration') {
      if (method == 'PUT') grant = body;
      return business;
    }
    if (path == 'conversations') {
      return {
        'items': hasConversation
            ? [
                {'id': 'conversation-fixture', 'title': 'Task analysis'},
              ]
            : [],
      };
    }
    if (path == 'conversations/conversation-fixture') {
      return {
        'items': [
          {
            'role': 'assistant',
            'content': job['content'],
            'attachments_json': '[]',
          },
        ],
        'jobs': [job],
      };
    }
    if (path == 'business/preview') {
      return {
        ...body!,
        'previewId': 'preview-fixture',
        'recordCount': 2,
        'bytes': 600,
        'sensitive': false,
        'truncated': false,
        'preview': {
          'results': [
            {
              'tool': 'get_overdue_tasks',
              'items': [
                {'id': 'task-a', 'title': 'Sample task'},
              ],
              'sources': [
                {'module': 'tasks', 'id': 'task-a'},
              ],
            },
          ],
          'recordCount': 2,
        },
      };
    }
    if (path == 'requests') {
      sent = body;
      hasConversation = true;
      return job;
    }
    if (path.startsWith('requests/')) return job;
    if (path.startsWith('business/queries/')) return {'cancelled': true};
    throw StateError('Unexpected fixture route $method $path');
  }
}

void main() {
  const capture = bool.fromEnvironment('FLY_UPDATE_SCREENSHOTS');
  final captureKey = GlobalKey();
  Future<void> setup(WidgetTester tester, _Client client) async {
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
      });
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [aiClientProvider.overrideWithValue(client)],
        child: RepaintBoundary(
          key: captureKey,
          child: MaterialApp(
            theme: FlyTheme.light(),
            locale: const Locale('zh'),
            supportedLocales: FlyLocalizations.supportedLocales,
            localizationsDelegates: const [
              FlyLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const Scaffold(body: AiAssistant()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'business mode previews locally then attaches only the approved preview to paid request',
    (tester) async {
      final client = _Client();
      await setup(tester, client);
      await tester.enterText(find.byType(TextField).first, '哪些任务已经逾期？');
      await tester.tap(find.text('普通 AI'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fly 业务助手').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('查询并预览业务范围'));
      await tester.pumpAndSettle();
      expect(find.text('本次业务范围'), findsOneWidget);
      await tester.tap(find.text('查询并预览'));
      await tester.pumpAndSettle();
      expect(client.sent, null);
      expect(client.called.where((c) => c == 'POST requests'), isEmpty);
      expect(find.textContaining('2 条记录'), findsOneWidget);
      if (capture) {
        await tester.runAsync(() async {
          final boundary =
              captureKey.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 1);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          await Directory('.buildlog').create(recursive: true);
          await File('.buildlog/p0-stage03-business-preview.png')
              .writeAsBytes(data!.buffer.asUint8List());
        });
      }
      await tester.tap(find.text('使用此范围'));
      await tester.pumpAndSettle();
      expect(find.textContaining('尚未发送给 AI'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '发送'));
      await tester.pumpAndSettle();
      expect(find.textContaining('业务上下文 2 条'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await tester.pumpAndSettle();
      expect(client.sent?['businessPreview'], 'preview-fixture');
      expect(client.sent?.containsKey('context'), false);
      expect(tester.takeException(), null);
    },
  );
  testWidgets('ordinary mode sends without any business database preview', (
    tester,
  ) async {
    final client = _Client();
    await setup(tester, client);
    await tester.enterText(find.byType(TextField).first, '翻译：请确认样品规格');
    await tester.tap(find.widgetWithText(FilledButton, '发送'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '确认'));
    await tester.pumpAndSettle();
    expect(client.called.where((c) => c.contains('business/')), isEmpty);
    expect(client.sent?.containsKey('businessPreview'), false);
    expect(tester.takeException(), null);
  });
  testWidgets(
    'local-only queries remain selectable when a paid provider is configured',
    (tester) async {
      final client = _Client();
      await setup(tester, client);
      await tester.enterText(find.byType(TextField).first, '哪些任务已经逾期？');
      await tester.tap(find.text('普通 AI'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fly 业务助手').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('deepseek'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('仅本地查询').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('查询并预览业务范围'));
      await tester.pumpAndSettle();
      expect(find.textContaining('local · local'), findsOneWidget);
      expect(find.textContaining('AI 辅助选择范围'), findsNothing);
      await tester.tap(find.text('查询并预览'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('使用此范围'));
      await tester.pumpAndSettle();
      expect(client.sent, null);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, '发送'))
            .onPressed,
        null,
      );
      expect(tester.takeException(), null);
    },
  );
  testWidgets(
    'ambiguous questions require an explicit tool choice before reading any records',
    (tester) async {
      final client = _Client();
      await setup(tester, client);
      await tester.enterText(find.byType(TextField).first, '请分析我的工作问题');
      await tester.tap(find.text('普通 AI'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fly 业务助手').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('查询并预览业务范围'));
      await tester.pumpAndSettle();
      expect(find.text('请选择本次业务范围'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, '查询并预览'))
            .onPressed,
        null,
      );
      expect(client.called.where((c) => c == 'POST business/preview'), isEmpty);
      expect(tester.takeException(), null);
    },
  );
  testWidgets(
    'an older running backend keeps ordinary chat available and disables unsupported business modes',
    (tester) async {
      final client = _Client()..supportsBusiness = false;
      await setup(tester, client);
      final dropdown = tester.widget<DropdownButton<String>>(
        find.byWidgetPredicate(
          (w) => w is DropdownButton<String> && w.value == 'ordinary',
        ),
      );
      expect(
        dropdown.items!.firstWhere((e) => e.value == 'business').enabled,
        false,
      );
      await tester.enterText(find.byType(TextField).first, 'Hello');
      await tester.tap(find.widgetWithText(FilledButton, '发送'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await tester.pumpAndSettle();
      expect(client.sent?['input'], 'Hello');
      expect(client.called.where((c) => c.contains('business/')), isEmpty);
      expect(tester.takeException(), null);
    },
  );
  testWidgets(
    'business settings are lazy, default denied and sensitive grants need visible confirmation',
    (tester) async {
      final client = _Client();
      tester.view.physicalSize = const Size(900, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: FlyTheme.light(),
          locale: const Locale('zh'),
          supportedLocales: FlyLocalizations.supportedLocales,
          localizationsDelegates: const [
            FlyLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: ListView(
              children: [
                AiBusinessSettings(
                  client: client,
                  providers: [client.provider],
                ),
              ],
            ),
          ),
        ),
      );
      expect(client.called, isEmpty);
      await tester.tap(find.text('业务数据权限与分析模板'));
      await tester.pumpAndSettle();
      expect(client.called, contains('GET business/configuration'));
      await tester.tap(find.text('deepseek'));
      await tester.pumpAndSettle();
      final tile = find.widgetWithText(
        CheckboxListTile,
        businessPermissions['contacts']!,
      );
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(find.text('授权此数据类别'), findsOneWidget);
      expect(client.grant, null);
      await tester.tap(find.widgetWithText(FilledButton, '允许'));
      await tester.pumpAndSettle();
      expect(client.grant?['permissions'], ['contacts']);
      expect(tester.takeException(), null);
    },
  );
}
