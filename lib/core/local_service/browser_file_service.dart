import '../chat/chat_platform.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import '../ai/ai_repository.dart';
import '../ai/ai_types.dart';
import '../ai/memory/memory_types.dart';
import '../storage/disk_capacity.dart';
import 'browser_bridge.dart';
import 'browser_chat_bindings.dart';
import 'business_service.dart';

const browserFileChunkBytes = 16384;
const browserFileMaximumBytes = 256 * 1024 * 1024;

/// A browser projection of the existing attachment index, never a path API.
/// Transfer payloads use private, bounded snapshots so a file cannot change
/// halfway through a stream. No browser receives any disk path or credential.
final class BrowserFileService {
  BrowserFileService(
    this.business,
    this.bridge,
    this.root, {
    DateTime Function()? clock,
  }) : repository = AiRepository(business.database),
       clock = clock ?? DateTime.now;
  final LocalBusinessService business;
  final BrowserBridge bridge;
  final AiRepository repository;
  final String root;
  final DateTime Function() clock;
  final _transfers = <String, _FileTransfer>{};
  Future<void> _requests = Future.value();
  bool _closing = false;
  Future<void>? _startup;
  Timer? _expiryTimer;
  static const views = {
    'list',
    'folders',
    'metadata',
    'thumbnail',
    'favorites',
    'recent',
    'favorite',
    'transfer_create',
    'transfer_status',
    'transfer_read',
    'transfer_pause',
    'transfer_resume',
    'transfer_cancel',
    'transfer_complete',
  };
  static const _relations = '''FROM attachments a
    LEFT JOIN order_payments pay ON a.owner_type='payment' AND a.owner_id=pay.id AND pay.deleted_at IS NULL
    LEFT JOIN order_cost_entries cost ON a.owner_type='cost' AND a.owner_id=cost.id AND cost.deleted_at IS NULL
    LEFT JOIN orders o ON o.id=CASE a.owner_type WHEN 'order' THEN a.owner_id WHEN 'payment' THEN pay.order_id WHEN 'cost' THEN cost.order_id END AND o.deleted_at IS NULL
    LEFT JOIN customers c ON c.id=CASE WHEN a.owner_type='customer' THEN a.owner_id ELSE o.customer_id END AND c.deleted_at IS NULL''';
  String _id(Object? value) {
    final id = memoryText(value, max: 128);
    if (!RegExp(r'^[a-zA-Z0-9_-]{1,128}$').hasMatch(id)) {
      throw const AiFailure('FILE_INVALID_ID');
    }
    return id;
  }

  void checkScope(Object? view, String extension, String profile) {
    if (!views.contains(view)) throw const AiFailure('FILE_INVALID');
    bridge.requireScope(extension, profile, 'files.list');
    bridge.requireScope(extension, profile, switch (view) {
      'thumbnail' => 'files.preview',
      'favorite' => 'files.favorites.write',
      'recent' => 'files.recent.read',
      'metadata' => 'files.metadata.read',
      String v when v.startsWith('transfer_') => 'files.transfer',
      _ => 'files.list',
    });
  }

  Future<Json> _preferences(String principal) async {
    final key = 'browser.files.v1.${sha256.convert(utf8.encode(principal))}';
    final row = await repository.one(
      'SELECT value FROM app_settings WHERE key=?',
      [key],
    );
    return row == null
        ? {'favorites': <String>[], 'recent': <Json>[]}
        : jsonDecode(row['value'] as String) as Json;
  }

  Future<void> _savePreferences(String principal, Json value) =>
      repository.execute(
        'INSERT INTO app_settings(key,value,updated_at) VALUES(?,?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value,updated_at=excluded.updated_at',
        [
          'browser.files.v1.${sha256.convert(utf8.encode(principal))}',
          jsonEncode(value),
          clock().millisecondsSinceEpoch ~/ 1000,
        ],
      );
  Future<Json> _row(String id, String extension, String profile) async {
    final row = await repository.one(
      '''SELECT a.*,c.id AS customer_id,c.name AS customer_name,o.order_number
      $_relations WHERE a.id=? AND a.deleted_at IS NULL AND COALESCE(a.deletion_batch,'')!='permanent'
      AND (a.owner_type='library' OR (a.owner_type IN ('customer','order','payment','cost') AND c.id IS NOT NULL))''',
      [id],
    );
    if (row == null) throw const AiFailure('FILE_NOT_FOUND');
    if (row['owner_type'] != 'library') {
      bridge.requireScope(extension, profile, 'files.customer.read');
      bridge.requireScope(extension, profile, 'customers.read');
    }
    await _folder(row['folder_id'] as String?);
    return row;
  }

