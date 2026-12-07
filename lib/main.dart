import 'app/shell/desktop_window_frame.dart';

import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/startup_services_runtime.dart';
import 'core/analytics/analytics_service.dart';
import 'core/analytics/analytics_storage.dart';
import 'core/database/app_database.dart';
import 'core/local_service/desktop_repositories.dart';
import 'core/local_service/desktop_service_controller.dart';
import 'core/local_service/service_client.dart';
import 'core/local_service/service_preferences.dart';
import 'core/local_service/root_owner.dart';
import 'core/storage/data_root_providers.dart';
import 'core/storage/data_root_service.dart';
import 'features/customers/data/drift_customer_repository.dart';
import 'features/files/data/media_playback_platform.dart';
import 'features/customers/domain/customer.dart';
import 'features/customers/presentation/customer_providers.dart';
import 'features/orders/data/drift_order_repository.dart';
import 'features/orders/domain/order.dart';
import 'features/orders/presentation/order_providers.dart';
import 'features/tasks/data/drift_task_repository.dart';
import 'features/tasks/domain/task_repository.dart';
import 'features/tasks/presentation/task_providers.dart';
import 'shared/data/tag_garbage_collector.dart';
import 'shared/backup/backup_providers.dart';
import 'shared/backup/backup_service.dart';
import 'shared/design_system/app_theme.dart';
import 'shared/design_system/design_tokens.dart';
import 'shared/design_system/fly_color_scheme.dart';
import 'shared/dev/release_capture.dart';
import 'shared/dev/first_run_demo_seeder.dart';
import 'features/notes/presentation/note_close_guard.dart';
import 'l10n/service_error_copy.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  configureMediaPlayback();
  if (defaultTargetPlatform == TargetPlatform.android) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  runApp(FlyBootstrap(dataRootService: FlyDataRootService()));
}

class FlyBootstrap extends StatefulWidget {
  const FlyBootstrap({
    required this.dataRootService,
    this.serviceExecutable,
    super.key,
  });

  final FlyDataRootService dataRootService;
  final String? serviceExecutable;

  @override
  State<FlyBootstrap> createState() => _FlyBootstrapState();
}

