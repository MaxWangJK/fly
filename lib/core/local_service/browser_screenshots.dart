import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../ai/ai_core.dart';
import '../ai/ai_types.dart';
import '../ai/memory/memory_types.dart';
import '../../features/files/data/managed_file_repository.dart';
import '../../features/files/data/managed_file_storage.dart';
import 'browser_bridge.dart';
import 'browser_chat_bindings.dart';
import 'business_service.dart';
import '../chat/chat_platform.dart';

final class _ScreenshotUpload {
  _ScreenshotUpload(
    this.principal,
    this.grant,
    this.spec,
    this.destinationVersion,
  );
  final String principal, grant, destinationVersion;
  final Json spec;
  final bytes = BytesBuilder(copy: false);
  final expires = DateTime.now().add(const Duration(minutes: 5));
  int lastOffset = -1;
  String? lastHash;
}

/// Explicit PNG import into the existing managed library. Never an AI upload.
final class BrowserScreenshots {
  BrowserScreenshots(this.core, this.bridge);
  final AiCore core;
  final BrowserBridge bridge;
  final _uploads = <String, _ScreenshotUpload>{};
  Timer? _timer;
  Future<void> _gate = Future.value();
  static const limit = 7 * 1024 * 1024;
  static const views = {'begin', 'chunk', 'save', 'cancel'};
  void checkScope(Object? view, String ext, String profile) {
    if (!views.contains(view)) throw const AiFailure('SCREENSHOT_INVALID');
    bridge.requireScope(ext, profile, 'files.screenshots.write');
  }

  void _trim() {
    _uploads.removeWhere((_, u) => u.expires.isBefore(DateTime.now()));
    if (_uploads.isEmpty) {
      _timer?.cancel();
      _timer = null;
    }
  }

  void cancelPrincipal(String principal) {
    _uploads.removeWhere((_, u) => u.principal == principal);
    _trim();
  }

  void close() {
    _timer?.cancel();
    _uploads.clear();
  }

