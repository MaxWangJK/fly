import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/ai/ai_types.dart';
import 'package:fly/core/chat/copilot_tasks.dart';

Json response(String task) => {
  'schema_version': '1.0',
  'task': task,
  'summary': 'Limited evidence',
  'findings': [],
  'memories': [],
  'reply': {
    'should_send_now': false,
    'language': 'English',
    'content': '',
    'translation': '',
  },
  'intelligence': {
    'sales_stage': 'unknown',
    'purchase_intent': 'unknown',
    'main_obstacle': null,
    'current_strategy': null,
    'next_action': null,
    'risk': 'unknown',
    'confidence': 'low',
  },
  'coaching': null,
};

void main() {
  test('four compiled prompt resources match reviewed versioned source', () {
    final registry = jsonDecode(
      File('resources/ai/copilot/registry.json').readAsStringSync(),
    ) as Json;
    final common = File('resources/ai/copilot/common_rules.md')
        .readAsStringSync()
        .trimRight();
    expect(registry.length, 4);
    final hashes = <String>{};
    for (final id in registry.keys) {
      final task = CopilotTask.optional(id)!;
      final expected =
          '$common\n${File('resources/ai/copilot/$id.md').readAsStringSync().replaceAll('\r\n', '\n')}';
      expect(task.rules, expected);
      expect(
        task.revision['contentHash'],
        sha256.convert(utf8.encode(expected)).toString(),
      );
      hashes.add(task.revision['contentHash'] as String);
      expect(task.maxOutput, greaterThan(0));
      expect(task.normalize(response(id))['reply'], '');
    }
    expect(hashes.length, 4);
    expect(CopilotTask.optional(null), null);
    expect(
      () => CopilotTask.optional('arbitrary_sql'),
      throwsA(isA<AiFailure>()),
    );
  });
  test(
    'schema rejects cross-task, extra fields, invalid enum and false send',
    () {
      final task = CopilotTask.optional('quick_reply')!;
      for (final mutate in <void Function(Json)>[
        (v) => v['task'] = 'deep_analysis',
        (v) => v['schema_version'] = '2.0',
        (v) => v['executeSql'] = 'anything',
        (v) => (v['intelligence'] as Json)['risk'] = 'safe',
        (v) => (v['reply'] as Json)['content'] = 'Send despite flag',
        (v) => (v['reply'] as Json)['should_send_now'] = 'true',
        (v) => v['coaching'] = 'Unrequested deep coaching',
      ]) {
        final value = response('quick_reply');
        mutate(value);
        expect(() => task.normalize(value), throwsA(isA<AiFailure>()));
      }
    },
  );
}
