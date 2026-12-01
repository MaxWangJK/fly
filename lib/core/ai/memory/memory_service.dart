import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../../local_service/business_read_repository.dart';
import '../../chat/chat_platform.dart';
import '../ai_repository.dart';
import '../ai_types.dart';
import '../business/business_access.dart';
import 'memory_repository.dart';
import 'memory_types.dart';

/// The only memory writer. The model never receives this interface or SQL.
class MemoryService {
  MemoryService(this.ai, this.business) : repository = MemoryRepository(ai);
  final AiRepository ai;
  final BusinessAccess business;
  final MemoryRepository repository;
  String get now => DateTime.now().toUtc().toIso8601String();
  Future<Json> identity() async {
    final s = await business.settings();
    return {
      'workspace': s['workspaceId'] as String,
      'user': s['localUserId'] as String,
    };
  }

  Future<Json> subjects(Json body) async {
    memoryKeys(body, {'kind', 'query'});
    final kind = body['kind'];
    if (!{'customer', 'product'}.contains(kind)) {
      throw const AiFailure('INVALID_MEMORY');
    }
    final table = kind == 'customer' ? 'customers' : 'products';
    final query = memoryText(
      body['query'] ?? '',
      max: 160,
      empty: true,
    ).replaceAll('\\', '\\\\').replaceAll('%', '\\%').replaceAll('_', '\\_');
    return {
      'items': await ai.rows(
        "SELECT id,name FROM $table WHERE deleted_at IS NULL AND name LIKE ? ESCAPE '\\' ORDER BY updated_at DESC,id LIMIT 50",
        ['%$query%'],
      ),
    };
  }

  Future<Json> settings() async {
    final row = await ai.one(
      "SELECT json FROM ai_settings WHERE id='memory.v1'",
    );
    return row == null
        ? {'enabled': true, 'updateOnUse': false}
        : jsonDecode(row['json'] as String) as Json;
  }

  Future<Json> configure(Json body) async {
    memoryKeys(body, {'enabled', 'updateOnUse'});
    if (body.values.any((v) => v is! bool)) {
      throw const AiFailure('INVALID_MEMORY');
    }
    final value = {...await settings(), ...body};
    await ai.execute(
      "INSERT INTO ai_settings(id,json) VALUES('memory.v1',?) ON CONFLICT(id) DO UPDATE SET json=excluded.json",
      [jsonEncode(value)],
    );
    return value;
  }

  Future<void> requireEnabled() async {
    if ((await settings())['enabled'] != true) {
      throw const AiFailure('MEMORY_DISABLED');
    }
  }

  Future<void> subject(String kind, String id) async {
    final identity = await this.identity();
    if (kind == 'user' || kind == 'enterprise') {
      if (id != (kind == 'user' ? identity['user'] : identity['workspace'])) {
        throw const AiFailure('MEMORY_SUBJECT_INVALID');
      }
      return;
    }
    if (!{'customer', 'product'}.contains(kind)) {
      throw const AiFailure('MEMORY_SUBJECT_INVALID');
    }
    final table = kind == 'customer' ? 'customers' : 'products';
    if (await ai.one(
          'SELECT id FROM $table WHERE id=? AND deleted_at IS NULL',
          [id],
        ) ==
        null) {
      throw const AiFailure('MEMORY_SUBJECT_INVALID');
    }
  }

  Future<Json> item(String id) async {
    final who = await identity();
    final row = await ai.one(
      'SELECT * FROM memory_items WHERE id=? AND workspace_id=? AND user_id=?',
      [id, who['workspace'] as String, who['user'] as String],
    );
    if (row == null) throw const AiFailure('NOT_FOUND');
    return decodeMemory(row);
  }

  Future<List<Json>> sources(String id) async => [
    for (final r in await ai.rows(
      'SELECT json FROM memory_sources WHERE memory_id=? ORDER BY source_key',
      [id],
    ))
      jsonDecode(r['json'] as String) as Json,
  ];
  Future<Json> detail(String id) async {
    final row = await item(id);
    return {
      ...row,
      'sources': await sources(id),
      'freshness': await freshness(row),
      'revisions': await ai.rows(
        'SELECT version,reason,actor,created_at,snapshot_json FROM memory_revisions WHERE memory_id=? ORDER BY version DESC',
        [id],
      ),
    };
  }

