import 'dart:convert';

import '../ai_types.dart';
import '../memory/memory_service.dart';
import '../memory/memory_types.dart';
import 'workflow_types.dart';

/// User-authored glossary entries reuse enterprise memory and its versions,
/// permissions, deletion, backups and explicit expression-preference preview.
class BusinessGlossary {
  BusinessGlossary(this.memory);
  final MemoryService memory;
  Future<Json> list(Json body) async {
    workflowKeys(body, {'offset', 'query'});
    final offset = body['offset'] ?? 0;
    if (offset is! int || offset < 0 || offset > 100000) {
      throw const AiFailure('INVALID_WORKFLOW');
    }
    final who = await memory.identity();
    final query = workflowText(
      body['query'] ?? '',
      max: 160,
      empty: true,
    ).replaceAll('\\', '\\\\').replaceAll('%', '\\%').replaceAll('_', '\\_');
    final rows = await memory.ai.rows(
      """SELECT * FROM memory_items WHERE workspace_id=? AND user_id=?
      AND type='enterprise' AND semantic_key LIKE 'term.%' AND lifecycle='active'
      AND CASE WHEN json_valid(content) THEN json_extract(content,'\$.format') END='fly.term.v1'
      AND content LIKE ? ESCAPE '\\' ORDER BY updated_at DESC,id LIMIT 20 OFFSET ?""",
      [
        who['workspace'] as String,
        who['user'] as String,
        '%$query%',
        '$offset',
      ],
    );
    return {
      'items': [
        for (final row in rows)
          {...decodeMemory(row), 'term': jsonDecode(row['content'] as String)},
      ],
      'nextOffset': rows.length == 20 ? offset + 20 : null,
    };
  }

  Future<Json> mutate(Json body) async {
    workflowKeys(body, {
      'commandId',
      'id',
      'expectedVersion',
      'action',
      'term',
      'confirmed',
    });
    if (body['confirmed'] != true) {
      throw const AiFailure('WORKFLOW_CONFIRMATION_REQUIRED');
    }
    final who = await memory.identity();
    final id = body['id'] as String?;
    Json? existing;
    if (id != null) {
      existing = await memory.item(id);
      if (existing['type'] != 'enterprise' ||
          existing['subject_id'] != who['workspace'] ||
          !(existing['semantic_key'] as String).startsWith('term.')) {
        throw const AiFailure('INVALID_WORKFLOW');
      }
    }
    if (body['action'] == 'delete' && existing != null) {
      return memory.mutate({
        'commandId': body['commandId'],
        'action': 'delete',
        'id': id,
        'expectedVersion': body['expectedVersion'],
        'confirmed': true,
      });
    }
    if (!{'create', 'edit'}.contains(body['action']) ||
        body['term'] is! Json ||
        (body['action'] == 'edit') != (existing != null)) {
      throw const AiFailure('INVALID_WORKFLOW');
    }
    final term = Map<String, dynamic>.of(body['term'] as Json);
    workflowKeys(term, {
      'zh',
      'en',
      'other',
      'language',
      'product',
      'industry',
      'notes',
      'mandatory',
    });
    for (final key in [
      'zh',
      'en',
      'other',
      'language',
      'product',
      'industry',
      'notes',
    ]) {
      term[key] = memoryText(
        term[key] ?? '',
        max: key == 'notes' ? 1000 : 300,
        empty: true,
      );
    }
    if ((term['zh'] as String).isEmpty && (term['en'] as String).isEmpty ||
        term['mandatory'] is! bool) {
      throw const AiFailure('INVALID_WORKFLOW');
    }
    term['format'] = 'fly.term.v1';
    final draft = {
      'type': 'enterprise',
      'subjectType': 'enterprise',
      'subjectId': who['workspace'],
      'semanticKey':
          existing?['semantic_key'] ??
          'term.${workflowText(body['commandId'], max: 40)}',
      'title': String.fromCharCodes(
        [
          term['zh'],
          term['en'],
        ].where((v) => v != '').join(' → ').runes.take(160),
      ),
      'content': jsonEncode(term),
      'knowledgeType': 'preference',
      'permissions': ['memory'],
    };
    return memory.mutate({
      'commandId': body['commandId'],
      'action': existing == null ? 'create' : 'edit',
      if (existing != null) ...{
        'id': id,
        'expectedVersion': body['expectedVersion'],
      },
      'draft': draft,
    });
  }
}
