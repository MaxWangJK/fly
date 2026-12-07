import 'dart:convert';

import 'package:uuid/uuid.dart';

import '../ai/ai_repository.dart';
import '../ai/ai_types.dart';
import '../ai/memory/memory_types.dart';

final class BrowserPhraseFolders {
  const BrowserPhraseFolders(this.repository);
  final AiRepository repository;
  static const key = 'business.phrase-folders.v1';
  Future<List<Json>> items() async {
    final row = await repository.one(
      'SELECT value FROM app_settings WHERE key=?',
      [key],
    );
    return row == null
        ? <Json>[]
        : (jsonDecode(row['value'] as String) as List).cast<Json>();
  }

  Future<Json> handle(
    String view,
    Json body,
    Future<void> Function() check,
  ) async {
    if (view == 'folders_list') {
      memoryKeys(body, {});
      await check();
      return {'items': await items()};
    }
    return repository.database.transaction(() async {
      memoryKeys(body, {
        'action',
        'id',
        'name',
        'parentId',
        'expectedVersion',
        'commandId',
        'confirmed',
      });
      if (body['confirmed'] != true ||
          !{'create', 'edit', 'delete'}.contains(body['action'])) {
        throw const AiFailure('PHRASE_CONFIRM_REQUIRED');
      }
      await check();
      final list = await items(),
          existing = (await items())
              .where((r) => r['id'] == body['id'])
              .firstOrNull;
      final command = memoryText(body['commandId'], max: 40);
      if (!RegExp(r'^[a-f0-9-]{32,40}$').hasMatch(command)) {
        throw const AiFailure('PHRASE_INVALID');
      }
      final digest = jsonEncode(body);
      final receipt = await repository.one(
        'SELECT request_hash,operation,result_json FROM service_commands WHERE command_id=?',
        [command],
      );
      if (receipt != null) {
        if (receipt['operation'] != 'phrases.folder' ||
            receipt['request_hash'] != digest) {
          throw const AiFailure('REQUEST_ID_REUSED');
        }
        return (jsonDecode(receipt['result_json'] as String) as Json);
      }
      if (body['action'] != 'create' &&
          (existing == null ||
              existing['version'] != body['expectedVersion'])) {
        throw const AiFailure('PHRASE_VERSION_CONFLICT');
      }
      final id = existing?['id'] as String? ?? const Uuid().v4();
      if (body['action'] == 'delete') {
        final phrases = await repository.one(
          'SELECT value FROM app_settings WHERE key=?',
          ['business.phrases.v1'],
        );
        final used = phrases == null
            ? false
            : (jsonDecode(phrases['value'] as String) as List).any(
                (p) => p['category'] == id,
              );
        if (used || list.any((f) => f['parentId'] == id)) {
          throw const AiFailure('PHRASE_FOLDER_NOT_EMPTY');
        }
        list.removeWhere((f) => f['id'] == id);
      } else {
        final parent = body['parentId'];
        if (parent != null && parent is! String) {
          throw const AiFailure('PHRASE_INVALID');
        }
        final name = memoryText(body['name'], max: 80);
        var ancestor = parent;
        final visited = <String>{id};
        while (ancestor != null) {
          if (!visited.add(ancestor as String) || visited.length > 4) {
            throw const AiFailure('PHRASE_FOLDER_CYCLE');
          }
          final row = list.where((r) => r['id'] == ancestor).firstOrNull;
          if (row == null) throw const AiFailure('PHRASE_FOLDER_NOT_FOUND');
          ancestor = row['parentId'];
        }
        if (list.any(
          (f) => f['id'] != id && f['parentId'] == parent && f['name'] == name,
        )) {
          throw const AiFailure('PHRASE_FOLDER_EXISTS');
        }
        list.removeWhere((f) => f['id'] == id);
        list.add({
          'id': id,
          'name': name,
          'parentId': parent,
          'version': (existing?['version'] as int? ?? 0) + 1,
        });
      }
      // Moving a parent must also respect the depth of all descendants.
      for (final folder in list) {
        var ancestor = folder['parentId'];
        final visited = <String>{folder['id'] as String};
        while (ancestor != null) {
          if (!visited.add(ancestor as String) || visited.length > 4) {
            throw const AiFailure('PHRASE_FOLDER_CYCLE');
          }
          ancestor = list.singleWhere((f) => f['id'] == ancestor)['parentId'];
        }
      }
      if (list.length > 100) throw const AiFailure('PHRASE_STORAGE_LIMIT');
      await check();
      await repository.execute(
        'INSERT INTO app_settings(key,value,updated_at) VALUES(?,?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value,updated_at=excluded.updated_at',
        [key, jsonEncode(list), DateTime.now().millisecondsSinceEpoch ~/ 1000],
      );
      final result = {'id': id, 'items': list};
      await repository.execute(
        'INSERT INTO service_commands(command_id,request_hash,operation,result_json,created_at) VALUES(?,?,?,?,?)',
        [
          command,
          digest,
          'phrases.folder',
          jsonEncode(result),
          DateTime.now().millisecondsSinceEpoch ~/ 1000,
        ],
      );
      return result;
    });
  }
}
