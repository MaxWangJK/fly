// Pinned native-only Drift compatibility channel; never exposed to browser grants.
// ignore_for_file: experimental_member_use
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:drift/remote.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import '../database/app_database.dart';
import '../storage/data_paths.dart';
import '../storage/database_safety.dart';
import '../../shared/backup/backup_service.dart';
import 'business_service.dart';
import 'browser_bridge.dart';
import 'browser_desktop_launcher.dart';
import 'browser_chat_bindings.dart';
import 'browser_workspace.dart';
import 'browser_workspace_preferences.dart';
import 'browser_workspace_business.dart';
import 'browser_chat_service.dart';
import 'browser_file_service.dart';
import 'browser_tools.dart';
import 'credential_vault.dart';
import 'root_owner.dart';
import 'service_identity.dart';
import 'wire_channel.dart';
import '../ai/ai_api.dart';
import '../ai/ai_core.dart';
import '../ai/ai_credentials.dart';
import '../ai/ai_repository.dart';
import '../ai/ai_types.dart';

/// One root, one executor, one transactional command boundary. No outbound HTTP.
final class LocalBusinessServer {
  LocalBusinessServer._(
    this.owner,
    this.identity,
    this.executor,
    this.database,
    this.http,
    this.ai,
    this.browser,
  ) : business = LocalBusinessService(database),
      startedAt = DateTime.now().toUtc();
  final RootOwner owner;
  final ServiceIdentity identity;
  final DriftServer executor;
  final AppDatabase database;
  final LocalBusinessService business;
  final HttpServer http;
  final AiCore ai;
  final BrowserBridge browser;
  late final BrowserDesktopLauncher desktopLauncher;
  late final chats = BrowserChatService(ai, business, browser);
  late final files = BrowserFileService(business, browser, owner.root);
  late final tools = BrowserTools(ai, business, browser);
  late final workspaceBusiness = BrowserWorkspaceBusiness(business, browser);
  final _browserInstance = browserRandom(16);
  final DateTime startedAt;
  final _done = Completer<void>();
  final _sockets = <WebSocket>{};
  final _events = <WebSocket>{};
  StreamSubscription<Object?>? _updates;
  Future<void>? _closing;
  int _requests = 0;
  int _sequence = 0;
  Future<void>? _automaticBackup;
  String automaticBackupState = 'idle';
  String? automaticBackupError;
  Future<void> _runAutomaticBackup() async {
    Directory? stage;
    try {
      final backup = FlyBackupService(
        database: database,
        dataRootPath: owner.root,
      );
      if (!(await backup.loadSettings()).enabled) {
        automaticBackupState = 'disabled';
        return;
      }
      if (!await backup.automaticBackupDue()) {
        automaticBackupState = 'not_due';
        return;
      }
      if (_maintenance || ai.busy) {
        automaticBackupState = 'deferred';
        return;
      }
      automaticBackupState = 'snapshot';
      stage = await Directory.systemTemp.createTemp('fly-auto-snapshot-');
      final snapshot = '${stage.path}${Platform.pathSeparator}fly.db';
      // SQLite creates a consistent standalone image on the sole executor.
      // Desktop connections remain attached throughout the bounded snapshot.
      await database.customStatement('VACUUM INTO ?', [snapshot]);
      automaticBackupState = 'files';
      await FlyBackupService.finishAutomaticSnapshot(snapshot, owner.root);
      await backup.markAutomaticBackupSucceeded();
      automaticBackupState = 'succeeded';
      automaticBackupError = null;
    } catch (e) {
      automaticBackupState = 'failed';
      automaticBackupError =
          e is FormatException &&
              {
                'backup_source_changed',
                'backup_source_unavailable',
                'backup_reference_outside_root',
              }.contains(e.message)
          ? e.message
          : 'automatic_backup_failed';
    } finally {
      if (stage != null && await stage.exists()) {
        await stage.delete(recursive: true);
      }
    }
  }