class _FlyBootstrapState extends State<FlyBootstrap> {
  final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
  AppDatabase? _database;
  Widget? _runtime;
  String? _currentRoot;
  String? _recommendedRoot;
  String? _error;
  bool _loading = true;
  Future<void>? _backupFlight;
  ServiceClient? _serviceClient;
  DesktopServiceController? _serviceController;
  Future<void> Function()? _flushDrafts;
  bool _maintaining = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      if (widget.dataRootService.isMobile) {
        if (mounted) {
          setState(() {
            _loading = true;
            _error = null;
          });
        }
        final root = await widget.dataRootService.initializeMobile();
        if (mounted) await _startRuntime(root);
        return;
      }
      final saved = await widget.dataRootService.loadDataRoot();
      final recommended = await widget.dataRootService.recommendedDataRoot();
      if (!mounted) return;
      _recommendedRoot = saved ?? recommended;
      if (saved == null) {
        setState(() => _loading = false);
      } else {
        await _startRuntime(saved);
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = localizedServiceError(error, isZh: true);
        });
      }
    }
  }

  Future<void> _startRuntime(String rootPath, {bool seedDemo = false}) async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    await widget.dataRootService.ensureStructure(rootPath);
    final useService =
        !widget.dataRootService.isMobile &&
        (Platform.isWindows || Platform.isMacOS);
    final client = useService
        ? await ServiceClient.connect(
            rootPath,
            executable: widget.serviceExecutable,
          )
        : null;
    final database = client == null
        ? AppDatabase.atDataRoot(rootPath)
        : AppDatabase(await client.databaseConnection());
    try {
      await database.ensureBuiltInData();
      final paletteSetting = await (database.select(
        database.appSettings,
      )..where((row) => row.key.equals('colorPalette'))).getSingleOrNull();
      final palette = FlyPaletteIdX.parse(paletteSetting?.value);
      final uiSettings = {
        for (final row in await database.select(database.appSettings).get())
          row.key: row.value,
      };
      await TagCleanupService(database).cleanupOrphanTags();
      final taskRepository = client == null
          ? DriftTaskRepository(database)
          : DesktopTaskRepository(database, client);
      final customerRepository = client == null
          ? DriftCustomerRepository(database)
          : DesktopCustomerRepository(database, client);
      final orderRepository = DriftOrderRepository(database);
      final support = await widget.dataRootService.localConfigurationDirectory;
      final controller = client == null
          ? null
          : DesktopServiceController(
              client: client,
              support: support,
              preferences: await ServicePreferences.load(support),
              executable: widget.serviceExecutable,
              reconnect: _reconnectService,
              backup: (databaseOnly) =>
                  _coordinatedBackup(databaseOnly: databaseOnly),
            );
      await controller?.initializeLoginStartup();
      client?.onDisconnect = controller?.disconnected;
      if (client != null &&
          Platform.isWindows &&
          Platform.resolvedExecutable.toLowerCase().endsWith('\\fly.exe')) {
        try {
          await client.request(
            'POST',
            '/internal/browser/register-desktop',
            body: {'executable': Platform.resolvedExecutable},
          );
        } on Object {
          // Older Services remain usable; this optional shortcut needs 6E.
          debugPrint('Fly Desktop file shortcut registration unavailable');
        }
      }
      if (seedDemo) {
        await FirstRunDemoSeeder(
          database: database,
          tasks: taskRepository,
          customers: customerRepository,
          orders: orderRepository,
        ).seedIfEligible();
      }
      final captured = await _captureSelection(
        taskRepository,
        customerRepository,
        orderRepository,
      );
      const capturePath = String.fromEnvironment('FLY_CAPTURE_PATH');
      final app = capturePath.isEmpty
          ? FlyApp(scaffoldMessengerKey: _scaffoldMessengerKey)
          : ReleaseCapture(
              outputPath: capturePath,
              child: FlyApp(scaffoldMessengerKey: _scaffoldMessengerKey),
            );
      final runtime = ProviderScope(
        key: ValueKey(rootPath),
        overrides: [
          databaseProvider.overrideWithValue(database),
          desktopServiceProvider.overrideWithValue(controller),
          taskRepositoryProvider.overrideWithValue(
            taskRepository as TaskRepository,
          ),
          customerRepositoryProvider.overrideWithValue(customerRepository),
          orderRepositoryProvider.overrideWithValue(orderRepository),
          dataRootPathProvider.overrideWithValue(rootPath),
          flyPaletteProvider.overrideWith((ref) => palette),
          themeModeProvider.overrideWith(
            (ref) => ThemeMode.values.firstWhere(
              (v) => v.name == uiSettings['themeMode'],
              orElse: () => ThemeMode.system,
            ),
          ),
          localeProvider.overrideWith(
            (ref) => uiSettings['locale'] == 'en'
                ? const Locale('en')
                : const Locale('zh', 'CN'),
          ),
          dataRootActionsProvider.overrideWithValue(
            DataRootActions(
              changeTo: _changeDataRoot,
              open: () => widget.dataRootService.openInFileManager(rootPath),
            ),
          ),
          backupRuntimeActionsProvider.overrideWithValue(
            BackupRuntimeActions(
              restoreFrom: _restoreBackup,
              createBackup: ({bool databaseOnly = false}) =>
                  _coordinatedBackup(databaseOnly: databaseOnly),
            ),
          ),
          if (captured.taskId != null)
            selectedTaskIdProvider.overrideWith((ref) => captured.taskId),
          if (captured.customerId != null)
            selectedCustomerIdProvider.overrideWith(
              (ref) => captured.customerId,
            ),
          if (captured.customerId != null && captured.customerExtension != null)
            customerDetailExtensionProvider.overrideWith(
              (ref) => captured.customerExtension!,
            ),
          if (captured.orderId != null)
            selectedOrderIdProvider.overrideWith((ref) => captured.orderId),
          if (captured.orderId != null && captured.orderExtension != null)
            orderExtensionProvider.overrideWith(
              (ref) => captured.orderExtension!,
            ),
        ],
        child: RuntimeMaintenanceHooks(
          onHook: (hook) => _flushDrafts = hook,
          child: StartupServicesRuntime(
            backup: widget.dataRootService.isMobile
                ? null
                : () =>
                      _backupFlight ??= _runStartupBackup(rootPath)
                          .whenComplete(() => _backupFlight = null),
            analyticsFactory: () async {
              final directory =
                  await widget.dataRootService.localConfigurationDirectory;
              return AnalyticsService(
                storage: FileAnalyticsStorage(
                  File.fromUri(
                    directory.uri.resolve('anonymous-analytics.json'),
                  ),
                ),
                transport: HttpAnalyticsTransport(),
              );
            },
            child: app,
          ),
        ),
      );
      if (!mounted) {
        await database.close();
        return;
      }
      setState(() {
        _database = database;
        _serviceClient?.onDisconnect = null;
        _serviceClient?.dispose();
        _serviceController?.dispose();
        _serviceClient = client;
        _serviceController = controller;
        _currentRoot = rootPath;
        _runtime = runtime;
        _loading = false;
      });
    } on Object {
      await database.close();
      rethrow;
    }
  }

  Future<void> _runStartupBackup(String rootPath) async {
    try {
      if (_serviceClient != null) {
        final client = _serviceClient!;
        final status = await client.request('GET', '/v1/status');
        if ((status['features'] as List?)?.contains('backup.background.v1') !=
            true) {
          throw StateError('background_backup_requires_updated_service');
        }
        // Do not tear down the widget tree, drafts or database transport for
        // automatic maintenance. The Service owns and serializes the snapshot.
        await client.request('POST', '/internal/backup/automatic', body: {});
      } else {
        await FlyBackupService.runAutomaticBackupInBackground(rootPath);
      }
    } on Object {
      debugPrint('Fly automatic backup failed');
      if (!mounted) return;
      _scaffoldMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('今日自动备份失败；数据仍可使用，请到设置检查备份目录。')),
      );
    }
  }

  Future<String?> _changeDataRoot(String targetPath) async {
    await _backupFlight;
    final oldRoot = _currentRoot;
    final oldDatabase = _database;
    if (oldRoot == null || oldDatabase == null) return '当前数据目录不可用';
    await _flushDrafts?.call();
    if (mounted) {
      setState(() {
        _loading = true;
        _runtime = null;
      });
    }
    await WidgetsBinding.instance.endOfFrame;
    await Future<void>.delayed(const Duration(milliseconds: 50)); // Drain canceled provider query streams before Drift closes its stream map.
    await oldDatabase.close();
    _database = null;
    try {
      await _stopServiceForMaintenance();
      await widget.dataRootService.migrateDataRoot(oldRoot, targetPath);
      final preferences = _serviceController?.preferences;
      if (preferences?.loginStartup == true) {
        await configureLoginStartup(
          enabled: true,
          executable:
              widget.serviceExecutable ?? ServiceClient.bundledExecutable,
          root: targetPath,
        );
      }
      await _startRuntime(targetPath);
      return null;
    } on Object catch (error) {
      await widget.dataRootService.saveDataRoot(oldRoot);
      await _startRuntime(oldRoot);
      _scaffoldMessengerKey.currentState?.showSnackBar(
        const SnackBar(content: Text('迁移未完成，已保留并重新打开原数据目录。')),
      );
      return '$error';
    }
  }

  Future<String?> _restoreBackup(String packagePath) async {
    await _backupFlight;
    final root = _currentRoot;
    final currentDatabase = _database;
    if (root == null || currentDatabase == null) return '当前数据目录不可用';
    final service = FlyBackupService(
      database: currentDatabase,
      dataRootPath: root,
    );
    PreparedRestore? prepared;
    var databaseClosed = false;
    RootOwner? owner;
    try {
      await _flushDrafts?.call();
      // Validate the incoming archive before pausing the current workspace.
      prepared = await service.prepareRestore(packagePath);
      if (mounted) {
        setState(() {
          _loading = true;
          _runtime = null;
        });
      }
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await currentDatabase.close();
      databaseClosed = true;
      _database = null;
      if (_serviceClient != null) {
        await _serviceClient!.request(
          'POST',
          '/internal/backup',
          body: {'preRestore': true},
        );
        await _stopServiceForMaintenance();
        owner = await RootOwner.acquire(root);
      } else {
        // Mobile restore is not exposed; desktop supported platforms use Service.
        throw StateError('coordinated_restore_requires_service');
      }
      await service.commitRestore(prepared);
      prepared = null;
      await owner.release();
      owner = null;
      await _startRuntime(root);
      return null;
    } on Object catch (error) {
      await owner?.release();
      owner = null;
      if (prepared != null) await prepared.dispose();
      if (databaseClosed) {
        try {
          await _startRuntime(root);
        } on Object {
          // The original restore error is more useful to the user.
        }
      }
      return '$error';
    }
  }

  Future<void> _stopServiceForMaintenance() async {
    final client = _serviceClient;
    if (client == null) return;
    client.onDisconnect = null;
    await client.stop();
    for (var i = 0; i < 50; i++) {
      if (!await File('${client.root}/.fly-service.json').exists()) return;
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    throw StateError('service_stop_timeout');
  }

  Future<void> _reconnectService() async {
    final root = _currentRoot;
    if (root == null) return;
    _serviceClient?.onDisconnect = null;
    try {
      await _database?.close().timeout(const Duration(seconds: 3));
    } catch (_) {
      /* Broken transport has no uncommitted acknowledged writes. */
    }
    await _startRuntime(root);
  }

  Future<String?> _coordinatedBackup({
    bool databaseOnly = false,
    bool automatic = false,
  }) async {
    if (_maintaining) throw StateError('maintenance_in_progress');
    final root = _currentRoot;
    final client = _serviceClient;
    if (root == null || client == null) throw StateError('service_not_ready');
    // Check automatic schedule without interrupting the UI when no backup is due.
    if (automatic && _database != null) {
      final backup = FlyBackupService(database: _database!, dataRootPath: root);
      final settings = await backup.loadSettings();
      final last = await (_database!.select(
        _database!.appSettings,
      )..where((r) => r.key.equals('backup.lastDate'))).getSingleOrNull();
      final date = DateTime.now();
      final today =
          '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
      if (!settings.enabled || last?.value == today) return null;
    }
    _maintaining = true;
    String? resultPath;
    String? failureMessage;
    try {
      await _flushDrafts?.call();
      client.onDisconnect = null;
      if (mounted) {
        setState(() {
          _runtime = null;
          _loading = true;
        });
      }
      await WidgetsBinding.instance.endOfFrame;
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await _database?.close();
      _database = null;
      final result = await client.request(
        'POST',
        '/internal/backup',
        body: {'databaseOnly': databaseOnly, 'automatic': automatic},
      );
      resultPath = result['path'] as String?;
      return resultPath;
    } catch (_) {
      failureMessage = '备份未完成。请关闭此数据目录的其他 Fly 窗口，检查磁盘空间后重试。';
      rethrow;
    } finally {
      try {
        await _startRuntime(root);
      } finally {
        _maintaining = false;
      }
      if (mounted && (!automatic || failureMessage != null)) {
        _scaffoldMessengerKey.currentState?.showSnackBar(
          SnackBar(content: Text(failureMessage ?? '备份已保存：$resultPath')),
        );
      }
    }
  }

  @override
  void dispose() {
    final database = _database;
    if (database != null) {
      unawaited(
        database.close().catchError((Object _) {
          /* Transport may already be closed during process exit. */
        }),
      );
    }
    _serviceClient?.onDisconnect = null;
    _serviceClient?.dispose();
    _serviceController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_runtime != null) return _runtime!;
    return MaterialApp(
      title: 'Fly',
      debugShowCheckedModeBanner: false,
      builder: (_, child) =>
          DesktopWindowFrame(child: child ?? const SizedBox.shrink()),
      theme: FlyTheme.light(),
      darkTheme: FlyTheme.dark(),
      home: _loading
          ? const _BootstrapLoading()
          : widget.dataRootService.isMobile
          ? Scaffold(
              body: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.folder_outlined, size: 48),
                        const SizedBox(height: 16),
                        Text(
                          _error ?? '无法访问 Fly 数据目录',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton(
                          key: const ValueKey('mobile-storage-retry'),
                          onPressed: _load,
                          child: const Text('重新授权并重试'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : FlyFirstRunPage(
              service: widget.dataRootService,
              recommendedRoot: _recommendedRoot ?? '',
              error: _error,
              onReady: (path, seedDemo) async {
                try {
                  await _startRuntime(path, seedDemo: seedDemo);
                } on Object catch (error) {
                  if (mounted) {
                    setState(() {
                      _loading = false;
                      _recommendedRoot = path;
                      _error = localizedServiceError(error, isZh: true);
                    });
                  }
                }
              },
            ),
    );
  }
}

typedef _CapturedSelection = ({
  String? taskId,
  String? customerId,
  String? orderId,
  DetailExtensionType? customerExtension,
  OrderExtensionType? orderExtension,
});

Future<_CapturedSelection> _captureSelection(
  DriftTaskRepository tasks,
  DriftCustomerRepository customers,
  DriftOrderRepository orders,
) async {
  const selectTask = bool.fromEnvironment('FLY_CAPTURE_SELECT_TASK');
  const selectCustomer = bool.fromEnvironment('FLY_CAPTURE_SELECT_CUSTOMER');
  const selectOrder = bool.fromEnvironment('FLY_CAPTURE_SELECT_ORDER');
  const customerPanel = String.fromEnvironment(
    'FLY_CAPTURE_CUSTOMER_EXTENSION',
  );
  const orderPanel = String.fromEnvironment('FLY_CAPTURE_ORDER_EXTENSION');
  const route = String.fromEnvironment(
    'FLY_INITIAL_ROUTE',
    defaultValue: '/customers/today',
  );
  String? taskId;
  String? customerId;
  String? orderId;
  if (selectTask) {
    final values = route.startsWith('/tasks/list/')
        ? await tasks
              .watchTasksForList(route.substring('/tasks/list/'.length))
              .first
        : await tasks.watchTodayTasks(DateTime.now()).first;
    taskId = values.firstOrNull?.id;
  }
  if (selectCustomer) {
    final values = await customers
        .watchCustomers(
          const CustomerQuery(projection: CustomerProjection.today),
        )
        .first;
    customerId = values.firstOrNull?.id;
  }
  if (selectOrder) {
    final values = await orders
        .watchOrders(const OrderQuery(projection: OrderProjection.all))
        .first;
    if (values.isNotEmpty) {
      orderId = values
          .firstWhere(
            (order) => order.salesAmount > 0,
            orElse: () => values.first,
          )
          .id;
    }
  }
  return (
    taskId: taskId,
    customerId: customerId,
    orderId: orderId,
    customerExtension: customerId == null || customerPanel.isEmpty
        ? null
        : switch (customerPanel) {
            'notes' => DetailExtensionType.notes,
            'followUps' => DetailExtensionType.followUps,
            _ => DetailExtensionType.none,
          },
    orderExtension: orderId == null || orderPanel.isEmpty
        ? null
        : switch (orderPanel) {
            'orderDetails' => OrderExtensionType.orderDetails,
            'financial' => OrderExtensionType.financial,
            'notes' => OrderExtensionType.notes,
            _ => OrderExtensionType.none,
          },
  );
}

class _BootstrapLoading extends StatelessWidget {
  const _BootstrapLoading();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator.adaptive()));
}