  Future<void> _folder(String? id) async {
    final seen = <String>{};
    while (id != null) {
      if (!seen.add(id) || seen.length > 100) {
        throw const AiFailure('FILE_FOLDER_INVALID');
      }
      final row = await repository.one(
        'SELECT parent_id FROM file_folders WHERE id=? AND deleted_at IS NULL',
        [_id(id)],
      );
      if (row == null) throw const AiFailure('FILE_FOLDER_INVALID');
      id = row['parent_id'] as String?;
    }
  }

  Json _metadata(Json row) => {
    'id': row['id'],
    'name': _name(row),
    'size': row['file_size'],
    'mime': row['mime_type'],
    'folderId': row['folder_id'],
    'customerId': row['customer_id'],
    'customerName': row['customer_name'],
    'documentType': row['document_type'],
    'updatedAt': row['updated_at'],
    'version': _version(row),
  };
  String _name(Json row) {
    final name = (row['display_name'] as String?)?.isNotEmpty == true
        ? row['display_name'] as String
        : row['original_name'] as String;
    final cleaned = name
        .replaceAll(RegExp(r'[\x00-\x1f<>:"/\\|?*]'), '_')
        .replaceAll(RegExp(r'[. ]+$'), '');
    if (cleaned.isEmpty) {
      return 'file';
    }
    if (cleaned.length <= 180) {
      return cleaned;
    }
    // Keep the extension and both ends even at the transport name bound. Do
    // not split a UTF-16 surrogate pair when an imported name contains emoji.
    var head = 150, tail = cleaned.length - 27;
    if (cleaned.codeUnitAt(head - 1) >= 0xd800 &&
        cleaned.codeUnitAt(head - 1) <= 0xdbff) {
      head--;
    }
    if (cleaned.codeUnitAt(tail) >= 0xdc00 &&
        cleaned.codeUnitAt(tail) <= 0xdfff) {
      tail++;
    }
    return '${cleaned.substring(0, head)}...${cleaned.substring(tail)}';
  }

  String _version(Json row) => sha256
      .convert(
        utf8.encode(
          jsonEncode([
            row['id'],
            row['relative_path'],
            row['file_size'],
            row['sha256'],
            row['updated_at'],
            row['owner_type'],
            row['owner_id'],
            row['folder_id'],
            row['customer_id'],
          ]),
        ),
      )
      .toString();

  /// Both lexical and resolved containment, with every component checked. The
  /// allowlist deliberately excludes databases, backups, config and credentials.
  Future<File> _safeFile(String relative, {bool cache = false}) async {
    final segments = relative.replaceAll('\\', '/').split('/');
    if (p.isAbsolute(relative) ||
        segments.any(
          (s) =>
              s.isEmpty ||
              s == '.' ||
              s == '..' ||
              s.contains(':') ||
              s.contains('\u0000'),
        ) ||
        !(cache
            ? segments.first == 'cache'
            : {'files', 'attachments'}.contains(segments.first))) {
      throw const AiFailure('FILE_PATH_DENIED');
    }
    final canonicalRoot = await Directory(root).resolveSymbolicLinks();
    var cursor = root;
    for (final segment in segments) {
      cursor = p.join(cursor, segment);
      if (await FileSystemEntity.type(cursor, followLinks: false) ==
          FileSystemEntityType.link) {
        throw const AiFailure('FILE_PATH_DENIED');
      }
    }
    final file = File(cursor);
    if (await FileSystemEntity.type(cursor, followLinks: false) !=
        FileSystemEntityType.file) {
      throw const AiFailure('FILE_CONTENT_MISSING');
    }
    final resolved = await file.resolveSymbolicLinks();
    final allowed = p.join(canonicalRoot, segments.first);
    if (!p.isWithin(allowed, resolved)) {
      throw const AiFailure('FILE_PATH_DENIED');
    }
    return File(resolved);
  }