  void _queueAutomaticBackup() {
    if (_automaticBackup != null) return;
    automaticBackupState = 'queued';
    automaticBackupError = null;
    final finished = Completer<void>();
    _automaticBackup = finished.future;
    unawaited(() async {
      try {
        await _runAutomaticBackup();
      } catch (_) {
        automaticBackupState = 'failed';
        automaticBackupError = 'automatic_backup_failed';
      } finally {
        _automaticBackup = null;
        finished.complete();
      }
    }());
  }

  bool _maintenance = false;
  int _writes = 0;
  Future<void> get done => _done.future;
  Uri get endpoint => Uri(scheme: 'http', host: '127.0.0.1', port: http.port);

  static Future<LocalBusinessServer> start(
    String root, {
    CredentialVault? vault,
    AiProvider? aiProvider,
    int port = 0,
  }) async {
    final owner = await RootOwner.acquire(root);
    DriftServer? executor;
    AppDatabase? database;
    HttpServer? http;
    sqlite.Database? native;
    String? upgradeSnapshot;
    try {
      final credentials = vault ?? CredentialVault.system();
      final identity = ServiceIdentity.loadOrCreate(owner.root, credentials);
      native = sqlite.sqlite3.open(DataPaths(owner.root).database);
      native.execute('PRAGMA busy_timeout=2000');
      native.execute('PRAGMA locking_mode=EXCLUSIVE');
      native.execute('BEGIN EXCLUSIVE');
      native.execute('COMMIT');
      // The same native connection owns the SQLite lock before backup and
      // throughout migration/runtime. Older uncoordinated writers fail busy.
      upgradeSnapshot = await DatabaseSafety.beforeOpen(
        owner.root,
        connection: native,
      );
      executor = DriftServer(NativeDatabase.opened(native));
      native = null; // Ownership transferred to the one Drift executor.
      final channel = StreamChannelController<Object?>();
      executor.serve(channel.foreign);
      database = AppDatabase(await connectToRemoteAndInitialize(channel.local));
      await database.ensureBuiltInData();
      http = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
      final ai = AiCore(
        provider: aiProvider,
        repository: AiRepository(database),
        credentials: AiCredentialManager(credentials, owner.root),
        root: owner.root,
      );
      await ai.initialize();
      final result = LocalBusinessServer._(
        owner,
        identity,
        executor,
        database,
        http,
        ai,
        BrowserBridge(owner.root, credentials),
      );
      result.browser.onGrantChanged = (principal) {
        result.files.cancelPrincipal(principal);
        result.tools.media.cancelPrincipal(principal);
        result.tools.screenshots.cancelPrincipal(principal);
      };
      result.desktopLauncher = BrowserDesktopLauncher(owner.root, credentials);
      result._updates = executor.tableUpdateNotifications.listen((event) {
        result.ai.memory.noteBusinessChanges(event.updates.map((e) => e.table));
        final message = jsonEncode({
          'sequence': ++result._sequence,
          'tables': event.updates.map((e) => e.table).toList(),
        });
        for (final socket in result._events.toList()) {
          socket.add(message);
        }
      });
      http.idleTimeout = const Duration(seconds: 10);
      http.listen(
        result._dispatch,
        onError: (Object _) => unawaited(result.close()),
      );
      final file = File(DataPaths(owner.root).discovery);
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(
        jsonEncode({
          'protocol': 1,
          'schema': database.schemaVersion,
          'pid': pid,
          'endpoint': result.endpoint.toString(),
          'startedAt': result.startedAt.toIso8601String(),
          'browserInstance': result._browserInstance,
          'browserTrustedClient': 1,
          'browserFiles': 1,
          'browserWorkspacePreferences': 1,
          'browserWorkspaceBusiness': 1,
          'browserTools': 1,
          'browserPlatforms': 1,
        }),
        flush: true,
      );
      if (await file.exists()) await file.delete();
      await temporary.rename(file.path);
      return result;
    } catch (_) {
      await http?.close(force: true);
      try {
        await database?.close();
      } catch (_) {
        /* Migration can fail before the client opens. */
      }
      try {
        await executor?.shutdown();
      } catch (_) {
        /* Release failed executor before recovery. */
      }
      native?.close();
      try {
        if (upgradeSnapshot != null) {
          await DatabaseSafety.restoreFailedUpgrade(
            owner.root,
            upgradeSnapshot,
          );
        }
      } finally {
        await owner.release();
      }
      rethrow;
    }
  }

