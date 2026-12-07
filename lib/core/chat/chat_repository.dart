import 'chat_platform.dart';

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../ai/ai_repository.dart';
import '../ai/ai_types.dart';
import '../ai/memory/memory_types.dart';

String chatHash(Object? value) =>
    sha256.convert(utf8.encode(jsonEncode(value))).toString();
String get chatNow => DateTime.now().toUtc().toIso8601String();
Json chatJson(Object? value) {
  if (value is! Map<String, dynamic>) throw const AiFailure('CHAT_INVALID');
  return value;
}

/// Explicit unknowns survive normalization. No guessed sender, date or direction.
Json normalizeChatMessage(Json input) {
  memoryKeys(input, {
    'platformMessageId',
    'sourceId',
    'rawText',
    'senderIdentity',
    'direction',
    'timestamp',
    'timestampPrecision',
    'observedOrder',
    'messageType',
    'replyReference',
    'attachmentMetadata',
    'lifecycleStatus',
  });
  memoryText(input['rawText'], max: 8000, empty: true);
  final raw = input['rawText'] as String;
  final direction = input['direction'] ?? 'unknown';
  final precision = input['timestampPrecision'] ?? 'unknown';
  final timestamp = input['timestamp'];
  final order = input['observedOrder'];
  final lifecycle = input['lifecycleStatus'] ?? 'active';
  if (timestamp is String &&
      !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(timestamp)) {
    throw const AiFailure('CHAT_TIMESTAMP_ZONE_REQUIRED');
  }
  if (!{'incoming', 'outgoing', 'unknown', 'system'}.contains(direction) ||
      !{
        'unknown',
        'day',
        'minute',
        'second',
        'millisecond',
      }.contains(precision) ||
      !{'active', 'retracted'}.contains(lifecycle) ||
      timestamp != null &&
          (timestamp is! String ||
              DateTime.tryParse(timestamp) == null ||
              precision == 'unknown') ||
      timestamp == null && precision != 'unknown' ||
      order is! int ||
      order < 0 ||
      order > 1000000) {
    throw const AiFailure('CHAT_INVALID');
  }
  String? optional(String key, int max) =>
      input[key] == null ? null : memoryText(input[key], max: max);
  final attachments = input['attachmentMetadata'] ?? <dynamic>[];
  if (attachments is! List ||
      attachments.length > 10 ||
      utf8.encode(jsonEncode(attachments)).length > 2000 ||
      attachments.any(
        (a) =>
            a is! Map ||
            a.keys.any(
              (k) => !{'name', 'mime', 'size', 'available'}.contains(k),
            ) ||
            a.values.any(
              (v) => v != null && v is! String && v is! int && v is! bool,
            ),
      )) {
    throw const AiFailure('CHAT_INVALID');
  }
  return {
    'platformMessageId': optional('platformMessageId', 250),
    'sourceId': optional('sourceId', 200),
    'rawText': raw,
    'senderIdentity': optional('senderIdentity', 250),
    'direction': direction,
    'timestamp': timestamp,
    'timestampPrecision': precision,
    'observedOrder': order,
    'messageType': optional('messageType', 40) ?? 'text',
    'replyReference': optional('replyReference', 250),
    'attachmentMetadata': attachments,
    'lifecycleStatus': lifecycle,
  };
}

/// All SQL stays on the existing Service executor, with receipt and data in one
/// transaction. Capture and analysis checkpoints deliberately have no shared cursor.
final class ChatRepository {
  const ChatRepository(this.ai);
  final AiRepository ai;