class FlyFirstRunPage extends StatefulWidget {
  const FlyFirstRunPage({
    required this.service,
    required this.recommendedRoot,
    required this.onReady,
    this.error,
    super.key,
  });

  final FlyDataRootService service;
  final String recommendedRoot;
  final String? error;
  final Future<void> Function(String path, bool seedDemo) onReady;

  @override
  State<FlyFirstRunPage> createState() => _FlyFirstRunPageState();
}

class _FlyFirstRunPageState extends State<FlyFirstRunPage> {
  late final TextEditingController _path;
  bool _busy = false;
  bool _seedDemo = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _path = TextEditingController(text: widget.recommendedRoot);
    _error = widget.error;
  }

  @override
  void didUpdateWidget(covariant FlyFirstRunPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.error != widget.error) _error = widget.error;
  }

  @override
  void dispose() {
    _path.dispose();
    super.dispose();
  }

  Future<void> _chooseFolder() async {
    final selected = await getDirectoryPath(
      initialDirectory: _path.text.trim().isEmpty ? null : _path.text.trim(),
      confirmButtonText: '选择此文件夹',
    );
    if (selected != null) setState(() => _path.text = selected);
  }

  Future<void> _continue() async {
    final path = _path.text.trim();
    if (path.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final inspection = await widget.service.inspect(path);
      var useExisting = false;
      var migrateLegacy = false;
      if (inspection.hasDatabase && mounted) {
        useExisting =
            await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('发现已有 Fly 数据'),
                content: const Text('此目录已有 fly.db。确认使用它并保留其中的数据？'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('使用已有数据'),
                  ),
                ],
              ),
            ) ??
            false;
        if (!useExisting) return;
      } else if (inspection.hasLegacyDatabase && mounted) {
        migrateLegacy =
            await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('迁移现有 Fly 数据'),
                content: const Text('检测到旧版本数据库。Fly 会复制数据库和附件到新目录，并保留原文件作为回退。'),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('取消'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialogContext, true),
                    child: const Text('迁移并继续'),
                  ),
                ],
              ),
            ) ??
            false;
        if (!migrateLegacy) return;
      }
      await widget.service.prepareFirstRun(
        path,
        useExistingDatabase: useExisting,
        migrateLegacyDatabase: migrateLegacy,
      );
      await widget.onReady(
        inspection.path,
        _seedDemo && !useExisting && !migrateLegacy,
      );
    } on Object catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.flight_rounded,
                size: 42,
                color: FlyColors.accent,
              ),
              const SizedBox(height: 18),
              Text(
                '欢迎使用 Fly',
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              const Text(
                '请选择数据保存目录。这里会保存客户、订单、任务、数据库、附件和备份。建议使用“文档\\FlyData”，不要放在桌面。',
              ),
              const SizedBox(height: 8),
              const Text(
                '完成设置后，本机后台服务默认随当前用户登录启动，关闭窗口后继续运行。可在设置 → 后台服务中关闭或手动停止。',
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('first-run-data-root'),
                      controller: _path,
                      readOnly: true,
                      decoration: const InputDecoration(
                        labelText: 'Fly 数据目录',
                        prefixIcon: Icon(Icons.folder_outlined),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _busy ? null : _chooseFolder,
                    child: const Text('选择文件夹'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _seedDemo,
                onChanged: _busy
                    ? null
                    : (value) => setState(() => _seedDemo = value ?? false),
                title: const Text('添加演示数据（可选）'),
                subtitle: const Text('默认创建空白工作区。演示数据会真实保存在所选目录中，建议使用单独的测试目录。'),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: const TextStyle(color: FlyColors.danger)),
              ],
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  key: const ValueKey('first-run-start'),
                  onPressed: _busy ? null : _continue,
                  icon: _busy
                      ? const SizedBox.square(
                          dimension: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.arrow_forward, size: 17),
                  label: const Text('选择文件夹并开始'),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
