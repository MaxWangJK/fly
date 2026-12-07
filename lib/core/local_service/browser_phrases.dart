import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../ai/ai_core.dart' show validateAiId;
import '../ai/ai_repository.dart';
import '../ai/ai_types.dart';
import '../ai/memory/memory_types.dart';
import '../chat/chat_repository.dart';
import 'browser_bridge.dart';
import 'browser_phrase_folders.dart';

const phraseVariables = {
  'customerName',
  'companyName',
  'productName',
  'userName',
  'userCompany',
  'selectedBusinessInfo',
};
const phraseCategories = [
  'introduction',
  'purchasing_contact',
  'product_introduction',
  'needs',
  'specifications',
  'quotation',
  'quote_followup',
  'sample',
  'negotiation',
  'payment',
  'production',
  'shipping',
  'relationship',
  'holiday',
  'after_sales',
];
const _examples = [
  {
    'id': 'builtin-intro',
    'title': 'A clear introduction',
    'category': 'introduction',
    'language': 'English',
    'text': 'Hello {{customerName}}, I am {{userName}} from {{userCompany}}. May I ask who handles purchasing for {{productName}}?',
    'favorite': false,
  },
  {
    'id': 'builtin-spec',
    'title': 'Confirm specifications',
    'category': 'specifications',
    'language': 'English',
    'text': 'Thank you, {{customerName}}. Could you confirm the required specifications and quantity for {{productName}}?',
    'favorite': false,
  },
  {
    'id': 'builtin-quote',
    'title': 'A useful follow-up',
    'category': 'quote_followup',
    'language': 'English',
    'text': 'Hello {{customerName}}, have you had a chance to review the details? Please let me know which specifications or commercial terms still need clarification.',
    'favorite': false,
  },
  {
    'id': 'builtin-payment',
    'title': 'Payment status',
    'category': 'payment',
    'language': 'English',
    'text': 'Hello {{customerName}}, could you share an update on the payment status? Please let us know if you need any documents from our side.',
    'favorite': false,
  },
];

/// Shared local templates in the existing Service settings, not AI memories.
/// They are never automatically injected into any prompt or outbound message.
final class BrowserPhrases {
  BrowserPhrases(this.repository, this.bridge);
  final AiRepository repository;
  final BrowserBridge bridge;
  static const key = 'business.phrases.v1';
  static const views = {
    'list',
    'get',
    'render',
    'mutate',
    'folders_list',
    'folders_mutate',
  };
  void checkScope(Object? view, String extension, String profile) {
    if (!views.contains(view)) throw const AiFailure('PHRASE_INVALID');
    bridge.requireScope(extension, profile, 'phrases.read');
    if (view == 'mutate' || view == 'folders_mutate') {
      bridge.requireScope(extension, profile, 'phrases.write');
    }
  }

  Future<List<Json>> _items() async {
    final row = await repository.one(
      'SELECT value FROM app_settings WHERE key=?',
      [key],
    );
    return row == null
        ? [
            for (final e in _examples)
              {...e, 'version': 1, 'sort': 0, 'builtin': true},
          ]
        : (jsonDecode(row['value'] as String) as List).cast<Json>();
  }

  List<String> requiredVariables(String text) {
    final variables = RegExp(r'\{\{([A-Za-z][A-Za-z0-9]*)\}\}')
        .allMatches(text)
        .map((m) => m.group(1)!)
        .toSet();
    if (!variables.every(phraseVariables.contains) ||
        text
            .replaceAll(RegExp(r'\{\{([A-Za-z][A-Za-z0-9]*)\}\}'), '')
            .contains(RegExp(r'\{\{|\}\}')) ||
        text.contains(RegExp(r'<%|\$\{'))) {
      throw const AiFailure('PHRASE_VARIABLE_INVALID');
    }
    return variables.toList();
  }

