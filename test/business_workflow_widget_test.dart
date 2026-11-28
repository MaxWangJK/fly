import 'package:fly/l10n/fly_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/model_registry.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/features/ai/presentation/ai_client.dart';
import 'package:fly/features/ai/presentation/ai_workflow_panel.dart';
import 'package:fly/shared/design_system/app_theme.dart';

class _Client implements AiClient {
  _Client({this.withActions = false});
  final bool withActions;
  bool writes = false, executed = false;
  bool failPreflight = false;
  String? manualReply;
  Json get storedJob => {
    'id': 'job',
    'task': 'customer_analysis',
    'created_at': '2026-11-26',
    'status': 'succeeded',
    'provider': 'deepseek',
    'model': 'deepseek-flash',
    'options_json': jsonEncode({
      'workflow': {
        'version': 1,
        if (manualReply != null)
          'replyDraft': {'text': manualReply, 'checks': []},
        'result': {
          'summary': '内部判断：数量未知',
          'sections': [],
          'reply': 'Could you confirm the specifications?',
        },
        'actions': withActions
            ? [
                {
                  'id': 'action',
                  'version': 1,
                  'state': executed ? 'executed' : 'proposed',
                  'taskId': executed ? 'real-task' : null,
                  'draft': {
                    'title': '确认规格',
                    'description': '询问宽度',
                    'priority': 'high',
                    'dueDate': null,
                    'expectedOutcome': '明确规格',
                    'completionCriteria': '记录客户回答',
                  },
                },
              ]
            : [],
        'checks': [],
      },
    }),
  };
  final calls = <String>[];
  @override
  ServiceClient get service => throw UnimplementedError();
  @override
  Future<Json> call(String method, String path, {Json? body}) async {
    calls.add('$method $path');
    if (path == 'workflows/annotate') {
      manualReply = body!['text'] as String;
      return {'saved': true};
    }
    if (path == 'configuration') {
      return {
        'providers': [
          {
            'id': 'deepseek',
            'baseUrl': 'https://api.deepseek.com',
            'enabled': true,
            'model': 'deepseek-flash',
          },
        ],
        'models': aiModelSeeds.map((m) => m.toJson()).toList(),
      };
    }
    if (path == 'workflows/history') {
      return {
        'items': withActions ? [storedJob] : [],
      };
    }
    if (path == 'workflows/results/job') {
      return {
        'job': storedJob,
        'validForUse': true,
        'linkedTasks': <String, dynamic>{},
        'writes': {'taskWritesEnabled': writes},
      };
    }
    if (path == 'workflows/actions/preview') {
      return {
        'approvalPreview': 'approval',
        'writesEnabled': writes,
        'customerId': 'demo',
      };
    }
    if (path == 'workflows/configuration') {
      writes = body!['taskWritesEnabled'] == true;
      return {'taskWritesEnabled': writes};
    }
    if (path == 'workflows/actions/mutate') {
      executed = true;
      return {'taskId': 'real-task'};
    }
    if (path == 'workflows/preview') {
      return {
        'workflowPreview': 'preview',
        'businessPreview': {
          'recordCount': 1,
          'preview': {'source': 'synthetic only'},
        },
        'cached': null,
      };
    }
    if (path == 'workflows/start') {
      if (failPreflight) throw StateError('INVALID_API_KEY');
      return {
        'id': 'job',
        'status': 'succeeded',
        'provider': 'deepseek',
        'model': 'deepseek-flash',
        'options_json': jsonEncode({
          'workflow': {
            'result': {
              'summary': '内部判断：数量未知',
              'sections': [],
              'reply': 'Could you confirm the specifications?',
            },
            'actions': [],
            'checks': [],
          },
        }),
      };
    }
    throw StateError(path);
  }
}

