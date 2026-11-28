// Explicit Windows Profile-mode fixture. Not a production entry point.
// It uses the actual FlyApp/repositories with a synthetic in-memory database.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kProfileMode;
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fly/app/app.dart';
import 'package:fly/app/settings/navigation_settings.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/features/customers/data/drift_customer_repository.dart';
import 'package:fly/features/customers/domain/customer.dart';
import 'package:fly/features/customers/presentation/customer_providers.dart';
import 'package:fly/features/files/data/file_browser_query.dart';
import 'package:fly/features/files/data/managed_file_repository.dart';
import 'package:fly/features/files/data/managed_file_storage.dart';
import 'package:fly/features/files/presentation/file_providers.dart';
import 'package:fly/features/tasks/data/drift_task_repository.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';

Future<void> main(List<String> arguments) async {
  if (arguments.length != 1 || !Platform.isWindows || !kProfileMode) {
    throw ArgumentError('Supply one report path on Windows.');
  }
  final report = File(arguments.single).absolute;
  final metrics = <String, Object?>{
    'mode': 'native Windows Profile, instrumented hidden window',
    'data': 'synthetic in-memory DB, original UI and repositories',
    'serviceTransportIncluded': false,
    'foregroundFpsClaim': false,
    'logicalProcessors': Platform.numberOfProcessors,
    'osVersion': Platform.operatingSystemVersion,
    'pid': pid,
    'date': DateTime.now().toUtc().toIso8601String(),
  };
  AppDatabase? db;
  ProviderContainer? scope;
  Timer? driver;
  final frames = <FrameTiming>[];
  final frameworkErrors = <String>[];
  final previousErrorHandler = FlutterError.onError;
  FlutterError.onError = (details) {
    frameworkErrors.add(details.exception.runtimeType.toString());
  };
  void timing(List<FrameTiming> values) => frames.addAll(values);
  final fixture = await Directory.systemTemp.createTemp('fly-ui-profile-');
  Future<double> cpu() async {
    final result = await Process.run('powershell.exe', [
      '-NoProfile',
      '-NonInteractive',
      '-Command',
      '(Get-Process -Id $pid).CPU',
    ]);
    if (result.exitCode != 0) throw StateError('cpu_sample_failed');
    return double.parse('${result.stdout}'.trim());
  }

  try {
    metrics['stage'] = 'fixture';
    WidgetsFlutterBinding.ensureInitialized();
    db = AppDatabase(NativeDatabase.memory());
    final customers = DriftCustomerRepository(db);
    final tasks = DriftTaskRepository(db);
    final files = ManagedFileRepository(db);
    final customerIds = <String>[];
    final seed = Stopwatch()..start();
    await db.ensureBuiltInData();
    final today = DateTime.now();
    await db.transaction(() async {
      for (var i = 0; i < 1000; i++) {
        final customer = await customers.createCustomer(
          name: 'Synthetic customer $i',
          country: i.isEven ? 'France' : 'United States',
        );
        customerIds.add(customer.id);
        await tasks.createTask(
          title: 'Synthetic task $i',
          dueDate: DateTime(today.year, today.month, today.day),
        );
        await files.commit(
          ImportedFile(
            id: 'synthetic-file-$i',
            relativePath: 'files/synthetic-$i.pdf',
            name: 'Synthetic document $i.pdf',
            size: 2048,
            sha256: i.toRadixString(16).padLeft(64, '0'),
          ),
        );
      }
    });
    metrics['fixtureSetupMs'] = seed.elapsedMilliseconds;
    metrics['counts'] = {
      'customers':
          (await customers
                  .watchCustomers(
                    const CustomerQuery(projection: CustomerProjection.all),
                  )
                  .first)
              .length,
      'tasks': (await tasks.watchAllTasks().first).length,
      'fileIndices': (await files.watchAll().first).length,
    };
    final queryTimes = <String, int>{};
    Future<void> query(
      String name,
      Future<Object?> Function() operation,
    ) async {
      final watch = Stopwatch()..start();
      await operation();
      queryTimes[name] = watch.elapsedMicroseconds;
    }

    await query(
      'customersUs',
      () => customers
          .watchCustomers(
            const CustomerQuery(projection: CustomerProjection.all),
          )
          .first,
    );
    await query('tasksUs', () => tasks.watchAllTasks().first);
    await query(
      'filesUs',
      () =>
          FileBrowserQuery(db!).watch(collection: FileCollection.recent).first,
    );
    metrics['queries'] = queryTimes;
    final nav = NavigationSettingsController(db);
    await nav.ready;
    await nav.update(const NavigationSettings(dashboardVisible: true));
    nav.dispose();
    scope = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(db),
        managedFileStorageProvider.overrideWithValue(
          ManagedFileStorage(fixture.path),
        ),
      ],
    );
    final boundary = GlobalKey();
    SchedulerBinding.instance.addTimingsCallback(timing);
    // The copied test runner suppresses Show(). Force native frames only for
    // this bounded driver. This is not a foreground compositor/FPS benchmark.
    driver = Timer.periodic(
      const Duration(milliseconds: 16),
      (_) => SchedulerBinding.instance.scheduleForcedFrame(),
    );
    final startup = Stopwatch()..start();
    metrics['stage'] = 'first_raster';
    runApp(
      UncontrolledProviderScope(
        container: scope,
        child: RepaintBoundary(key: boundary, child: const FlyApp()),
      ),
    );
    await WidgetsBinding.instance.waitUntilFirstFrameRasterized.timeout(
      const Duration(seconds: 15),
    );
    metrics['fixtureUiFirstRasterMs'] = startup.elapsedMilliseconds;
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final logicalSize = boundary.currentContext!.size!;
    metrics['logicalSize'] = {
      'width': logicalSize.width,
      'height': logicalSize.height,
    };
    metrics['dpr'] = View.of(boundary.currentContext!).devicePixelRatio;
    final router = scope.read(appRouterProvider);
    metrics['stage'] = 'ui_driver';
    final routes = <String, List<int>>{};
    Future<void> route(String path) async {
      final watch = Stopwatch()..start();
      router.go(path);
      await SchedulerBinding.instance.endOfFrame.timeout(
        const Duration(seconds: 5),
      );
      routes.putIfAbsent(path, () => []).add(watch.elapsedMicroseconds);
      await Future<void>.delayed(const Duration(milliseconds: 160));
    }

    Future<void> scroll() async {
      final positions = <ScrollPosition>[];
      void visit(Element element) {
        if (element is StatefulElement && element.state is ScrollableState) {
          final position = (element.state as ScrollableState).position;
          if (position.hasContentDimensions && position.maxScrollExtent > 600) {
            positions.add(position);
          }
        }
        element.visitChildElements(visit);
      }

      (boundary.currentContext! as Element).visitChildElements(visit);
      positions.sort((a, b) => b.maxScrollExtent.compareTo(a.maxScrollExtent));
      if (positions.isEmpty) return;
      final position = positions.first;
      for (var i = 0; i < 4; i++) {
        await position
            .animateTo(
              math.min(position.maxScrollExtent, position.pixels + 800),
              duration: const Duration(milliseconds: 240),
              curve: Curves.linear,
            )
            .timeout(const Duration(seconds: 5));
      }
    }

    for (var round = 0; round < 2; round++) {
      for (final path in [
        '/customers/all',
        '/tasks/today',
        '/files',
        '/calendar',
        '/matrix',
        '/dashboard',
      ]) {
        await route(path);
        if (['/customers/all', '/tasks/today', '/files'].contains(path)) {
          await scroll();
        }
      }
      scope.read(themeModeProvider.notifier).state = round.isEven
          ? ThemeMode.dark
          : ThemeMode.light;
    }
    await route('/customers/all');
    for (final id in customerIds.take(20)) {
      scope.read(selectedCustomerIdProvider.notifier).state = id;
      await SchedulerBinding.instance.endOfFrame;
    }
    scope.read(customerSearchProvider.notifier).state = 'Synthetic customer 99';
    await scope.read(
      customerListProvider((
        projection: CustomerProjection.all,
        categoryId: null,
      )).future,
    );
    scope.read(customerSearchProvider.notifier).state = '';
    await Future<void>.delayed(const Duration(milliseconds: 500));
    metrics['routeFirstFrameUs'] = routes;
    metrics['workingSetBytes'] = ProcessInfo.currentRss;
    metrics['peakWorkingSetBytes'] = ProcessInfo.maxRss;
    driver.cancel();
    driver = null;
    await Future<void>.delayed(const Duration(seconds: 2));
    SchedulerBinding.instance.removeTimingsCallback(timing);
    metrics['stage'] = 'idle_sample';
    final firstCpu = await cpu();
    final idle = Stopwatch()..start();
    await Future<void>.delayed(const Duration(seconds: 10));
    final lastCpu = await cpu();
    metrics['idleSampleMs'] = idle.elapsedMilliseconds;
    metrics['idleSingleCoreCpuPercent'] =
        (lastCpu - firstCpu) / (idle.elapsedMilliseconds / 1000) * 100;
    double percentile(Iterable<int> values, double fraction) {
      final sorted = values.toList()..sort();
      return sorted.isEmpty
          ? 0
          : sorted[(sorted.length * fraction).floor().clamp(
                  0,
                  sorted.length - 1,
                )] /
                1000;
    }

    metrics['nativeFrames'] = frames.length;
    metrics['buildP50Ms'] = percentile(
      frames.map((f) => f.buildDuration.inMicroseconds),
      .5,
    );
    metrics['buildP95Ms'] = percentile(
      frames.map((f) => f.buildDuration.inMicroseconds),
      .95,
    );
    metrics['rasterP50Ms'] = percentile(
      frames.map((f) => f.rasterDuration.inMicroseconds),
      .5,
    );
    metrics['rasterP95Ms'] = percentile(
      frames.map((f) => f.rasterDuration.inMicroseconds),
      .95,
    );
    metrics['buildOver16_7ms'] = frames
        .where((f) => f.buildDuration.inMicroseconds > 16700)
        .length;
    metrics['buildMaxMs'] = percentile(
      frames.map((f) => f.buildDuration.inMicroseconds),
      1,
    );
    metrics['rasterMaxMs'] = percentile(
      frames.map((f) => f.rasterDuration.inMicroseconds),
      1,
    );
    metrics['rasterOver16_7ms'] = frames
        .where((f) => f.rasterDuration.inMicroseconds > 16700)
        .length;
    metrics['status'] = frames.length < 100
        ? 'unverified_insufficient_native_timings'
        : 'measured';
  } catch (error) {
    metrics['status'] = 'failed';
    metrics['errorType'] = error.runtimeType.toString();
  } finally {
    driver?.cancel();
    runApp(const SizedBox.shrink());
    await Future<void>.delayed(const Duration(milliseconds: 200));
    scope?.dispose();
    await db?.close();
    FlutterError.onError = previousErrorHandler;
    metrics['frameworkErrorTypes'] = frameworkErrors;
    if (frameworkErrors.isNotEmpty) metrics['status'] = 'failed_ui_errors';
    await fixture.delete(recursive: true);
    await report.parent.create(recursive: true);
    await report.writeAsString(
      const JsonEncoder.withIndent('  ').convert(metrics),
    );
    exit(metrics['status'] == 'measured' ? 0 : 1);
  }
}
