import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/ai/model_registry.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/features/ai/presentation/ai_client.dart';
import 'package:fly/features/ai/presentation/ai_workflow_panel.dart';

class _Client implements AiClient {
  final calls = <String>[];
  @override
  ServiceClient get service => throw UnimplementedError();
  @override
  Future<Json> call(String method, String path, {Json? body}) async {
    calls.add('$method $path');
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
    if (path == 'workflows/history') return {'items': []};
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
    'M1 opening is local; generation requires preview and explicit fee approval; reply is separate',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final client = _Client();
      await tester.pumpWidget(
        MaterialApp(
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
