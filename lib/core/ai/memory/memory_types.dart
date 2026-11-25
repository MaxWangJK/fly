import 'dart:convert';

import '../ai_types.dart';
import '../business/business_tools.dart';

const memoryTypes = {
  'user',
  'customer',
  'enterprise',
  'product',
  'work',
  'experience',
};
const memoryKnowledge = {
  'user_fact',
  'source_fact',
  'preference',
  'policy',
  'inference',
  'suggestion',
  'experience',
};
const memoryConfirmations = {
  'proposed',
  'confirmed',
  'rejected',
  'disputed',
  'superseded',
};
const memoryLifecycles = {'active', 'stale', 'archived', 'deleted'};
const memoryTasks = {
  'memory_initial_extraction',
  'memory_incremental_update',
  'user_profile_extraction',
  'customer_summary',
  'memory_reanalysis',
  'memory_conflict_resolution',
};
const memorySchemaVersion = 'fly-memory-extraction-v1';

String memoryText(Object? value, {int max = 4000, bool empty = false}) {
  if (value is! String ||
      value.length > max ||
      (!empty && value.trim().isEmpty) ||
      value.contains('\u0000')) {
    throw const AiFailure('INVALID_MEMORY');
  }
  // This is a narrow credential sentinel, not a semantic privacy guarantee.
  if (RegExp(
    r'sk-[A-Za-z0-9_-]{20,}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY',
  ).hasMatch(value)) {
    throw const AiFailure('MEMORY_SENSITIVE_CREDENTIAL');
  }
  return value.trim();
}

void memoryKeys(Json value, Set<String> keys) {
  if (value.keys.any((key) => !keys.contains(key))) {
    throw const AiFailure('INVALID_MEMORY');
  }
}

Json memoryDraft(Json body) {
  memoryKeys(body, {
    'type',
    'subjectType',
    'subjectId',
    'semanticKey',
    'title',
    'content',
    'knowledgeType',
    'validUntil',
    'permissions',
  });
  if (!memoryTypes.contains(body['type']) ||
      !memoryKnowledge.contains(body['knowledgeType']) ||
      !{
        'user',
        'customer',
        'product',
        'enterprise',
      }.contains(body['subjectType'])) {
    throw const AiFailure('INVALID_MEMORY');
  }
  final type = body['type'], subject = body['subjectType'];
  if (type == 'customer' && subject != 'customer' ||
      type == 'product' && subject != 'product' ||
      {'user', 'work'}.contains(type) && subject != 'user' ||
      type == 'enterprise' && subject != 'enterprise') {
    throw const AiFailure('INVALID_MEMORY');
  }
  final key = memoryText(body['semanticKey'], max: 120);
  if (!RegExp(r'^[a-zA-Z0-9_.:-]+$').hasMatch(key)) {
    throw const AiFailure('INVALID_MEMORY');
  }
  final until = body['validUntil'];
  if (until is String &&
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(until) &&
      DateTime.tryParse(until)?.toIso8601String().substring(0, 10) != until) {
    throw const AiFailure('INVALID_MEMORY');
  }
  if (until != null &&
      (until is! String ||
          DateTime.tryParse(until) == null ||
          until.length > 40)) {
    throw const AiFailure('INVALID_MEMORY');
  }
  final permissions = body['permissions'] ?? <String>[];
  if (permissions is! List ||
      permissions.any((p) => !businessPermissions.containsKey(p))) {
    throw const AiFailure('INVALID_MEMORY');
  }
  return {
    ...body,
    'subjectId': memoryText(body['subjectId'], max: 128),
    'semanticKey': key,
    'title': memoryText(body['title'], max: 160),
    'content': memoryText(body['content']),
    'permissions': {
      ...permissions.cast<String>(),
      'memory',
      if (subject == 'customer') 'customers',
      if (subject == 'customer') 'notes',
      if (subject == 'product') 'products',
    }.toList()..sort(),
  };
}

String memoryNormalized(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
Json decodeMemory(Json row) =>
    {
        ...row,
        'permissions': jsonDecode(row['permissions_json'] as String),
        'origin': jsonDecode(row['origin_json'] as String),
      }
      ..remove('permissions_json')
      ..remove('origin_json');