  Future<Json> handle(Json args, String extension, String profile) async {
    memoryKeys(args, {'view', 'payload'});
    final view = args['view'];
    checkScope(view, extension, profile);
    final body = (args['payload'] as Map? ?? {}).cast<String, dynamic>();
    final grant = bridge.grantRevision(extension, profile);
    void check() {
      checkScope(view, extension, profile);
      if (grant != bridge.grantRevision(extension, profile)) {
        throw const AiFailure('PHRASE_PERMISSION_CHANGED');
      }
    }

    if (view == 'folders_list' || view == 'folders_mutate') {
      return BrowserPhraseFolders(repository)
          .handle(view as String, body, () async => check());
    }
    if (view == 'mutate') {
      return repository.database.transaction(() async {
        memoryKeys(body, {
          'commandId',
          'action',
          'id',
          'expectedVersion',
          'draft',
          'confirmed',
        });
        if (body['confirmed'] != true) {
          throw const AiFailure('PHRASE_CONFIRM_REQUIRED');
        }
        final command = memoryText(body['commandId'], max: 40);
        validateAiId(command);
        final hash = chatHash([extension, profile, body]);
        final receipt = await repository.one(
          'SELECT request_hash,operation,result_json FROM service_commands WHERE command_id=?',
          [command],
        );
        if (receipt != null) {
          if (receipt['operation'] != 'phrases.mutate' ||
              receipt['request_hash'] != hash) {
            throw const AiFailure('REQUEST_ID_REUSED');
          }
          check();
          return (jsonDecode(receipt['result_json'] as String) as Map)
              .cast<String, dynamic>();
        }
        final items = await _items(), action = body['action'];
        if (!{'create', 'edit', 'delete'}.contains(action)) {
          throw const AiFailure('PHRASE_INVALID');
        }
        final existing = items.where((p) => p['id'] == body['id']).firstOrNull;
        if (action != 'create' &&
            (existing == null ||
                existing['version'] != body['expectedVersion'])) {
          throw const AiFailure('PHRASE_VERSION_CONFLICT');
        }
        Json result;
        if (action == 'delete') {
          items.remove(existing);
          result = {'id': existing!['id'], 'deleted': true};
        } else {
          final draft = (body['draft'] as Map? ?? {}).cast<String, dynamic>();
          memoryKeys(draft, {
            'title',
            'category',
            'language',
            'text',
            'favorite',
            'sort',
          });
          final text = memoryText(draft['text'], max: 3000);
          requiredVariables(text);
          final category = memoryText(
            draft['category'] ?? 'introduction',
            max: 80,
          );
          final sort = draft['sort'] ?? 0;
          if (sort is! int || sort < 0 || sort > 100000) {
            throw const AiFailure('PHRASE_INVALID');
          }
          result = {
            'id': existing?['id'] ?? const Uuid().v4(),
            'version': (existing?['version'] as int? ?? 0) + 1,
            'title': memoryText(draft['title'], max: 120),
            'category': category,
            'language': memoryText(draft['language'] ?? 'English', max: 40),
            'text': text,
            'favorite': draft['favorite'] == true,
            'sort': sort,
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
            'builtin': false,
          };
          if (existing != null) items.remove(existing);
          items.add(result);
        }
        final json = jsonEncode(items);
        if (items.length > 200 || utf8.encode(json).length > 512 * 1024) {
          throw const AiFailure('PHRASE_STORAGE_LIMIT');
        }
        check();
        await repository.execute(
          'INSERT INTO app_settings(key,value,updated_at) VALUES(?,?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value,updated_at=excluded.updated_at',
          [key, json, DateTime.now().millisecondsSinceEpoch ~/ 1000],
        );
        await repository.execute(
          'INSERT INTO service_commands(command_id,request_hash,operation,result_json,created_at) VALUES(?,?,?,?,?)',
          [
            command,
            hash,
            'phrases.mutate',
            jsonEncode(result),
            DateTime.now().millisecondsSinceEpoch ~/ 1000,
          ],
        );
        return result;
      });
    }
    final items = await _items();
    if (view == 'list') {
      memoryKeys(body, {'query', 'category', 'favoritesOnly', 'offset'});
      final query = memoryText(
            body['query'] ?? '',
            max: 120,
            empty: true,
          ).toLowerCase(),
          offset = body['offset'] ?? 0;
      if (offset is! int || offset < 0 || offset > 100000) {
        throw const AiFailure('PHRASE_INVALID');
      }
      final selected =
          items
              .where(
                (p) =>
                    (body['category'] == null ||
                        p['category'] == body['category']) &&
                    (body['favoritesOnly'] != true || p['favorite'] == true) &&
                    ('${p['title']} ${p['text']}'.toLowerCase().contains(
                      query,
                    )),
              )
              .toList()
            ..sort((a, b) {
              final order = (a['sort'] as int).compareTo(b['sort'] as int);
              return order != 0
                  ? order
                  : (a['title'] as String).compareTo(b['title'] as String);
            });
      final page = selected.skip(offset).take(20).toList();
      check();
      return {
        'items': [
          for (final p in page)
            {
              for (final k in [
                'id',
                'version',
                'title',
                'category',
                'language',
                'favorite',
                'sort',
                'builtin',
              ])
                k: p[k],
              'excerpt': (p['text'] as String).substring(
                0,
                (p['text'] as String).length.clamp(0, 100),
              ),
            },
        ],
        'categories': {
          ...phraseCategories,
          ...items.map((p) => p['category'] as String),
        }.toList(),
        'total': selected.length,
        'nextOffset': offset + page.length < selected.length
            ? offset + page.length
            : null,
      };
    }
    memoryKeys(
      body,
      view == 'render' ? {'id', 'expectedVersion', 'variables'} : {'id'},
    );
    final item = items.where((p) => p['id'] == body['id']).firstOrNull;
    if (item == null) throw const AiFailure('PHRASE_NOT_FOUND');
    final required = requiredVariables(item['text'] as String);
    if (view == 'get') {
      check();
      return {...item, 'requiredVariables': required};
    }
    if (item['version'] != body['expectedVersion']) {
      throw const AiFailure('PHRASE_VERSION_CONFLICT');
    }
    final values = (body['variables'] as Map? ?? {}).cast<String, dynamic>();
    memoryKeys(values, phraseVariables);
    for (final v in values.values) {
      memoryText(v, max: 300);
    }
    final missing = required
        .where((k) => (values[k] as String? ?? '').trim().isEmpty)
        .toList();
    check();
    return {
      'id': item['id'],
      'version': item['version'],
      'missingVariables': missing,
      'text': missing.isNotEmpty
          ? null
          : (item['text'] as String).replaceAllMapped(
              RegExp(r'\{\{([A-Za-z][A-Za-z0-9]*)\}\}'),
              (m) => values[m.group(1)] as String,
            ),
      'requiresReview': true,
      'sent': 'unknown',
    };
  }
}