void main() {
  testWidgets(
    'M4 external draft can be edited and saved without changing the internal analysis',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _Client(withActions: true);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: FlyLocalizations.supportedLocales,
          localizationsDelegates: const [
            FlyLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(body: AiWorkflowPanel(client: client)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('行动与历史'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('customer_analysis · 已完成'));
      await tester.pumpAndSettle();
      final edit = find.text('编辑并保存对外草稿');
      await tester.ensureVisible(edit);
      await tester.tap(edit);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Please confirm the colour.',
      );
      await tester.tap(find.text('确认保存'));
      await tester.pumpAndSettle();
      expect(find.text('Please confirm the colour.'), findsOneWidget);
      expect(find.text('内部判断：数量未知'), findsOneWidget);
      expect(client.calls.where((s) => s.endsWith('workflows/start')), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'M4 definitive preflight failure keeps text editable and permits a fresh local preview',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _Client()..failPreflight = true;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: FlyLocalizations.supportedLocales,
          localizationsDelegates: const [
            FlyLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: AiWorkflowPanel(
              client: client,
              object: const {'type': 'customer', 'id': 'demo'},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, '目标、客户最新消息或待翻译原文（主动输入）'),
        '保留这条草稿',
      );
      await tester.ensureVisible(find.text('查询并预览（不收费）'));
      await tester.tap(find.text('查询并预览（不收费）'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('确认并生成草稿'));
      await tester.tap(find.text('确认并生成草稿'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('同意并生成'));
      await tester.pumpAndSettle();
      expect(find.text('查询刚才的请求（避免重复计费）'), findsNothing);
      expect(find.text('保留这条草稿'), findsOneWidget);
      await tester.ensureVisible(find.text('查询并预览（不收费）'));
      await tester.tap(find.text('查询并预览（不收费）'));
      await tester.pumpAndSettle();
      expect(
        client.calls.where((s) => s.endsWith('workflows/preview')),
        hasLength(2),
      );
      expect(tester.takeException(), isNull);
    },
  );
  for (final size in [const Size(1400, 1000), const Size(1000, 720)]) {
    testWidgets('M4 workflow desktop render has no overflow at $size', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const capture = bool.fromEnvironment('FLY_UPDATE_SCREENSHOTS');
      if (capture && Platform.isWindows) {
        await tester.runAsync(() async {
          for (final (family, path) in [
            (
              'Microsoft YaHei UI',
              '${Platform.environment['WINDIR'] ?? 'C:/Windows'}/Fonts/msyh.ttc',
            ),
            (
              'MaterialIcons',
              'D:/ProgramData/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
            ),
          ]) {
            final bytes = await File(path).readAsBytes();
            await (FontLoader(
              family,
            )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
          }
        });
      }
      final key = GlobalKey();
      final client = _Client(withActions: true);
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: MaterialApp(
            locale: const Locale('zh'),
            supportedLocales: FlyLocalizations.supportedLocales,
            localizationsDelegates: const [
              FlyLocalizationsDelegate(),
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: FlyTheme.light(),
            home: Scaffold(body: AiWorkflowPanel(client: client)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      if (capture) {
        await tester.runAsync(() async {
          final image =
              await (key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          await File('.buildlog/p1-stage05-workflow-${size.width.toInt()}.png')
              .writeAsBytes(data!.buffer.asUint8List());
        });
      }
      await tester.tap(find.text('行动与历史'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('customer_analysis · 已完成'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('编辑并采纳'));
      if (capture) {
        await tester.runAsync(() async {
          final image =
              await (key.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage();
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          await File('.buildlog/p1-stage05-actions-${size.width.toInt()}.png')
              .writeAsBytes(data!.buffer.asUint8List());
        });
      }
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets(
    'M2 accepting a draft requires editing preview, write permission and explicit final approval',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _Client(withActions: true);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: FlyLocalizations.supportedLocales,
          localizationsDelegates: const [
            FlyLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(body: AiWorkflowPanel(client: client)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('行动与历史'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('customer_analysis · 已完成'));
      await tester.pumpAndSettle();
      final accept = find.text('编辑并采纳');
      await tester.ensureVisible(accept);
      await tester.tap(accept);
      await tester.pumpAndSettle();
      expect(find.text('编辑任务草稿'), findsOneWidget);
      await tester.tap(find.text('预览创建'));
      await tester.pumpAndSettle();
      expect(find.text('确认创建真实任务'), findsOneWidget);
      expect(client.calls.where((s) => s.endsWith('actions/mutate')), isEmpty);
      final enabled = find.widgetWithText(CheckboxListTile, '允许本机在我逐项确认后创建任务');
      await tester.tap(enabled);
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认创建任务'));
      await tester.pumpAndSettle();
      expect(
        client.calls.where((s) => s.endsWith('actions/mutate')),
        hasLength(1),
      );
      expect(client.executed, true);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'M1 opening is local; generation requires preview and explicit fee approval; reply is separate',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _Client();
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('zh'),
          supportedLocales: FlyLocalizations.supportedLocales,
          localizationsDelegates: const [
            FlyLocalizationsDelegate(),
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Scaffold(
            body: AiWorkflowPanel(
              client: client,
              object: const {
                'type': 'customer',
                'id': 'demo',
                'name': 'Synthetic customer',
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(client.calls, ['GET configuration', 'POST workflows/history']);
      expect(find.text('确认并生成草稿'), findsNothing);
      final input = find.widgetWithText(TextField, '目标、客户最新消息或待翻译原文（主动输入）');
      await tester.enterText(input, '请回复样品需求');
      final preview = find.text('查询并预览（不收费）');
      await tester.ensureVisible(preview);
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(client.calls.where((s) => s.endsWith('workflows/start')), isEmpty);
      final generate = find.text('确认并生成草稿');
      await tester.ensureVisible(generate);
      await tester.tap(generate);
      await tester.pumpAndSettle();
      expect(find.text('确认生成业务草稿'), findsOneWidget);
      await tester.tap(find.text('同意并生成'));
      await tester.pumpAndSettle();
      expect(
        client.calls.where((s) => s.endsWith('workflows/start')),
        hasLength(1),
      );
      expect(find.text('内部判断：数量未知'), findsOneWidget);
      expect(
        find.text('Could you confirm the specifications?'),
        findsOneWidget,
      );
      expect(find.text('对外回复草稿'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