  void _dispatch(HttpRequest request) {
    if (_requests >= 24 || _closing != null) {
      unawaited(_reply(request, 503, error: 'service_unavailable'));
      return;
    }
    _requests++;
    unawaited(_handle(request).whenComplete(() => _requests--));
  }

  Future<void> _reply(
    HttpRequest request,
    int status, {
    Object? data,
    String? error,
  }) async {
    try {
      request.response.statusCode = status;
      request.response.headers.contentType = ContentType.json;
      request.response.headers.set('Cache-Control', 'no-store');
      request.response.headers.set('X-Content-Type-Options', 'nosniff');
      request.response.write(
        jsonEncode(
          error == null
              ? {'data': data}
              : {
                  'error': {'code': error},
                },
        ),
      );
      await request.response.close();
    } catch (_) {
      request.response
          .detachSocket()
          .then((socket) => socket.destroy())
          .ignore();
    }
  }

  Future<Map<String, dynamic>> _body(
    HttpRequest request, {
    int maximum = 1024 * 1024,
  }) async {
    if (request.headers.contentType?.mimeType != 'application/json') {
      throw const BusinessFailure('json_required', status: 415);
    }
    if (request.contentLength < 0 || request.contentLength > maximum) {
      throw const BusinessFailure('body_too_large', status: 413);
    }
    final bytes = <int>[];
    await for (final chunk in request.timeout(const Duration(seconds: 10))) {
      bytes.addAll(chunk);
      if (bytes.length > maximum) {
        throw const BusinessFailure('body_too_large', status: 413);
      }
    }
    final value = jsonDecode(utf8.decode(bytes));
    if (value is! Map<String, dynamic>) {
      throw const BusinessFailure('invalid_body');
    }
    return value;
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      final host = request.headers[HttpHeaders.hostHeader];
      if (request.connectionInfo?.remoteAddress.isLoopback != true ||
          host?.length != 1 ||
          !{
            '127.0.0.1:${http.port}',
            'localhost:${http.port}',
          }.contains(host!.single.toLowerCase()) ||
          request.headers['origin'] != null ||
          request.headers['sec-fetch-site'] != null ||
          request.uri.hasFragment) {
        return await _reply(request, 403, error: 'request_denied');
      }
      final authorization = request.headers[HttpHeaders.authorizationHeader];
      final auth = authorization?.length == 1 ? authorization!.single : null;
      final path = request.uri.path;
      if ({
        '/v1/browser/status',
        '/v1/browser/pair',
        '/v1/browser/workspace',
        '/v1/browser/chat',
        '/v1/browser/files',
        '/v1/browser/tools',
      }.contains(path)) {
        if (request.method != 'POST' || request.uri.hasQuery) {
          throw const BusinessFailure('invalid_request');
        }
        final body = await _body(request, maximum: 65536);
        final operation = request.uri.pathSegments.last;
        final client = browser.authenticate(
          auth,
          body,
          _browserInstance,
          operation,
        );
        final input = body['data'] as Map<String, dynamic>;
        Map<String, Object?> result;
        browser.checkTrustedHost(
          client.extension,
          client.profile,
          input['host'],
        );
        if (_maintenance) {
          result = {'state': 'maintenance'};
        } else if (operation == 'workspace' ||
            operation == 'chat' ||
            operation == 'files' ||
            operation == 'tools') {
          if (input.keys.any((key) => key != 'sealed' && key != 'host') ||
              input['sealed'] is! String) {
            throw const BusinessFailure('invalid_request');
          }
          final args = await decryptBrowserWorkspace(
            client.secret,
            input['sealed'] as String,
          );
          final workspace = BrowserWorkspace(business, browser);
          final preferences = BrowserWorkspacePreferences(business, browser);
          final workspacePreferences =
              operation == 'workspace' &&
              BrowserWorkspacePreferences.views.contains(args['view']);
          final workspaceOperation =
              operation == 'workspace' &&
              BrowserWorkspaceBusiness.views.contains(args['view']);
          final workspaceGrant = workspaceOperation
              ? browser.grantRevision(client.extension, client.profile)
              : null;
          final bindings = BrowserChatBindings(business, browser);
          final chat = BrowserChatBindings.views.contains(args['view']);
          final write =
              operation == 'chat' ||
              operation == 'files' ||
              operation == 'tools' ||
              workspacePreferences ||
              workspaceOperation ||
              args['view'] == 'chat_bind' ||
              args['view'] == 'chat_unbind';
          if (write) _writes++;
          try {
            if (_maintenance) {
              throw const BusinessFailure('maintenance', status: 503);
            }
            final rows =
                operation == 'workspace' && args['view'] == 'desktop_files_open'
                ? args.length == 1
                      ? await desktopLauncher.open(
                          browser,
                          client.extension,
                          client.profile,
                        )
                      : throw const BusinessFailure('invalid_request')
                : operation == 'tools'
                ? await tools.handle(args, client.extension, client.profile)
                : operation == 'files'
                ? await files.handle(args, client.extension, client.profile)
                : operation == 'chat'
                ? await chats.handle(args, client.extension, client.profile)
                : chat
                ? await bindings.handle(args, client.extension, client.profile)
                : workspacePreferences
                ? await preferences.handle(
                    args,
                    client.extension,
                    client.profile,
                  )
                : workspaceOperation
                ? await workspaceBusiness.handle(
                    args,
                    client.extension,
                    client.profile,
                  )
                : await workspace.read(args, client.extension, client.profile);
            if (utf8.encode(jsonEncode(rows)).length > 40000) {
              throw const AiFailure('CHAT_RESPONSE_LIMIT');
            }
            final sealed = await encryptBrowserWorkspace(client.secret, rows);
            final check = operation == 'tools'
                ? tools.checkScope
                : operation == 'files'
                ? files.checkScope
                : operation == 'chat'
                ? chats.checkScope
                : chat
                ? bindings.checkScope
                : workspacePreferences
                ? preferences.checkScope
                : workspaceOperation
                ? workspaceBusiness.checkScope
                : workspace.checkScope;
            check(args['view'], client.extension, client.profile);
            if (workspaceOperation &&
                workspaceGrant !=
                    browser.grantRevision(client.extension, client.profile)) {
              throw const BusinessFailure('browser_unpaired');
            }
            result = _maintenance
                ? {'state': 'maintenance'}
                : {'state': 'ready', 'sealed': sealed};
          } on BusinessFailure catch (error) {
            result =
                operation == 'tools' &&
                    !{
                      'scope_required',
                      'browser_unpaired',
                      'maintenance',
                    }.contains(error.code)
                ? {
                    'state': 'chat_error',
                    'error': 'ACTION_${error.code.toUpperCase()}',
                  }
                : {'state': error.code};
          } on AiFailure catch (error) {
            result = {
              'state':
                  operation == 'chat' ||
                      operation == 'files' ||
                      operation == 'tools'
                  ? 'chat_error'
                  : 'invalid_request',
              if (operation == 'chat' ||
                  operation == 'files' ||
                  operation == 'tools')
                'error': error.code,
            };
          } finally {
            if (write) _writes--;
          }
        } else {
          if (input.keys.any((key) => key != 'host') ||
              (input.containsKey('host') &&
                  input['host'] is! Map<String, dynamic>)) {
            throw const BusinessFailure('invalid_request');
          }
          result = browser.native(
            operation,
            client.extension,
            client.profile,
            (input['host'] as Map<String, dynamic>?) ?? const {},
          );
        }
        final payload = jsonEncode({
          ...result,
          'protocol': browserBridgeVersion,
          if (operation == 'status' || operation == 'pair')
            'chatBindings': true,
          if (operation == 'status' || operation == 'pair') 'chatHistory': true,
          if (operation == 'status' || operation == 'pair') 'fileBridge': 1,
          if (operation == 'status' || operation == 'pair') 'quickTools': 1,
          if (operation == 'status' || operation == 'pair')
            'workspacePreferences': 1,
          if (operation == 'status' || operation == 'pair')
            'workspaceBusiness': 1,
          if (operation == 'status' || operation == 'pair')
            'chatPlatforms': [
              'whatsapp',
              'messenger',
              'facebook',
              'facebook_business',
            ],
          if (operation == 'status' || operation == 'pair')
            'serviceVersion': '1.10.0',
        });
        return await _reply(
          request,
          200,
          data: {
            'payload': payload,
            'proof': browserProof(client.secret, [
              _browserInstance,
              client.nonce,
              payload,
            ]),
          },
        );
      }
      final desktop = ServiceIdentity.matches(auth, identity.desktop);
      if (!desktop && !ServiceIdentity.matches(auth, identity.business)) {
        return await _reply(request, 401, error: 'unauthorized');
      }
      if (_maintenance && path != '/v1/status') {
        return await _reply(request, 503, error: 'maintenance');
      }
      if (path.startsWith('/internal/browser/')) {
        if (!desktop) throw const BusinessFailure('desktop_only', status: 403);
        if (request.method != 'POST' ||
            request.uri.hasQuery ||
            request.uri.pathSegments.length != 3) {
          throw const BusinessFailure('invalid_request');
        }
        final body = await _body(request, maximum: 4096);
        if (_maintenance) {
          throw const BusinessFailure('maintenance', status: 503);
        }
        if (request.uri.pathSegments.last == 'register-desktop') {
          if (body.length != 1 || !body.containsKey('executable')) {
            throw const BusinessFailure('invalid_request');
          }
          await desktopLauncher.register(body['executable']);
          return await _reply(request, 200, data: {'registered': true});
        }
        return await _reply(
          request,
          200,
          data: browser.desktop(request.uri.pathSegments.last, body),
        );
      }
      if (request.method == 'GET' &&
          {'/v1/health', '/v1/version', '/v1/status'}.contains(path)) {
        if (request.uri.query.isNotEmpty) {
          return await _reply(request, 400, error: 'unexpected_query');
        }
        return await _reply(
          request,
          200,
          data: {
            'service': 'fly-service',
            'protocol': 1,
            'version': '1.10.0',
            'features': [
              'backup.background.v1',
              'ai.business.read.v1',
              'ai.memory.v1',
              'ai.business.workflow.v1',
              'browser.bridge.v1',
              'browser.chat.bindings.v1',
              'browser.chat.history.v1',
              'browser.files.v1',
              'browser.quick.v1',
            ],
            'schema': database.schemaVersion,
            'status': _maintenance ? 'maintenance' : 'ready',
            if (desktop)
              'automaticBackup': {
                'state': automaticBackupState,
                if (automaticBackupError != null) 'error': automaticBackupError,
              },
            'pid': pid,
            'startedAt': startedAt.toIso8601String(),
            'desktopConnections': _sockets.length,
          },
        );
      }
      if (path.startsWith('/v1/ai/')) {
        if (!desktop) return await _reply(request, 403, error: 'desktop_only');
        if (request.uri.hasQuery) throw const AiFailure('INVALID_REQUEST');
        _writes++;
        try {
          final body = {'POST', 'PUT'}.contains(request.method)
              ? await _body(
                  request,
                  maximum: path == '/v1/ai/attachments'
                      ? 10 * 1024 * 1024
                      : 1024 * 1024,
                )
              : <String, dynamic>{};
          if (_maintenance) {
            throw const BusinessFailure('maintenance', status: 503);
          }
          final result = await AiApi(ai).handle(
            request.method,
            request.uri.pathSegments.skip(2).toList(),
            body,
          );
          return await _reply(request, 200, data: result);
        } finally {
          _writes--;
        }
      }
      if (request.method == 'GET' &&
          {'/internal/desktop-db', '/v1/events'}.contains(path)) {
        if (request.uri.query.isNotEmpty ||
            !WebSocketTransformer.isUpgradeRequest(request)) {
          return await _reply(request, 400, error: 'upgrade_required');
        }
        if (path.startsWith('/internal/') &&
            (!desktop ||
                request.headers.value('X-Fly-Desktop-Protocol') !=
                    'drift-2.34.3')) {
          return await _reply(request, 403, error: 'desktop_only');
        }
        final socket = await WebSocketTransformer.upgrade(request);
        socket.pingInterval = const Duration(seconds: 45);
        if (path == '/v1/events') {
          _events.add(socket);
          socket.listen(
            (_) {},
            onDone: () => _events.remove(socket),
            onError: (Object _) => _events.remove(socket),
          );
        } else {
          _sockets.add(socket);
          socket.done.whenComplete(() => _sockets.remove(socket)).ignore();
          executor.serve(websocketChannel(socket));
        }
        return;
      }
      if (request.method == 'POST' && path == '/internal/stop' && desktop) {
        await _reply(request, 200, data: {'stopping': true});
        unawaited(close());
        return;
      }
      if (request.method == 'GET' &&
          path == '/internal/integrity' &&
          desktop &&
          request.uri.query.isEmpty) {
        final ok = await database.transaction(() async {
          final integrity = await database
              .customSelect('PRAGMA integrity_check')
              .get();
          final references = await database
              .customSelect('PRAGMA foreign_key_check')
              .get();
          return integrity.length == 1 &&
              integrity.single.data.values.single == 'ok' &&
              references.isEmpty;
        });
        return await _reply(request, 200, data: {'ok': ok});
      }
      if (request.method == 'POST' && path == '/internal/backup/automatic') {
        if (!desktop) throw const BusinessFailure('desktop_only', status: 403);
        if (request.uri.hasQuery || (await _body(request)).isNotEmpty) {
          throw const BusinessFailure('invalid_request');
        }
        _queueAutomaticBackup();
        return await _reply(
          request,
          200,
          data: {'state': automaticBackupState},
        );
      }
      if (request.method == 'POST' && path == '/internal/backup' && desktop) {
        if (_automaticBackup != null) {
          throw const BusinessFailure('backup_running', status: 409);
        }
        for (var i = 0; i < 50 && _sockets.isNotEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        if (_sockets.isNotEmpty) {
          return await _reply(
            request,
            409,
            error: 'close_desktop_before_maintenance',
          );
        }
        final body = await _body(request);
        if (body.keys.any(
          (key) => !{'databaseOnly', 'automatic', 'preRestore'}.contains(key),
        )) {
          throw const BusinessFailure('unknown_field');
        }
        if (_maintenance) {
          throw const BusinessFailure('maintenance', status: 503);
        }
        _maintenance = true;
        try {
          while (_writes > 0) {
            await Future<void>.delayed(const Duration(milliseconds: 10));
          }
          if (ai.busy) {
            throw const BusinessFailure('ai_requests_running', status: 409);
          }
          final backup = FlyBackupService(
            database: database,
            dataRootPath: owner.root,
          );
          final settings = await backup.loadSettings();
          final file = body['automatic'] == true
              ? await backup.runDailyBackupIfDue()
              : body['databaseOnly'] == true
              ? await backup.createDatabaseBackup(directory: settings.directory)
              : await backup.createBackup(
                  directory: settings.directory,
                  preRestore: body['preRestore'] == true,
                );
          return await _reply(request, 200, data: {'path': file?.path});
        } finally {
          _maintenance = false;
        }
      }
      final segments = request.uri.pathSegments;
      if (request.method == 'POST' &&
          segments.length == 3 &&
          segments[0] == 'v1' &&
          {'customers', 'tasks'}.contains(segments[1]) &&
          segments[2] == 'query' &&
          request.uri.query.isEmpty) {
        return await _reply(
          request,
          200,
          data: await business.view(segments[1], await _body(request)),
        );
      }
      if (segments.length >= 2 &&
          segments[0] == 'v1' &&
          {'customers', 'tasks'}.contains(segments[1])) {
        final kind = segments[1];
        if (request.method == 'GET' && segments.length == 2) {
          if (request.uri.queryParameters.keys.any(
            (key) => !{'offset', 'limit'}.contains(key),
          )) {
            throw const BusinessFailure('invalid_page');
          }
          return await _reply(
            request,
            200,
            data: await business.query(
              kind,
              offset: int.parse(request.uri.queryParameters['offset'] ?? '0'),
              limit: int.parse(request.uri.queryParameters['limit'] ?? '100'),
            ),
          );
        }
        if (request.uri.query.isNotEmpty) {
          throw const BusinessFailure('unexpected_query');
        }
        if (request.method == 'GET' && segments.length == 3) {
          final item = kind == 'customers'
              ? await business.customer(segments[2])
              : await business.task(segments[2]);
          return item == null
              ? await _reply(request, 404, error: 'not_found')
              : await _reply(request, 200, data: item);
        }
        if ((request.method == 'POST' && segments.length == 2) ||
            (request.method == 'PUT' && segments.length == 3)) {
          final key = request.headers.value('Idempotency-Key') ?? '';
          final body = await _body(request);
          if (_maintenance) {
            throw const BusinessFailure('maintenance', status: 503);
          }
          _writes++;
          try {
            final result = await business.command(
              commandId: key,
              operation:
                  '${kind == 'customers' ? 'customer' : 'task'}.${request.method == 'POST' ? 'create' : 'update'}',
              body: body,
              id: segments.length == 3 ? segments[2] : null,
            );
            return await _reply(request, 200, data: result);
          } finally {
            _writes--;
          }
        }
      }
      await _reply(request, 404, error: 'not_found');
    } on AiFailure catch (error) {
      await _reply(
        request,
        error.code == 'NOT_FOUND' ? 404 : 422,
        error: error.code,
      );
    } on BusinessFailure catch (error) {
      await _reply(request, error.status, error: error.code);
    } on FormatException {
      await _reply(request, 422, error: 'invalid_field');
    } on TypeError {
      await _reply(request, 422, error: 'invalid_field');
    } on ArgumentError {
      await _reply(request, 422, error: 'invalid_field');
    } on Object {
      await _reply(request, 500, error: 'operation_failed');
    }
  }

  Future<void> close() => _closing ??= _close();
  Future<void> _close() async {
    await http.close();
    while (_requests > 0) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await _automaticBackup;
    await files.close();
    tools.media.close();
    tools.screenshots.close();
    await ai.close();
    await _updates?.cancel();
    for (final socket in {..._sockets, ..._events}) {
      await socket.close();
    }
    await database.close();
    await executor.shutdown();
    final file = File(DataPaths(owner.root).discovery);
    if (await file.exists()) await file.delete();
    await owner.release();
    if (!_done.isCompleted) _done.complete();
  }
}