  Future<Json> list(Json body) async {
    memoryKeys(body, {
      'type',
      'subjectType',
      'subjectId',
      'confirmation',
      'lifecycle',
      'query',
      'limit',
      'offset',
    });
    final limit = body['limit'] ?? 30, offset = body['offset'] ?? 0;
    if (limit is! int ||
        limit < 1 ||
        limit > 50 ||
        offset is! int ||
        offset < 0 ||
        offset > 100000) {
      throw const AiFailure('INVALID_MEMORY');
    }
    final who = await identity();
    final clauses = <String>[
      'workspace_id=?',
      'user_id=?',
      if (body['lifecycle'] != 'deleted') "lifecycle!='deleted'",
    ];
    final args = <String>[who['workspace'] as String, who['user'] as String];
    for (final entry in {
      'type': 'type',
      'subjectType': 'subject_type',
      'subjectId': 'subject_id',
      'confirmation': 'confirmation',
      'lifecycle': 'lifecycle',
    }.entries) {
      if (body[entry.key] != null) {
        clauses.add('${entry.value}=?');
        args.add(memoryText(body[entry.key], max: 128));
      }
    }
    if (body['query'] != null) {
      final query = memoryText(
        body['query'],
        max: 200,
        empty: true,
      ).replaceAll('\\', '\\\\').replaceAll('%', '\\%').replaceAll('_', '\\_');
      clauses.add("(title LIKE ? ESCAPE '\\' OR content LIKE ? ESCAPE '\\')");
      args.addAll(['%$query%', '%$query%']);
    }
    final where = clauses.join(' AND ');
    final rows = await ai.rows(
      'SELECT * FROM memory_items WHERE $where ORDER BY pinned DESC,updated_at DESC,id LIMIT ? OFFSET ?',
      [...args, '$limit', '$offset'],
    );
    final cache = <String, Json>{};
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    final names = <String, String>{};
    for (final kind in ['customer', 'product']) {
      final ids = rows
          .where((r) => r['subject_type'] == kind)
          .map((r) => r['subject_id'] as String)
          .toSet()
          .toList();
      if (ids.isEmpty) {
        continue;
      }
      final markers = List.filled(ids.length, '?').join(',');
      final table = kind == 'customer' ? 'customers' : 'products';
      for (final object in await ai.rows(
        'SELECT id,name FROM $table WHERE id IN ($markers)',
        ids,
      )) {
        names['$kind/${object['id']}'] = object['name'] as String;
      }
    }
    return {
      'items': [
        for (final r in rows)
          {
            ...decodeMemory(r),
            'subjectName': names['${r['subject_type']}/${r['subject_id']}'],
            'freshness': await freshness(
              decodeMemory(r),
              cache: cache,
              deadline: deadline,
            ),
          },
      ],
      'total': (await ai.one(
        'SELECT COUNT(*) AS n FROM memory_items WHERE $where',
        args,
      ))!['n'],
      'limit': limit,
      'offset': offset,
    };
  }