  Future<Json> conversation({
    String platform = 'whatsapp',
    required String workspace,
    required String user,
    required String principal,
    required String account,
    required String identity,
    required String? customer,
    required int binding,
  }) => ai.database.transaction(() async {
    platform = chatPlatform(platform);
    var id = chatHash([
      workspace,
      user,
      principal,
      platform,
      account,
      identity,
      customer,
    ]);
    var previous = await ai.one(
      'SELECT * FROM chat_conversations WHERE workspace_id=? AND user_id=? AND principal=? AND platform=? AND account_scope=? AND identity=? AND ${customer == null ? 'customer_id IS NULL' : 'customer_id=?'}',
      [
        workspace,
        user,
        principal,
        platform,
        account,
        identity,
        ?customer,
      ],
    );
    if (previous != null) id = previous['id'] as String;
    if (previous == null && customer != null) {
      previous = await ai.one(
        'SELECT * FROM chat_conversations WHERE workspace_id=? AND user_id=? AND principal=? AND platform=? AND account_scope=? AND identity=? AND customer_id IS NULL',
        [workspace, user, principal, platform, account, identity],
      );
      if (previous != null) {
        id = previous['id'] as String;
        final oldKey =
            'copilot.background.${chatHash([workspace, user, principal, 'prospect:$identity'])}';
        final newKey =
            'copilot.background.${chatHash([workspace, user, principal, customer])}';
        // Keep the original too: a failed/rolled-back promotion must not lose notes.
        await ai.execute(
          'INSERT OR IGNORE INTO app_settings(key,value,updated_at) SELECT ?,value,updated_at FROM app_settings WHERE key=?',
          [newKey, oldKey],
        );

        await ai.execute(
          'UPDATE chat_conversations SET customer_id=?,binding_version=?,version=version+1 WHERE id=?',
          [customer, binding, id],
        );
        previous = await ai.one('SELECT * FROM chat_conversations WHERE id=?', [
          id,
        ]);
      }
    }
    if (previous == null) {
      await ai.execute(
        'INSERT INTO chat_conversations(id,workspace_id,user_id,principal,platform,account_scope,identity,customer_id,binding_version,created_at) VALUES(?,?,?,?,?,?,?,?,?,?)',
        [
          id,
          workspace,
          user,
          principal,
          platform,
          account,
          identity,
          customer,
          binding,
          chatNow,
        ],
      );
    } else if (previous['customer_id'] != customer) {
      // Never silently attach A's saved messages to a newly rebound customer B.
      throw const AiFailure('CHAT_BINDING_CHANGED');
    } else if (previous['binding_version'] != binding) {
      // Reconfirming the same contact/customer can recover its own local history.
      // Another customer has a different conversation; cached jobs still bind
      // the old binding version and must be revalidated/reanalysed.
      await ai.execute(
        'UPDATE chat_conversations SET binding_version=?,version=version+1 WHERE id=?',
        [binding, id],
      );
    }
    return (await ai.one('SELECT * FROM chat_conversations WHERE id=?', [id]))!;
  });

  Future<Json> save(
    Json conversation,
    Json body,
    Future<void> Function() check,
  ) => ai.database.transaction(() async {
    memoryKeys(body, {
      'commandId',
      'messages',
      'sourceType',
      'adapterVersion',
      'anchor',
      'range',
      'confirmed',
      'restoreDeleted',
    });
    final command = memoryText(body['commandId'], max: 40);
    if (!RegExp(r'^[a-f0-9-]{36}$').hasMatch(command) ||
        body['confirmed'] != true) {
      throw const AiFailure('CHAT_CONFIRM_REQUIRED');
    }
    final values = body['messages'];
    if (values is! List ||
        values.isEmpty ||
        values.length > 100 ||
        utf8.encode(jsonEncode(values)).length > 24000) {
      throw const AiFailure('CHAT_BATCH_LIMIT');
    }
    final source = body['sourceType'];
    if (!{'selected', 'rendered', 'manual', 'import'}.contains(source)) {
      throw const AiFailure('CHAT_INVALID');
    }
    final range = memoryText(body['range'], max: 200);
    final adapter = memoryText(body['adapterVersion'], max: 80);
    final cid = conversation['id'] as String;
    final digest = chatHash([cid, body]);
    await check();
    final old = await ai.one('SELECT * FROM chat_capture_sessions WHERE id=?', [
      command,
    ]);
    if (old != null) {
      if (old['request_hash'] != digest) {
        throw const AiFailure('REQUEST_ID_REUSED');
      }
      return jsonDecode(old['json'] as String) as Json;
    }
    final live = (await ai.one('SELECT * FROM chat_conversations WHERE id=?', [
      cid,
    ]))!;
    if (live['blocked'] == 1 && body['restoreDeleted'] != true) {
      throw const AiFailure('CHAT_REIMPORT_CONFIRM_REQUIRED');
    }
    if (body['restoreDeleted'] == true) {
      await ai.execute('UPDATE chat_conversations SET blocked=0 WHERE id=?', [
        cid,
      ]);
    }
    final messages = values
        .map((v) => normalizeChatMessage(chatJson(v)))
        .toList();
    final anchors = <String>[];
    var added = 0, changed = 0, suppressed = 0;
    final checkpoint = await ai.one(
      'SELECT * FROM chat_capture_checkpoints WHERE conversation_id=?',
      [cid],
    );
    final previous = checkpoint == null
        ? null
        : jsonDecode(checkpoint['json'] as String) as Json;
    final knownAnchor = previous?['anchor'];
    var overlapped = false;
    final seen = <String>{};
    for (var index = 0; index < messages.length; index++) {
      final message = messages[index];
      final platformId = message['platformMessageId'];
      // No text-only deduplication. Stable import/DOM source IDs include occurrence
      // and source context. Unanchored manual rows are kept as distinct evidence.
      final identity = platformId != null
          ? 'platform:$platformId'
          : message['sourceId'] != null
          ? '$source:${message['sourceId']}'
          : '$source:$command:$index';
      if (!seen.add(identity)) {
        throw const AiFailure('CHAT_DUPLICATE_ID_IN_BATCH');
      }
      final existing = await ai.one(
        'SELECT * FROM chat_messages WHERE conversation_id=? AND identity_key=?',
        [cid, identity],
      );
      final id = existing?['id'] as String? ?? const Uuid().v4();
      if (id == knownAnchor) overlapped = true;
      if (existing?['lifecycle'] == 'deleted' &&
          body['restoreDeleted'] != true) {
        suppressed++;
        continue;
      }
      final content = {...message}
        ..remove('observedOrder')
        ..remove('sourceId');
      final fingerprint = chatHash(content);
      if (existing == null ||
          existing['fingerprint'] != fingerprint ||
          existing['lifecycle'] == 'deleted') {
        final revision = (existing?['revision'] as int? ?? 0) + 1;
        final json = jsonEncode({
          ...message,
          'sourceType': source,
          'sourceConfidence': platformId == null
              ? 'user_or_context'
              : 'observed_id',
          'adapterVersion': adapter,
          'capturedAt': chatNow,
        });
        await ai.execute(
          'INSERT INTO chat_messages(id,conversation_id,identity_key,platform_message_id,revision,fingerprint,json,lifecycle,captured_at) VALUES(?,?,?,?,?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET revision=excluded.revision,fingerprint=excluded.fingerprint,json=excluded.json,lifecycle=excluded.lifecycle',
          [
            id,
            cid,
            identity,
            platformId,
            revision,
            fingerprint,
            json,
            message['lifecycleStatus'],
            chatNow,
          ],
        );
        await ai.execute(
          'INSERT INTO chat_message_revisions(message_id,version,fingerprint,json,observed_at) VALUES(?,?,?,?,?)',
          [id, revision, fingerprint, json, chatNow],
        );
        if (existing == null) {
          added++;
        } else {
          changed++;
        }
      }
      anchors.add(id);
    }
    await check();
    final result = <String, dynamic>{
      'sessionId': command,
      'state': 'partial',
      'read': messages.length,
      'added': added,
      'changed': changed,
      'saved': anchors.length,
      'suppressed': suppressed,
      'anchor': anchors.lastOrNull ?? knownAnchor,
      'anchorVersion': anchors.isEmpty
          ? (previous?['anchorVersion'])
          : (await ai.one('SELECT revision FROM chat_messages WHERE id=?', [
              anchors.last,
            ]))!['revision'],
      'continuity': checkpoint == null
          ? 'unknown'
          : overlapped
          ? (previous?['continuity'] ?? 'unknown')
          : 'gap',
      'gap': checkpoint != null && (!overlapped || previous?['gap'] == true),
      'range': range,
      'sourceType': source,
      'capturedAt': chatNow,
      'messageIds': anchors,
    };
    await ai.execute(
      'INSERT INTO chat_capture_sessions(id,conversation_id,request_hash,state,json,created_at) VALUES(?,?,?,?,?,?)',
      [command, cid, digest, 'partial', jsonEncode(result), chatNow],
    );
    await ai.execute(
      'INSERT INTO chat_capture_checkpoints(conversation_id,version,json) VALUES(?,?,?) ON CONFLICT(conversation_id) DO UPDATE SET version=excluded.version,json=excluded.json',
      [cid, (checkpoint?['version'] as int? ?? 0) + 1, jsonEncode(result)],
    );
    await ai.execute(
      'UPDATE chat_conversations SET version=version+1 WHERE id=?',
      [cid],
    );
    return result;
  });