  Future<Json> handle(Json args, String ext, String profile) {
    final result = _gate.then((_) => _handle(args, ext, profile));
    _gate = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<void> _destination(Json spec, String ext, String profile) async {
    final folder = spec['folderId'], customer = spec['customerId'];
    if (folder != null) {
      validateAiId(folder);
      if (await core.repository.one(
            'SELECT id FROM file_folders WHERE id=? AND deleted_at IS NULL',
            [folder as String],
          ) ==
          null) {
        throw const AiFailure('FILE_FOLDER_MISSING');
      }
    }
    if (customer != null) {
      validateAiId(customer);
      bridge.requireScope(ext, profile, 'customers.read');
      if (folder != null) throw const AiFailure('SCREENSHOT_INVALID');
      final target = spec['target'];
      if (target is! Map) throw const AiFailure('SCREENSHOT_TARGET_REQUIRED');
      final identity = target.cast<String, dynamic>();
      memoryKeys(identity, {
        'platform',
        'account',
        'conversation',
        'bindingVersion',
      });
      final bound =
          await BrowserChatBindings(
            LocalBusinessService(core.repository.database),
            bridge,
          ).handle(
            {
              'view': 'chat_lookup',
              'platform': chatPlatform(identity['platform']),
              'account': identity['account'],
              'conversation': identity['conversation'],
            },
            ext,
            profile,
          );
      if (bound['version'] != identity['bindingVersion'] ||
          (bound['customer'] as Json?)?['id'] != customer) {
        throw const AiFailure('SCREENSHOT_TARGET_CHANGED');
      }
    } else if (spec['target'] != null) {
      throw const AiFailure('SCREENSHOT_INVALID');
    }
  }

  Future<String> _destinationVersion(Json spec) async {
    final customer = spec['customerId'], folder = spec['folderId'];
    if (customer == null && folder == null) return 'library-root';
    final row = await core.repository.one(
      customer != null
          ? 'SELECT updated_at FROM customers WHERE id=? AND deleted_at IS NULL'
          : 'SELECT updated_at FROM file_folders WHERE id=? AND deleted_at IS NULL',
      [(customer ?? folder) as String],
    );
    if (row == null) throw const AiFailure('SCREENSHOT_DESTINATION_CHANGED');
    return jsonEncode(row);
  }

  Future<void> _safeDirectory(String? folder) async {
    var path = p.normalize(p.absolute(core.root));
    if (await FileSystemEntity.type(path, followLinks: false) !=
        FileSystemEntityType.directory) {
      throw const AiFailure('SCREENSHOT_PATH_UNSAFE');
    }
    final base = await Directory(path).resolveSymbolicLinks();
    for (final part in ['files', folder ?? 'inbox']) {
      path = p.join(path, part);
      final kind = await FileSystemEntity.type(path, followLinks: false);
      if (kind == FileSystemEntityType.notFound) {
        await Directory(path).create();
      } else if (kind != FileSystemEntityType.directory) {
        throw const AiFailure('SCREENSHOT_PATH_UNSAFE');
      }
      if (!p.isWithin(base, await Directory(path).resolveSymbolicLinks())) {
        throw const AiFailure('SCREENSHOT_PATH_UNSAFE');
      }
    }
  }

  Future<Json> _handle(Json args, String ext, String profile) async {
    memoryKeys(args, {'view', 'payload'});
    final view = args['view'];
    checkScope(view, ext, profile);
    _trim();
    final body = (args['payload'] as Map? ?? {}).cast<String, dynamic>();
    final principal = '$ext:$profile',
        grant = bridge.grantRevision(ext, profile);
    void check() {
      checkScope(view, ext, profile);
      if (grant != bridge.grantRevision(ext, profile)) {
        throw const AiFailure('SCREENSHOT_PERMISSION_CHANGED');
      }
    }

    if (view == 'begin') {
      memoryKeys(body, {
        'requestId',
        'name',
        'size',
        'checksum',
        'folderId',
        'customerId',
        'target',
        'confirmed',
      });
      if (body['confirmed'] != true) {
        throw const AiFailure('SCREENSHOT_CONFIRM_REQUIRED');
      }
      final request = memoryText(body['requestId'], max: 40);
      validateAiId(request);
      final name = ManagedFileStorage.checkedFileName(
        memoryText(body['name'], max: 200),
      );
      if (!name.toLowerCase().endsWith('.png') ||
          body['size'] is! int ||
          (body['size'] as int) < 24 ||
          (body['size'] as int) > limit ||
          body['checksum'] is! String ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(body['checksum'] as String)) {
        throw const AiFailure('SCREENSHOT_INVALID');
      }
      await _destination(body, ext, profile);
      check();
      final id = const Uuid().v5(
        '6ba7b811-9dad-11d1-80b4-00c04fd430c8',
        'screenshot:$principal:$request',
      );
      final receipt = await core.repository.one(
        "SELECT request_hash FROM service_commands WHERE command_id=? AND operation='browser.screenshot'",
        [id],
      );
      if (receipt != null) {
        if (receipt['request_hash'] !=
            sha256.convert(utf8.encode(jsonEncode(body))).toString()) {
          throw const AiFailure('REQUEST_ID_REUSED');
        }
        return {'uploadId': id, 'offset': body['size'], 'size': body['size']};
      }
      final old = _uploads[id];
      if (old != null) {
        if (jsonEncode(old.spec) != jsonEncode(body) || old.grant != grant) {
          throw const AiFailure('REQUEST_ID_REUSED');
        }
        return {
          'uploadId': id,
          'offset': old.bytes.length,
          'size': body['size'],
        };
      }
      if (_uploads.isNotEmpty) throw const AiFailure('SCREENSHOT_BUSY');
      _uploads[id] = _ScreenshotUpload(
        principal,
        grant,
        body,
        await _destinationVersion(body),
      );
      _timer ??= Timer.periodic(const Duration(seconds: 30), (_) => _trim());
      return {'uploadId': id, 'offset': 0, 'size': body['size']};
    }
    memoryKeys(body, {
      'uploadId',
      if (view == 'chunk') ...['offset', 'data', 'checksum'],
      if (view == 'save') 'confirmed',
    });
    final id = memoryText(body['uploadId'], max: 40);
    validateAiId(id);
    final u = _uploads[id];
    if (view == 'save') {
      if (body['confirmed'] != true) {
        throw const AiFailure('SCREENSHOT_CONFIRM_REQUIRED');
      }
      final old = await core.repository.one(
        "SELECT result_json FROM service_commands WHERE command_id=? AND operation='browser.screenshot'",
        [id],
      );
      if (old != null) {
        final result = jsonDecode(old['result_json'] as String) as Json;
        if (result['principal'] != principal) {
          throw const AiFailure('SCREENSHOT_EXPIRED');
        }
        await _destination(result['destination'] as Json, ext, profile);
        check();
        return {'id': result['id'], 'saved': true};
      }
    }
    if (u == null || u.principal != principal || u.grant != grant) {
      throw const AiFailure('SCREENSHOT_EXPIRED');
    }
    check();
    if (view == 'cancel') {
      _uploads.remove(id);
      _trim();
      return {'cancelled': true};
    }
    if (view == 'chunk') {
      final raw = memoryText(body['data'], max: 21848);
      Uint8List bytes;
      try {
        bytes = base64Decode(raw);
      } catch (_) {
        throw const AiFailure('SCREENSHOT_CHUNK_INVALID');
      }
      final hash = sha256.convert(bytes).toString(), offset = body['offset'];
      if (bytes.isEmpty ||
          bytes.length > 16384 ||
          offset is! int ||
          hash != body['checksum']) {
        throw const AiFailure('SCREENSHOT_CHUNK_INVALID');
      }
      if (offset == u.lastOffset && hash == u.lastHash) {
        return {
          'uploadId': id,
          'offset': u.bytes.length,
          'size': u.spec['size'],
        };
      }
      if (offset != u.bytes.length ||
          offset + bytes.length > (u.spec['size'] as int)) {
        throw const AiFailure('SCREENSHOT_CHUNK_OFFSET');
      }
      u.bytes.add(bytes);
      u.lastOffset = offset;
      u.lastHash = hash;
      return {'uploadId': id, 'offset': u.bytes.length, 'size': u.spec['size']};
    }
    if (u.bytes.length != u.spec['size']) {
      throw const AiFailure('SCREENSHOT_INCOMPLETE');
    }
    final bytes = u.bytes.toBytes();
    final data = ByteData.sublistView(bytes);
    if (sha256.convert(bytes).toString() != u.spec['checksum'] ||
        base64Encode(bytes.sublist(0, 8)) != 'iVBORw0KGgo=' ||
        ascii.decode(bytes.sublist(12, 16), allowInvalid: true) != 'IHDR' ||
        data.getUint32(16) < 1 ||
        data.getUint32(20) < 1 ||
        data.getUint32(16) > 8192 ||
        data.getUint32(20) > 8192 ||
        data.getUint32(16) * data.getUint32(20) > 24000000) {
      throw const AiFailure('SCREENSHOT_PNG_INVALID');
    }
    await _destination(u.spec, ext, profile);
    if (await _destinationVersion(u.spec) != u.destinationVersion) {
      throw const AiFailure('SCREENSHOT_DESTINATION_CHANGED');
    }
    await _safeDirectory(u.spec['folderId'] as String?);
    check();
    final storage = ManagedFileStorage(core.root);
    final file = await storage.import(
      '',
      pickedFile: XFile.fromData(
        bytes,
        path: u.spec['name'] as String,
        name: u.spec['name'] as String,
      ),
      folderId: u.spec['folderId'] as String?,
    );
    try {
      final result = await core.repository.database.transaction(() async {
        await _destination(u.spec, ext, profile);
        if (await _destinationVersion(u.spec) != u.destinationVersion) {
          throw const AiFailure('SCREENSHOT_DESTINATION_CHANGED');
        }
        check();
        await ManagedFileRepository(
          core.repository.database,
          storage: storage,
        ).commit(
          file,
          folderId: u.spec['folderId'] as String?,
          customerId: u.spec['customerId'] as String?,
          duplicateAction: DuplicateFileAction.keepCopy,
        );
        await core.repository.execute(
          'INSERT INTO service_commands(command_id,request_hash,operation,result_json,created_at) VALUES(?,?,?,?,?)',
          [
            id,
            sha256.convert(utf8.encode(jsonEncode(u.spec))).toString(),
            'browser.screenshot',
            jsonEncode({
              'id': file.id,
              'principal': principal,
              'destination': u.spec,
            }),
            DateTime.now().millisecondsSinceEpoch ~/ 1000,
          ],
        );
        check();
        return {'id': file.id, 'saved': true};
      });
      _uploads.remove(id);
      _trim();
      return result;
    } catch (_) {
      await storage.discard(file);
      rethrow;
    }
  }
}