  Future<void> _checkTarget(
    Json? target,
    String? customer,
    String extension,
    String profile,
    bool crossConfirmed,
  ) async {
    if (target == null) return;
    memoryKeys(target, {
      'platform',
      'account',
      'conversation',
      'bindingVersion',
      'customerId',
      'contextGeneration',
      'tabId',
      'documentId',
    });
    final bound = await BrowserChatBindings(business, bridge).handle(
      {
        'view': 'chat_lookup',
        'platform': chatPlatform(target['platform']),
        'account': target['account'],
        'conversation': target['conversation'],
      },
      extension,
      profile,
    );
    if (target['bindingVersion'] != bound['version'] ||
        target['customerId'] != (bound['customer'] as Json?)?['id']) {
      throw const AiFailure('FILE_TARGET_CHANGED');
    }
    if (customer != null &&
        customer != target['customerId'] &&
        !crossConfirmed) {
      throw const AiFailure('FILE_CROSS_CUSTOMER_CONFIRM');
    }
  }

  Future<Json> handle(Json args, String extension, String profile) {
    final next = _requests.then((_) => _handle(args, extension, profile));
    _requests = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  Future<Json> _handle(Json args, String extension, String profile) async {
    memoryKeys(args, {'view', 'payload'});
    final view = args['view'];
    checkScope(view, extension, profile);
    await (_startup ??= _cleanOrphans());
    final principal = '$extension:$profile';
    final grant = bridge.grantRevision(extension, profile);
    void check() {
      checkScope(view, extension, profile);
      if (_closing || bridge.grantRevision(extension, profile) != grant) {
        throw const AiFailure('FILE_AUTHORIZATION_CHANGED');
      }
    }

    final body = (args['payload'] as Map? ?? {}).cast<String, dynamic>();
    await _sweep();
    Json result;
    if (view == 'list' || view == 'recent' || view == 'favorites') {
      memoryKeys(body, {
        'query',
        'folderId',
        'customerId',
        'type',
        'offset',
        'limit',
        'tagId',
      });
      final offset = body['offset'] ?? 0, limit = body['limit'] ?? 20;
      if (offset is! int ||
          offset < 0 ||
          offset > 100000 ||
          limit is! int ||
          limit < 1 ||
          limit > 30) {
        throw const AiFailure('FILE_PAGE_INVALID');
      }
      final where = <String>[
        "a.deleted_at IS NULL AND COALESCE(a.deletion_batch,'')!='permanent'",
        "(a.owner_type='library' OR (a.owner_type IN ('customer','order','payment','cost') AND c.id IS NOT NULL))",
        '''(a.folder_id IS NULL OR a.folder_id IN (
          WITH RECURSIVE visible(id,depth) AS (
            SELECT id,1 FROM file_folders WHERE parent_id IS NULL AND deleted_at IS NULL
            UNION ALL SELECT f.id,v.depth+1 FROM file_folders f JOIN visible v ON f.parent_id=v.id WHERE f.deleted_at IS NULL AND v.depth<100
          ) SELECT id FROM visible))''',
      ];
      final values = <String>[];
      if (!bridge.hasScope(extension, profile, 'files.customer.read') ||
          !bridge.hasScope(extension, profile, 'customers.read')) {
        where.add("a.owner_type='library'");
      }
      if (body.containsKey('folderId')) {
        final folder = body['folderId'] == null ? null : _id(body['folderId']);
        await _folder(folder);
        where.add(folder == null ? 'a.folder_id IS NULL' : 'a.folder_id=?');
        if (folder != null) values.add(folder);
      }
      if (body['customerId'] != null) {
        where.add('c.id=?');
        values.add(_id(body['customerId']));
      }
      final query = memoryText(
        body['query'] ?? '',
        max: 120,
        empty: true,
      ).trim();
      if (query.isNotEmpty) {
        where.add(
          "(instr(lower(coalesce(nullif(a.display_name,''),a.original_name)),lower(?))>0 OR EXISTS(SELECT 1 FROM file_tag_links l JOIN file_tags t ON t.id=l.tag_id WHERE l.file_id=a.id AND instr(lower(t.name),lower(?))>0))",
        );
        values.addAll([query, query]);
      }
      if (body['tagId'] != null) {
        where.add(
          'EXISTS(SELECT 1 FROM file_tag_links l WHERE l.file_id=a.id AND l.tag_id=?)',
        );
        values.add(_id(body['tagId']));
      }
      final type = body['type'] ?? 'all';
      if (!{'all', 'image', 'document', 'video', 'product'}.contains(type)) {
        throw const AiFailure('FILE_TYPE_INVALID');
      }
      if (type == 'image' || type == 'video') {
        where.add('a.mime_type LIKE ?');
        values.add('$type/%');
      }
      if (type == 'document') {
        where.add(
          "a.mime_type NOT LIKE 'image/%' AND a.mime_type NOT LIKE 'video/%'",
        );
      }
      if (type == 'product') {
        where.add(
          "EXISTS(SELECT 1 FROM file_tag_links l JOIN file_tags t ON t.id=l.tag_id WHERE l.file_id=a.id AND t.normalized_name IN ('product','catalog','产品','产品资料'))",
        );
      }
      final prefs = await _preferences(principal);
      if (view == 'favorites' || view == 'recent') {
        final ids = view == 'favorites'
            ? (prefs['favorites'] as List).cast<String>()
            : (prefs['recent'] as List)
                  .cast<Json>()
                  .map((e) => e['fileId'] as String)
                  .toList();
        where.add(
          ids.isEmpty
              ? '0'
              : 'a.id IN (${List.filled(ids.length, '?').join(',')})',
        );
        values.addAll(ids);
      }
      final sql = '$_relations WHERE ${where.join(' AND ')}';
      final count = await repository.one('SELECT count(*) AS n $sql', values);
      final order = view == 'recent'
          ? "(SELECT CAST(j.key AS INTEGER) FROM json_each(?) j WHERE json_extract(j.value,'\$.fileId')=a.id),a.id"
          : 'a.updated_at DESC,a.id';
      final rows = await repository.rows(
        'SELECT a.*,c.id AS customer_id,c.name AS customer_name $sql ORDER BY $order LIMIT $limit OFFSET $offset',
        [...values, if (view == 'recent') jsonEncode(prefs['recent'])],
      );
      final items = <Json>[];
      for (final row in rows) {
        try {
          await _folder(row['folder_id'] as String?);
        } on AiFailure {
          continue;
        }
        items.add({
          ..._metadata(row),
          'favorite': (prefs['favorites'] as List).contains(row['id']),
          if (view == 'recent')
            'recent': (prefs['recent'] as List)
                .where((e) => e['fileId'] == row['id'])
                .firstOrNull,
        });
      }
      result = {
        'items': items,
        'total': count!['n'],
        'nextOffset': offset + rows.length < (count['n'] as int)
            ? offset + rows.length
            : null,
      };
    } else if (view == 'folders') {
      memoryKeys(body, {'parentId', 'offset', 'limit'});
      final parent = body['parentId'] == null ? null : _id(body['parentId']);
      await _folder(parent);
      final offset = body['offset'] ?? 0, limit = body['limit'] ?? 30;
      if (offset is! int ||
          offset < 0 ||
          offset > 100000 ||
          limit is! int ||
          limit < 1 ||
          limit > 50) {
        throw const AiFailure('FILE_PAGE_INVALID');
      }
      final rows = await repository.rows(
        'SELECT id,parent_id AS parentId,name FROM file_folders WHERE deleted_at IS NULL AND ${parent == null ? 'parent_id IS NULL' : 'parent_id=?'} ORDER BY sort_order,name,id LIMIT ${limit + 1} OFFSET $offset',
        [?parent],
      );
      result = {
        'items': rows.take(limit).toList(),
        'nextOffset': rows.length > limit ? offset + limit : null,
      };
    } else if (view == 'metadata' ||
        view == 'thumbnail' ||
        view == 'favorite' ||
        view == 'transfer_create') {
      memoryKeys(
        body,
        view == 'favorite'
            ? {'fileId', 'favorite'}
            : view == 'transfer_create'
            ? {
                'fileId',
                'version',
                'confirmed',
                'target',
                'crossCustomerConfirmed',
                'requestId',
              }
            : {'fileId'},
      );
      final row = await _row(_id(body['fileId']), extension, profile);
      if (view == 'metadata') {
        result = _metadata(row);
      } else if (view == 'favorite') {
        if (body['favorite'] is! bool) throw const AiFailure('FILE_INVALID');
        result = await business.database.transaction(() async {
          check();
          final prefs = await _preferences(principal);
          final ids = (prefs['favorites'] as List).cast<String>().toSet();
          body['favorite'] == true
              ? ids.add(row['id'] as String)
              : ids.remove(row['id']);
          if (ids.length > 200) throw const AiFailure('FILE_FAVORITE_LIMIT');
          prefs['favorites'] = ids.toList();
          await _savePreferences(principal, prefs);
          return {'id': row['id'], 'favorite': body['favorite']};
        });
      } else if (view == 'thumbnail') {
        // Reuse Desktop's actual raster cache, never return original contents
        // through a preview grant. Dart Service cannot import dart:ui codecs.
        final key = sha256.convert(
          utf8.encode(
            '${row['id']}|${row['relative_path']}|${row['file_size']}',
          ),
        );
        try {
          final original = await _safeFile(row['relative_path'] as String);
          final file = await _safeFile(
            'cache/thumbnails/$key.png',
            cache: true,
          );
          if ((await file.lastModified()).isBefore(
            await original.lastModified(),
          )) {
            throw const AiFailure('FILE_PREVIEW_UNAVAILABLE');
          }
          if (await file.length() > 16384) {
            throw const AiFailure('FILE_PREVIEW_UNAVAILABLE');
          }
          final bytes = await file.readAsBytes();
          if (bytes.length < 24 ||
              ![
                137,
                80,
                78,
                71,
                13,
                10,
                26,
                10,
              ].asMap().entries.every((e) => bytes[e.key] == e.value)) {
            throw const AiFailure('FILE_PREVIEW_UNAVAILABLE');
          }
          final data = ByteData.sublistView(Uint8List.fromList(bytes));
          final width = data.getUint32(16), height = data.getUint32(20);
          if (width < 1 || width > 240 || height < 1 || height > 8192) {
            throw const AiFailure('FILE_PREVIEW_UNAVAILABLE');
          }
          result = {
            'mime': 'image/png',
            'data': base64Encode(bytes),
            'version': _version(row),
          };
        } on AiFailure {
          result = {
            'unavailable': true,
            'reason': 'Desktop raster thumbnail unavailable; download explicitly to view.',
          };
        }
      } else {
        if (body['confirmed'] != true || body['version'] != _version(row)) {
          throw const AiFailure('FILE_CONFIRMATION_REQUIRED');
        }
        final request = _id(body['requestId']);
        final target = (body['target'] as Map?)?.cast<String, dynamic>();
        final cross = body['crossCustomerConfirmed'] == true;
        await _checkTarget(
          target,
          row['customer_id'] as String?,
          extension,
          profile,
          cross,
        );
        final hash = sha256
            .convert(
              utf8.encode(
                jsonEncode([row['id'], _version(row), target, cross]),
              ),
            )
            .toString();
        final old = _transfers.values
            .where((t) => t.principal == principal && t.request == request)
            .firstOrNull;
        if (old != null) {
          if (old.requestHash != hash) {
            throw const AiFailure('FILE_REQUEST_REUSED');
          }
          result = old.public();
        } else {
          if (_transfers.length >= 16) {
            final finished = _transfers.values
                .where((t) => t.terminal)
                .firstOrNull;
            if (finished != null) _transfers.remove(finished.id);
          }
          if (_transfers.length >= 16 ||
              _transfers.values.where((t) => !t.terminal).length >= 2) {
            throw const AiFailure('FILE_TRANSFER_BUSY');
          }
          final source = await _safeFile(row['relative_path'] as String);
          final stat = await source.stat();
          if (stat.size > browserFileMaximumBytes ||
              stat.size != row['file_size']) {
            throw const AiFailure('FILE_SIZE_LIMIT_OR_CHANGED');
          }
          if (await availableDiskBytes(root) < stat.size + 16 * 1024 * 1024) {
            throw const AiFailure('FILE_DISK_SPACE_LOW');
          }
          final id = browserRandom(16);
          final t = _FileTransfer(
            id,
            principal,
            request,
            hash,
            row,
            grant,
            clock().add(const Duration(minutes: 15)),
            target,
            cross,
            stat,
            source.path,
          );
          _transfers[id] = t;
          _expiryTimer ??= Timer.periodic(
            const Duration(minutes: 1),
            (_) => unawaited(_sweep()),
          );
          t.preparation = _prepare(t, extension, profile);
          unawaited(t.preparation!);
          result = t.public();
        }
      }
    } else {
      memoryKeys(body, {'transferId', 'offset', 'checksum', 'size', 'purpose'});
      final t = _transfers[_id(body['transferId'])];
      if (t == null || t.principal != principal) {
        throw const AiFailure('FILE_TRANSFER_NOT_FOUND');
      }
      await t.exclusive(() async {
        if (view == 'transfer_status' && t.terminal) return;
        if (view == 'transfer_complete' &&
            t.state == 'completed' &&
            body['checksum'] == t.checksum &&
            body['size'] == t.stat.size &&
            body['purpose'] == t.completedPurpose) {
          return;
        }
        if (view == 'transfer_cancel') {
          if (!t.terminal) t.state = 'cancelled';
          await _discard(t);
          return;
        }
        await _verify(t, extension, profile);
        if (view == 'transfer_pause') {
          t.state = 'paused';
          return;
        }
        if (view == 'transfer_resume') {
          if (t.state != 'paused') throw const AiFailure('FILE_TRANSFER_STATE');
          t.state = t.checksum == null ? 'preparing' : 'authorized';
          return;
        }
        if (view == 'transfer_read') {
          if (!{'authorized', 'transferring'}.contains(t.state)) {
            throw const AiFailure('FILE_TRANSFER_STATE');
          }
          final offset = body['offset'];
          if (offset is! int ||
              offset < 0 ||
              offset > t.stat.size ||
              offset % browserFileChunkBytes != 0 ||
              (offset != t.offset && offset != t.lastOffset)) {
            throw const AiFailure('FILE_CHUNK_ORDER');
          }
          final file = await _safeFile(t.snapshot!, cache: true);
          final handle = await file.open();
          try {
            await handle.setPosition(offset);
            final bytes = await handle.read(browserFileChunkBytes);
            if (bytes.length !=
                (t.stat.size - offset).clamp(0, browserFileChunkBytes)) {
              throw const AiFailure('FILE_SNAPSHOT_CHANGED');
            }
            await _verify(t, extension, profile);
            final advanced = offset + bytes.length > t.offset;
            t.lastOffset = offset;
            t.offset = offset + bytes.length;
            if (advanced) {
              t.touch(clock());
            }
            t.state = 'transferring';
            t.chunk = {
              'transferId': t.id,
              'offset': offset,
              'chunkIndex': offset ~/ browserFileChunkBytes,
              'data': base64Encode(bytes),
              'checksum': sha256.convert(bytes).toString(),
              'endOfFile': t.offset == t.stat.size,
            };
          } finally {
            await handle.close();
          }
        } else if (view == 'transfer_complete') {
          if (!{'authorized', 'transferring'}.contains(t.state) ||
              t.checksum == null ||
              t.offset != t.stat.size ||
              body['size'] != t.stat.size ||
              body['checksum'] != t.checksum ||
              !{'download', 'attachment_prepared'}.contains(body['purpose'])) {
            throw const AiFailure('FILE_INTEGRITY_FAILED');
          }
          t.state = 'verifying';
          final snapshot = await _safeFile(t.snapshot!, cache: true);
          if ((await sha256.bind(snapshot.openRead()).first).toString() !=
              t.checksum) {
            t.state = 'failed';
            await _discard(t);
            throw const AiFailure('FILE_INTEGRITY_FAILED');
          }
          await _verify(t, extension, profile);
          await business.database.transaction(() async {
            check();
            final prefs = await _preferences(principal);
            final recent = (prefs['recent'] as List)
                .cast<Json>()
                .where((e) => e['fileId'] != t.row['id'])
                .toList();
            prefs['recent'] = [
              {
                'fileId': t.row['id'],
                'action': body['purpose'],
                'at': clock().toUtc().toIso8601String(),
                'sent': 'unknown',
              },
              ...recent.take(99),
            ];
            await _savePreferences(principal, prefs);
          });
          t.completedPurpose = body['purpose'] as String;
          t.state = 'completed';
          await _discard(t);
        }
      });
      result = view == 'transfer_read' ? t.chunk! : {...t.public()};
    }
    check();
    return result;
  }

  Future<void> _prepare(
    _FileTransfer t,
    String extension,
    String profile,
  ) async {
    try {
      await _cacheDirectory();
      final relative = 'cache/browser-transfers/${t.id}.bin';
      final file = File(p.join(root, relative));
      await file.create(exclusive: true);
      t.snapshot = relative;
      await _safeFile(relative, cache: true);
      final output = await file.open(mode: FileMode.writeOnly);
      try {
        t.checksum =
            (await sha256
                    .bind(
                      File(t.source).openRead().asyncMap((bytes) async {
                        if (t.terminal ||
                            _closing ||
                            clock().isAfter(t.expires)) {
                          throw const AiFailure('FILE_TRANSFER_STOPPED');
                        }
                        if (t.grant !=
                            bridge.grantRevision(extension, profile)) {
                          throw const AiFailure('FILE_AUTHORIZATION_CHANGED');
                        }
                        await output.writeFrom(bytes);
                        t.preparedBytes += bytes.length;
                        return bytes;
                      }),
                    )
                    .first)
                .toString();
        await output.flush();
      } finally {
        await output.close();
      }
      await _verify(t, extension, profile);
      if (t.preparedBytes != t.stat.size) throw const AiFailure('FILE_CHANGED');
      if (t.state != 'paused') t.state = 'authorized';
    } catch (e) {
      t.state = t.state == 'cancelled' ? 'cancelled' : 'failed';
      t.error = e is AiFailure ? e.code : 'FILE_PREPARATION_FAILED';
      await _discard(t);
    }
  }

  Future<void> _cacheDirectory() async {
    final canonicalRoot = await Directory(root).resolveSymbolicLinks();
    var cursor = canonicalRoot;
    for (final part in ['cache', 'browser-transfers']) {
      cursor = p.join(cursor, part);
      final type = await FileSystemEntity.type(cursor, followLinks: false);
      if (type != FileSystemEntityType.directory &&
          type != FileSystemEntityType.notFound) {
        throw const AiFailure('FILE_PATH_DENIED');
      }
      if (type == FileSystemEntityType.notFound) {
        await Directory(cursor).create();
      }
      if (!p.isWithin(
        canonicalRoot,
        await Directory(cursor).resolveSymbolicLinks(),
      )) {
        throw const AiFailure('FILE_PATH_DENIED');
      }
    }
    final marker = File(p.join(cursor, '.fly-owned-browser-transfers-v1'));
    final type = await FileSystemEntity.type(marker.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      if (await Directory(cursor).list(followLinks: false).isEmpty == false) {
        throw const AiFailure('FILE_CACHE_OWNERSHIP');
      }
      await marker.writeAsString(
        'Fly browser transfer snapshots v1',
        flush: true,
      );
    } else if (type != FileSystemEntityType.file ||
        await marker.length() > 80 ||
        await marker.readAsString() != 'Fly browser transfer snapshots v1') {
      throw const AiFailure('FILE_CACHE_OWNERSHIP');
    }
  }

  Future<void> _cleanOrphans() async {
    await _cacheDirectory();
    var count = 0;
    await for (final entry in Directory(
      p.join(root, 'cache', 'browser-transfers'),
    ).list(followLinks: false)) {
      if (count++ >= 256) break;
      if (entry is File &&
          RegExp(r'^[0-9a-f]{32}\.bin$').hasMatch(p.basename(entry.path))) {
        await (await _safeFile(
          'cache/browser-transfers/${p.basename(entry.path)}',
          cache: true,
        )).delete();
      }
    }
  }

  Future<void> _verify(
    _FileTransfer t,
    String extension,
    String profile,
  ) async {
    if (t.expires.isBefore(clock())) {
      t.state = 'expired';
      await _discard(t);
      throw const AiFailure('FILE_TRANSFER_EXPIRED');
    }
    if (t.grant != bridge.grantRevision(extension, profile)) {
      t.state = 'cancelled';
      await _discard(t);
      throw const AiFailure('FILE_AUTHORIZATION_CHANGED');
    }
    if (t.terminal) throw const AiFailure('FILE_TRANSFER_STATE');
    final row = await _row(t.row['id'] as String, extension, profile);
    final file = await _safeFile(row['relative_path'] as String);
    final stat = await file.stat();
    if (_version(row) != _version(t.row) ||
        file.path != t.source ||
        stat.size != t.stat.size ||
        stat.modified != t.stat.modified ||
        stat.changed != t.stat.changed) {
      t.state = 'failed';
      await _discard(t);
      throw const AiFailure('FILE_CHANGED');
    }
    await _checkTarget(
      t.target,
      row['customer_id'] as String?,
      extension,
      profile,
      t.cross,
    );
  }

  Future<void> _discard(_FileTransfer t) async {
    final relative = t.snapshot;
    if (relative == null) return;
    try {
      await (await _safeFile(relative, cache: true)).delete();
    } on FileSystemException {
      return;
    } on AiFailure {
      return;
    }
  }

  Future<void> _sweep() async {
    for (final t in _transfers.values.toList()) {
      if (t.expires.isBefore(clock())) {
        t.state = 'expired';
        await _discard(t);
        if (clock().difference(t.expires) > const Duration(minutes: 1)) {
          _transfers.remove(t.id);
        }
      }
    }
    if (_transfers.isEmpty) {
      _expiryTimer?.cancel();
      _expiryTimer = null;
    }
  }

  Future<void> close() async {
    _closing = true;
    _expiryTimer?.cancel();
    for (final t in _transfers.values) {
      t.state = 'cancelled';
      await t.preparation;
      await _discard(t);
    }
  }

  void cancelPrincipal(String principal) {
    for (final t in _transfers.values.where(
      (t) => t.principal == principal && !t.terminal,
    )) {
      t.state = 'cancelled';
      unawaited(
        (t.preparation ?? Future<void>.value()).then((_) => _discard(t)),
      );
    }
  }
}

final class _FileTransfer {
  _FileTransfer(
    this.id,
    this.principal,
    this.request,
    this.requestHash,
    this.row,
    this.grant,
    this.expires,
    this.target,
    this.cross,
    this.stat,
    this.source,
  ) : hardExpires = expires.add(const Duration(minutes: 45));
  final String id, principal, request, requestHash, grant, source;
  final Json row;
  final Json? target;
  final bool cross;
  DateTime expires;
  final DateTime hardExpires;
  final FileStat stat;
  String state = 'preparing';
  String? checksum, snapshot, error, completedPurpose;
  int offset = 0, lastOffset = -1, preparedBytes = 0;
  Future<void>? preparation;
  Json? chunk;
  Future<void> _queue = Future.value();
  void touch(DateTime now) {
    final next = now.add(const Duration(minutes: 15));
    expires = next.isBefore(hardExpires) ? next : hardExpires;
  }

  bool get terminal =>
      {'completed', 'cancelled', 'expired', 'failed'}.contains(state);
  Future<void> exclusive(Future<void> Function() work) {
    final next = _queue.then((_) => work());
    _queue = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  Json public() => {
    'transferId': id,
    'fileId': row['id'],
    'fileVersion': row['updated_at'],
    'state': state,
    'totalBytes': stat.size,
    'preparedBytes': preparedBytes,
    'offset': offset,
    'chunkSize': browserFileChunkBytes,
    'checksum': checksum,
    'expiresAt': expires.toUtc().toIso8601String(),
    if (error != null) 'error': error,
  };
}