  Future<List<Json>> messages(
    String cid, {
    int limit = 50,
    int offset = 0,
    bool descending = false,
  }) => ai.rows(
    "SELECT * FROM chat_messages WHERE conversation_id=? AND lifecycle!='deleted' ORDER BY captured_at ${descending ? 'DESC' : 'ASC'},rowid ${descending ? 'DESC' : 'ASC'} LIMIT ? OFFSET ?",
    [cid, '$limit', '$offset'],
  );

  Future<Json> status(String cid) async {
    final count = (await ai.one(
      "SELECT COUNT(*) AS n FROM chat_messages WHERE conversation_id=? AND lifecycle!='deleted'",
      [cid],
    ))!['n'];
    final pending = (await ai.one(
      "SELECT COUNT(*) AS n FROM chat_messages m WHERE conversation_id=? AND lifecycle!='deleted' AND NOT EXISTS(SELECT 1 FROM chat_analysis_sources s JOIN ai_jobs j ON j.id=s.job_id WHERE s.message_id=m.id AND s.version=m.revision AND j.status='succeeded')",
      [cid],
    ))!['n'];
    final cursor = await ai.one(
      'SELECT * FROM chat_capture_checkpoints WHERE conversation_id=?',
      [cid],
    );
    return {
      'saved': count,
      'pending': pending,
      'captureCursor': cursor == null
          ? null
          : jsonDecode(cursor['json'] as String),
      'analysisCursors': await ai.rows(
        r"SELECT job_id,json_extract(json,'$.completedAt') AS completedAt,json_array_length(json_extract(json,'$.sources')) AS analyzed FROM chat_analysis_checkpoints WHERE conversation_id=? ORDER BY rowid DESC LIMIT 20",
        [cid],
      ),
    };
  }
}
