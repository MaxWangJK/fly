import 'package:fly/shared/design_system/app_theme.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:fly/l10n/fly_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/model_registry.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/core/local_service/business_service.dart';
import 'package:fly/features/ai/presentation/ai_client.dart';
import 'package:fly/features/ai/presentation/ai_settings.dart';
import 'package:fly/features/ai/presentation/ai_assistant.dart';

class _Client implements AiClient {
  @override
  ServiceClient get service =>
      throw StateError('UI fixture has no native transport');
  final providers = [
    for (final p in officialAiBases.entries)
      {
        'id': p.key,
        'baseUrl': p.value,
        'enabled': p.key == 'deepseek',
        'hasKey': p.key == 'deepseek',
        'model': aiModelSeeds.firstWhere((m) => m.provider == p.key).id,
        'systemPrompt': '',
        'workspace': '',
        'options': <String, dynamic>{},
      },
  ];
  Json? submitted, configured;
  bool hasConversation = false;
  bool rejectBudget = false;
  final job = <String, dynamic>{
    'id': 'request-fixture',
    'conversation_id': 'conversation-fixture',
    'provider': 'deepseek',
    'model': 'deepseek-flash',
    'task': 'general_chat',
    'content': '**Draft**\n\n| Price | Qty |\n| --- | --- |\n| 15 | 20 |\n\n```text\nhello\n```',
    'status': 'succeeded',
    'usage_json': '{"input":12,"output":6}',
    'cost': null,
  };
  @override
  Future<Json> call(String method, String path, {Json? body}) async {
    if (path == 'configuration') {
      return {
        'providers': providers,
        'models': aiModelSeeds.map((m) => m.toJson()).toList(),
        'tasks': aiTasks,
        'promptDefaults': <String, dynamic>{},
        'promptVersion': 'fixture',
      };
    }
    if (path == 'conversations') {
      return {
        'items': hasConversation
            ? [
                {'id': 'conversation-fixture', 'title': 'Hello'},
              ]
            : [],
      };
    }
    if (path == 'conversations/conversation-fixture') {
      return {
        'items': [
          {'role': 'user', 'content': 'Hello', 'attachments_json': '[]'},
          {
            'role': 'assistant',
            'content': job['content'],
            'attachments_json': '[]',
          },
        ],
        'jobs': [job],
      };
    }
    if (path == 'requests' && method == 'POST') {
      if (rejectBudget && body?['confirmBudget'] != true) {
        throw const BusinessFailure('BUDGET_CONFIRMATION_REQUIRED');
      }
      submitted = body;
      hasConversation = true;
      return job;
    }
    if (path.startsWith('requests/')) return job;
    if (path == 'providers/deepseek' && method == 'PUT') {
      configured = body;
      providers.first['enabled'] = body!['enabled'] == true;
      if (body['deleteKey'] == true) {
        providers.first['hasKey'] = false;
      } else if (body['apiKey'] != '') {
        providers.first['hasKey'] = true;
      }
      return {'saved': true};
    }
    throw StateError('unexpected fixture route $method $path');
  }
}

void main() {
  testWidgets(
    'declining budget keeps the draft and allows a later authorized send',
    (tester) async {
      tester.view.physicalSize = const Size(1300, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _Client()..rejectBudget = true;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [aiClientProvider.overrideWithValue(client)],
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
            home: Scaffold(body: AiAssistant()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Hello');
      await tester.tap(find.widgetWithText(FilledButton, '发送'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await tester.pumpAndSettle();
      expect(find.text('预算提醒'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, '取消'));
      await tester.pumpAndSettle();
      expect(client.submitted, isNull);
      expect(find.text('查询上次请求状态，避免重复计费'), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'Hello',
      );
      client.rejectBudget = false;
      await tester.tap(find.widgetWithText(FilledButton, '发送'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await tester.pumpAndSettle();
      expect(client.submitted, isNotNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  test('usage labels preserve unknown values and distinct billing units', () {
    expect(aiUsageLabel(null), '未知');
    expect(aiUsageLabel('{invalid'), '未知');
    expect(aiUsageLabel('{"input":0,"audioSeconds":4}'), '输入 Token 0 · 音频秒数 4');
    expect(aiUsageLabel('{"output":12}'), '输出 Token 12');
    expect(aiStatusLabel('cancelled'), '已停止');
    expect(aiPriceLabel('{}'), '未配置，费用未知');
    expect(
      aiPriceLabel(
        '{"version":"v1","effectiveAt":"2026-11-25","currency":"USD","perSecond":0.01}',
      ),
      contains('每秒音频 0.01 USD'),
    );
  });
  testWidgets(
    'settings preserve key privacy and deletion does not reinsert draft',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _Client();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [aiClientProvider.overrideWithValue(client)],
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
            home: Scaffold(
              body: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: AiSettings(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('DeepSeek'));
      await tester.pumpAndSettle();
      final field = find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.labelText == 'API Key',
      );
      expect((tester.widget<TextField>(field)).obscureText, true);
      expect((tester.widget<TextField>(field)).controller!.text, isEmpty);
      await tester.enterText(field, 'unit-test-key');
      await tester.ensureVisible(find.widgetWithText(FilledButton, '保存'));
      await tester.tap(find.widgetWithText(FilledButton, '保存'));
      await tester.pumpAndSettle();
      expect(client.configured!['apiKey'], 'unit-test-key');
      expect((tester.widget<TextField>(field)).controller!.text, isEmpty);
      await tester.tap(find.text('删除当前地址密钥'));
      await tester.pumpAndSettle();
      expect(client.configured!['deleteKey'], true);
      expect(client.configured!['apiKey'], '');
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'assistant confirms destination, stores history and renders native Markdown',
    (tester) async {
      tester.view.physicalSize = const Size(1300, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _Client()..job['finish_reason'] = 'length';
      await tester.pumpWidget(
        ProviderScope(
          overrides: [aiClientProvider.overrideWithValue(client)],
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
            home: Scaffold(body: AiAssistant()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Hello');
      await tester.tap(find.widgetWithText(FilledButton, '发送'));
      await tester.pumpAndSettle();
      expect(client.submitted, isNull);
      expect(find.textContaining('https://api.deepseek.com'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, '确认'));
      await tester.pumpAndSettle();
      expect(
        client.submitted!['consent'],
        containsPair('provider', 'deepseek'),
      );
      expect(client.submitted!['attachments'], isEmpty);
      expect(find.byType(Table), findsOneWidget);
      expect(find.textContaining('已达到输出上限'), findsOneWidget);
      expect(find.text('重新生成'), findsOneWidget);
      expect(find.textContaining('预估费用：未知'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