  Future<String> freshness(
    Json memory, {
    Map<String, Json>? cache,
    Set<String>? visited,
    DateTime? deadline,
  }) async {
    deadline ??= DateTime.now().add(const Duration(seconds: 10));
    if (!deadline.isAfter(DateTime.now())) return 'source_unverified';
    final seen = {...?visited};
    if (seen.length >= 8 || !seen.add(memory['id'] as String)) {
      return 'source_unverified';
    }
    if (memory['lifecycle'] != 'active') return memory['lifecycle'] as String;
    if (memory['valid_until'] != null) {
      final value = memory['valid_until'] as String,
          parsed = DateTime.parse(value);
      final expiry = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)
          ? DateTime(parsed.year, parsed.month, parsed.day + 1)
          : parsed;
      if (!expiry.isAfter(DateTime.now())) return 'expired';
    }
    try {
      await subject(
        memory['subject_type'] as String,
        memory['subject_id'] as String,
      );
    } on AiFailure {
      return 'source_deleted';
    }
    final disputed = await ai.one(
      "SELECT id FROM memory_items WHERE workspace_id=? AND user_id=? AND subject_type=? AND subject_id=? AND type=? AND semantic_key=? AND lifecycle='active' AND confirmation='disputed' LIMIT 1",
      [
        memory['workspace_id'] as String,
        memory['user_id'] as String,
        memory['subject_type'] as String,
        memory['subject_id'] as String,
        memory['type'] as String,
        memory['semantic_key'] as String,
      ],
    );
    if (disputed != null) return 'conflict';
    final origin = memory['origin'] as Json;
    final refs = await sources(memory['id'] as String);
    if (origin['manual'] == true &&
        !refs.any((r) => (r['source'] as Json)['module'] == 'chat')) {
      return 'current';
    }
    for (final dependency
        in (origin['memoryRefs'] as List? ?? []).cast<Json>()) {
      try {
        final parent = await item(dependency['id'] as String);
        if (parent['version'] != dependency['version'] ||
            parent['confirmation'] != 'confirmed' ||
            await freshness(
                  parent,
                  cache: cache,
                  visited: seen,
                  deadline: deadline,
                ) !=
                'current') {
          return 'source_changed';
        }
      } catch (_) {
        return 'source_changed';
      }
    }
    if (refs.isEmpty) return 'source_missing';
    final results = cache ?? <String, Json>{};
    for (final binding in refs) {
      final ref = binding['source'] as Json;
      if (ref['module'] == 'chat') {
        final current = await ai.one(
          "SELECT m.revision,m.fingerprint,c.customer_id,c.workspace_id,c.user_id,c.platform,c.account_scope,c.identity,c.binding_version FROM chat_messages m JOIN chat_conversations c ON c.id=m.conversation_id WHERE m.id=? AND m.lifecycle!='deleted' AND c.blocked=0",
          [ref['id'] as String],
        );
        if (current == null ||
            current['revision'] != ref['version'] ||
            current['fingerprint'] != ref['fingerprint'] ||
            current['customer_id'] != memory['subject_id'] ||
            current['workspace_id'] != memory['workspace_id'] ||
            current['user_id'] != memory['user_id']) {
          return 'source_changed';
        }
        try {
          final key = chatBindingKey(
            current['platform'],
            current['account_scope'] as String,
            current['identity'] as String,
          );
          final row = await ai.one(
            'SELECT value FROM app_settings WHERE key=?',
            [key],
          );
          if (row == null) {
            return 'source_changed';
          }
          final bound = jsonDecode(row['value'] as String) as Json;
          if (bound['customerId'] != current['customer_id'] ||
              bound['version'] != current['binding_version']) {
            return 'source_changed';
          }
        } catch (_) {
          return 'source_changed';
        }
        continue;
      }
      final call = binding['call'] as Json;
      final key = jsonEncode(call);
      Json result;
      try {
        final remaining = deadline.difference(DateTime.now());
        if (remaining <= Duration.zero) return 'source_unverified';
        result = results[key] ??= await business.service
            .readForAi(
              call['tool'] as String,
              call['parameters'] as Json,
              DateTime.now(),
            )
            .timeout(
              remaining < const Duration(seconds: 3)
                  ? remaining
                  : const Duration(seconds: 3),
            );
      } catch (_) {
        return 'source_unverified';
      }
      final current = (result['sources'] as List)
          .cast<Json>()
          .where((s) => s['module'] == ref['module'] && s['id'] == ref['id'])
          .firstOrNull;
      if (current == null || current['fingerprint'] != ref['fingerprint']) {
        return 'source_changed';
      }
    }
    return 'current';
  }

  Future<void> revision(Json old, String reason, String actor) async {
    await ai.execute(
      'INSERT OR IGNORE INTO memory_revisions(memory_id,version,snapshot_json,reason,actor,created_at) VALUES(?,?,?,?,?,?)',
      [
        old['id'],
        old['version'],
        jsonEncode({...old, 'sources': await sources(old['id'] as String)}),
        reason,
        actor,
        now,
      ],
    );
  }

  Future<Json> insert(
    Json draft, {
    required String confirmation,
    required Json origin,
    required List<Json> refs,
  }) async {
    await subject(draft['subjectType'] as String, draft['subjectId'] as String);
    final who = await identity(), id = const Uuid().v4();
    await ai.execute(
      '''INSERT INTO memory_items(id,workspace_id,user_id,type,subject_type,subject_id,semantic_key,title,content,knowledge_type,confirmation,lifecycle,version,valid_until,permissions_json,origin_json,created_at,updated_at)
      VALUES(?,?,?,?,?,?,?,?,?,?,?,'active',1,?,?,?,?,?)''',
      [
        id,
        who['workspace'],
        who['user'],
        draft['type'],
        draft['subjectType'],
        draft['subjectId'],
        draft['semanticKey'],
        draft['title'],
        draft['content'],
        draft['knowledgeType'],
        confirmation,
        draft['validUntil'],
        jsonEncode(draft['permissions']),
        jsonEncode(origin),
        now,
        now,
      ],
    );
    for (final ref in refs) {
      await addSource(id, ref);
    }
    await revision(
      await item(id),
      'created',
      origin['manual'] == true ? 'user' : 'model',
    );
    return {'id': id, 'version': 1};
  }

  Future<void> addSource(String id, Json ref) => ai.execute(
    'INSERT OR REPLACE INTO memory_sources(memory_id,source_key,json) VALUES(?,?,?)',
    [
      id,
      BusinessReadRepository.fingerprint([
        ref['call'],
        (ref['source'] as Json)['module'],
        (ref['source'] as Json)['id'],
      ]),
      jsonEncode(ref),
    ],
  );
  Future<Json> mutate(
    Json body,
  ) => repository.command('memory.mutate', body, () async {
    memoryKeys(body, {
      'commandId',
      'action',
      'id',
      'expectedVersion',
      'draft',
      'permanent',
      'confirmed',
      'reason',
      'replaces',
    });
    final action = body['action'];
    if (action == 'create') {
      await requireEnabled();
      final draft = memoryDraft((body['draft'] as Map).cast<String, dynamic>());
      final who = await identity();
      final existing = await ai.rows(
        "SELECT content FROM memory_items WHERE workspace_id=? AND user_id=? AND subject_type=? AND subject_id=? AND type=? AND semantic_key=? AND lifecycle='active' AND confirmation NOT IN ('rejected','superseded')",
        [
          who['workspace'] as String,
          who['user'] as String,
          draft['subjectType'] as String,
          draft['subjectId'] as String,
          draft['type'] as String,
          draft['semanticKey'] as String,
        ],
      );
      return insert(
        draft,
        confirmation:
            existing.any(
              (r) =>
                  memoryNormalized(r['content'] as String) !=
                  memoryNormalized(draft['content'] as String),
            )
            ? 'disputed'
            : 'confirmed',
        origin: {'manual': true, 'assertedAt': now},
        refs: [],
      );
    }
    final old = await item(memoryText(body['id'], max: 128));
    if (action == 'confirm' && old['confirmation'] == 'disputed') {
      throw const AiFailure('MEMORY_CONFLICT_REQUIRES_RESOLUTION');
    }
    if (body['expectedVersion'] != old['version']) {
      throw const AiFailure('MEMORY_VERSION_CONFLICT');
    }
    final id = old['id'] as String, version = (old['version'] as int) + 1;
    if (action == 'delete') {
      if (body['confirmed'] != true) {
        throw const AiFailure('MEMORY_CONFIRMATION_REQUIRED');
      }
      final suppression = await suppressionFor(old, await sources(id));
      final who = await identity();
      await ai.execute(
        'INSERT OR IGNORE INTO memory_suppressions(hash,workspace_id,user_id,created_at) VALUES(?,?,?,?)',
        [suppression, who['workspace'], who['user'], now],
      );
      if (body['permanent'] == true) {
        await ai.execute('DELETE FROM memory_items WHERE id=?', [id]);
        // No independent cache stores memory bodies. Invalidate all scoped
        // manifests; historical AI jobs remain separately user-managed.
        await ai.execute(
          'DELETE FROM memory_update_states WHERE workspace_id=? AND user_id=? AND subject_type=? AND subject_id=?',
          [
            who['workspace'],
            who['user'],
            old['subject_type'],
            old['subject_id'],
          ],
        );
      } else {
        await revision(old, 'deleted', 'user');
        await ai.execute(
          "UPDATE memory_items SET lifecycle='deleted',version=?,updated_at=? WHERE id=?",
          [version, now, id],
        );
      }
      return {
        'id': id,
        'version': version,
        'deleted': true,
        'permanent': body['permanent'] == true,
      };
    }
    if (action == 'reject') {
      final who = await identity();
      await ai.execute(
        'INSERT OR IGNORE INTO memory_suppressions(hash,workspace_id,user_id,created_at) VALUES(?,?,?,?)',
        [
          await suppressionFor(old, await sources(id)),
          who['workspace'],
          who['user'],
          now,
        ],
      );
    }
    await revision(
      old,
      body['reason'] is String
          ? memoryText(body['reason'], max: 300)
          : '$action',
      'user',
    );
    if (action == 'resolve') {
      if (body['confirmed'] != true || body['replaces'] is! List) {
        throw const AiFailure('MEMORY_CONFIRMATION_REQUIRED');
      }
      final who = await identity();
      final others = await ai.rows(
        "SELECT id,version FROM memory_items WHERE workspace_id=? AND user_id=? AND subject_type=? AND subject_id=? AND type=? AND semantic_key=? AND lifecycle='active' AND id!=? AND confirmation NOT IN ('rejected','superseded')",
        [
          who['workspace'] as String,
          who['user'] as String,
          old['subject_type'] as String,
          old['subject_id'] as String,
          old['type'] as String,
          old['semantic_key'] as String,
          id,
        ],
      );
      final supplied = body['replaces'] as List;
      if (others.length != supplied.length ||
          others.any(
            (o) => !supplied.any(
              (s) =>
                  s is Map &&
                  s['id'] == o['id'] &&
                  s['version'] == o['version'],
            ),
          )) {
        throw const AiFailure('MEMORY_VERSION_CONFLICT');
      }
      for (final other in others) {
        await revision(
          await item(other['id'] as String),
          'superseded by explicit user resolution',
          'user',
        );
        await ai.execute(
          "UPDATE memory_items SET confirmation='superseded',lifecycle='archived',version=version+1,updated_at=? WHERE id=?",
          [now, other['id']],
        );
      }
      await ai.execute(
        "UPDATE memory_items SET confirmation='confirmed',version=?,updated_at=? WHERE id=?",
        [version, now, id],
      );
      return {'id': id, 'version': version};
    }
    if (action == 'edit') {
      final draft = memoryDraft((body['draft'] as Map).cast<String, dynamic>());
      if (draft['subjectType'] != old['subject_type'] ||
          draft['subjectId'] != old['subject_id'] ||
          draft['type'] != old['type']) {
        throw const AiFailure('MEMORY_SUBJECT_INVALID');
      }
      final permissions = {
        ...(old['permissions'] as List).cast<String>(),
        ...(draft['permissions'] as List).cast<String>(),
      }.toList()..sort();
      final who = await identity();
      final conflicts = await ai.rows(
        "SELECT content FROM memory_items WHERE workspace_id=? AND user_id=? AND subject_type=? AND subject_id=? AND type=? AND semantic_key=? AND lifecycle='active' AND id!=? AND confirmation NOT IN ('rejected','superseded')",
        [
          who['workspace'],
          who['user'],
          old['subject_type'],
          old['subject_id'],
          old['type'],
          draft['semanticKey'],
          id,
        ],
      );
      final confirmation =
          conflicts.any(
            (r) =>
                memoryNormalized(r['content'] as String) !=
                memoryNormalized(draft['content'] as String),
          )
          ? 'disputed'
          : 'confirmed';
      await ai.execute(
        '''UPDATE memory_items SET semantic_key=?,title=?,content=?,knowledge_type=?,valid_until=?,permissions_json=?,origin_json=?,confirmation=?,lifecycle='active',version=?,updated_at=? WHERE id=?''',
        [
          draft['semanticKey'],
          draft['title'],
          draft['content'],
          draft['knowledgeType'],
          draft['validUntil'],
          jsonEncode(permissions),
          jsonEncode({
            ...old['origin'] as Json,
            'manual': true,
            'assertedAt': now,
          }),
          confirmation,
          version,
          now,
          id,
        ],
      );
    } else {
      final assignments = switch (action) {
        'confirm' => "confirmation='confirmed'",
        'reject' => "confirmation='rejected'",
        'lock' => 'locked=1',
        'unlock' => 'locked=0',
        'pin' => 'pinned=1',
        'unpin' => 'pinned=0',
        'stale' => "lifecycle='stale'",
        'archive' => "lifecycle='archived'",
        'restore' => "lifecycle='active'",
        _ => throw const AiFailure('INVALID_MEMORY'),
      };
      // Confirming source-derived content never marks stale evidence as current.
      await ai.execute(
        'UPDATE memory_items SET $assignments,version=?,updated_at=? WHERE id=?',
        [version, now, id],
      );
    }
    return {'id': id, 'version': version};
  });
  Future<String> suppressionFor(Json row, List<Json> refs) async {
    final who = await identity();
    return BusinessReadRepository.fingerprint([
      who,
      row['type'],
      row['subject_type'],
      row['subject_id'],
      row['semantic_key'],
      // Rephrasing the same predicate/evidence must not defeat suppression.
      refs.map((r) => jsonEncode(r['source'])).toList()..sort(),
    ]);
  }

  Future<Json> clearScope(Json body) =>
      repository.command('memory.clear', body, () async {
        memoryKeys(body, {
          'commandId',
          'subjectType',
          'subjectId',
          'type',
          'confirmed',
        });
        if (body['confirmed'] != true) {
          throw const AiFailure('MEMORY_CONFIRMATION_REQUIRED');
        }
        final who = await identity(),
            kind = memoryText(body['subjectType'], max: 20),
            subjectId = memoryText(body['subjectId'], max: 128);
        if (!{'user', 'customer', 'product', 'enterprise'}.contains(kind)) {
          throw const AiFailure('INVALID_MEMORY');
        }
        final args = <String>[
          who['workspace'] as String,
          who['user'] as String,
          kind,
          subjectId,
        ];
        var where =
            'workspace_id=? AND user_id=? AND subject_type=? AND subject_id=?';
        if (body['type'] != null) {
          where += ' AND type=?';
          args.add(memoryText(body['type'], max: 30));
        }
        final rows = await ai.rows(
          'SELECT * FROM memory_items WHERE $where LIMIT 500',
          args,
        );
        for (final raw in rows) {
          final row = decodeMemory(raw), id = row['id'] as String;
          await ai.execute(
            'INSERT OR IGNORE INTO memory_suppressions(hash,workspace_id,user_id,created_at) VALUES(?,?,?,?)',
            [
              await suppressionFor(row, await sources(id)),
              who['workspace'],
              who['user'],
              now,
            ],
          );
          await ai.execute('DELETE FROM memory_items WHERE id=?', [id]);
        }
        await ai.execute(
          'DELETE FROM memory_update_states WHERE workspace_id=? AND user_id=? AND subject_type=? AND subject_id=?',
          args.take(4).toList(),
        );
        return {
          'deleted': rows.length,
          'ids': rows.map((r) => r['id']).toList(),
          'remaining': (await ai.one(
            'SELECT COUNT(*) AS n FROM memory_items WHERE $where',
            args,
          ))!['n'],
        };
      });
}
