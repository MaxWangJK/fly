import 'dart:convert';

import '../ai/ai_types.dart';
import '../ai/memory/memory_types.dart';
import 'copilot_prompts.g.dart';

/// Task policy only. AiCore remains the sole scheduler and credential owner.
final class CopilotTask {
  CopilotTask._(this.id, this.definition);
  final String id;
  final Json definition;
  static final _registry = (jsonDecode(copilotPromptRegistryJson) as Map)
      .cast<String, dynamic>();
  static CopilotTask? optional(Object? id) {
    if (id == null) return null; // Keep older extension protocol compatible.
    if (id is! String || !_registry.containsKey(id)) {
      throw const AiFailure('CHAT_INVALID_TASK');
    }
    return CopilotTask._(id, (_registry[id] as Map).cast<String, dynamic>());
  }

  String get rules => definition['rules'] as String;
  int get maxOutput => definition['maxOutput'] as int;
  int get maxMessages => definition['maxMessages'] as int;
  Json get revision => {
    'id': id,
    for (final k in ['version', 'schemaVersion', 'contentHash'])
      k: definition[k],
  };
  String get captureMode => switch (id) {
    'quick_reply' => 'reply',
    'incremental_analysis' => 'incremental',
    _ => 'copilot_full',
  };

  /// Normalize to the existing finding/memory contract. The original structured
  /// response stays in the durable Job; no second analysis database is created.
  Json normalize(Json value) {
    const keys = {
      'schema_version',
      'task',
      'summary',
      'findings',
      'reply',
      'memories',
      'intelligence',
      'coaching',
    };
    if (value.length != keys.length ||
        !value.keys.every(keys.contains) ||
        value['schema_version'] != '1.0' ||
        value['task'] != id) {
      throw const AiFailure('CHAT_INVALID_OUTPUT');
    }
    final reply = value['reply'];
    final intelligence = value['intelligence'];
    if (reply is! Json ||
        intelligence is! Json ||
        reply.length != 4 ||
        intelligence.length != 7) {
      throw const AiFailure('CHAT_INVALID_OUTPUT');
    }
    memoryKeys(reply, {
      'should_send_now',
      'language',
      'content',
      'translation',
    });
    if (reply['should_send_now'] is! bool) {
      throw const AiFailure('CHAT_INVALID_OUTPUT');
    }
    for (final k in ['language', 'content', 'translation']) {
      memoryText(reply[k], max: 4000, empty: true);
    }
    if (reply['should_send_now'] == false && reply['content'] != '' ||
        reply['should_send_now'] == true &&
            ((reply['content'] as String).trim().isEmpty ||
                (reply['translation'] as String).trim().isEmpty)) {
      throw const AiFailure('CHAT_INVALID_OUTPUT');
    }
    memoryKeys(intelligence, {
      'sales_stage',
      'purchase_intent',
      'main_obstacle',
      'current_strategy',
      'next_action',
      'risk',
      'confidence',
    });
    final enums = {
      'sales_stage': {'unknown', for (var i = 0; i <= 11; i++) 'S$i'},
      'purchase_intent': {'unknown', 'high', 'medium', 'low', 'none'},
      'risk': {'unknown', 'none', 'low', 'medium', 'high', 'critical'},
      'confidence': {'low', 'medium', 'high'},
    };
    for (final entry in enums.entries) {
      if (!entry.value.contains(intelligence[entry.key])) {
        throw const AiFailure('CHAT_INVALID_OUTPUT');
      }
    }
    for (final k in ['main_obstacle', 'current_strategy', 'next_action']) {
      if (intelligence[k] != null) memoryText(intelligence[k], max: 4000);
    }
    if (value['coaching'] != null) memoryText(value['coaching'], max: 4000);
    if (id == 'quick_reply' && value['coaching'] != null) {
      throw const AiFailure('CHAT_INVALID_OUTPUT');
    }
    return {
      for (final k in ['summary', 'findings', 'memories']) k: value[k],
      'reply': reply['content'],
    };
  }
}
