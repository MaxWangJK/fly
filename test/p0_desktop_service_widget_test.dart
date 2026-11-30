import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/app/app.dart';
import 'package:fly/core/local_service/credential_vault.dart';
import 'package:fly/core/local_service/desktop_repositories.dart';
import 'package:fly/core/local_service/desktop_service_controller.dart';
import 'package:fly/core/local_service/service_client.dart';
import 'package:fly/core/local_service/service_identity.dart';
import 'package:fly/core/local_service/service_preferences.dart';
import 'package:fly/core/storage/data_root_service.dart';
import 'package:fly/features/customers/presentation/customer_providers.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';
import 'package:fly/main.dart';

class _RealHttpOverrides extends HttpOverrides {}

void main() {
  final binary = File(
    Platform.environment['FLY_SERVICE_TEST_BINARY'] ??
        'build/windows/x64/runner/Release/fly_service/bin/fly_service.exe',
  ).absolute.path;
  testWidgets(
    'real desktop bootstrap reuses service, renders customer/task writes, backs up and reopens',
    (tester) async {
      final previousHttp = HttpOverrides.current;
      HttpOverrides.global = _RealHttpOverrides();
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      tester.view.physicalSize = const Size(1400, 950);
      tester.view.devicePixelRatio = 1;
      final temp = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('fly-p0-desktop-'),
      ))!;
      final root = '${temp.path}/FlyData';
      final support = Directory('${temp.path}/support');
      final roots = FlyDataRootService(
        supportDirectory: support,
        documentsDirectory: temp,
        platform: TargetPlatform.windows,
      );
      await tester.runAsync(() async {
        // Native integration must not install a login entry for a temporary DB.
        await const ServicePreferences(loginStartup: false).save(support);
        await roots.ensureStructure(root);
        await roots.saveDataRoot(root);
      });
      final canonical = (await tester.runAsync(
        () => Directory(root).resolveSymbolicLinks(),
      ))!;
      Future<void> settle([int count = 15]) async {
        for (var i = 0; i < count; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump(const Duration(milliseconds: 30));
        }
      }

      Future<T> action<T>(Future<T> Function() run) async {
        late Future<T> flight;
        var done = false;
        await tester.runAsync(() async {
          flight = run();
          flight.then<void>(
            (_) {
              done = true;
            },
            onError: (Object _, StackTrace _) {
              done = true;
            },
          );
        });
        for (var i = 0; i < 500 && !done; i++) {
          await settle(1);
        }
        expect(
          done,
          isTrue,
          reason:
              'native action must finish while UI transactions can progress',
        );
        return flight;
      }

      Future<void> boot() async {
        await tester.pumpWidget(
          FlyBootstrap(dataRootService: roots, serviceExecutable: binary),
        );
        for (
          var i = 0;
          i < 500 && find.byType(FlyApp).evaluate().isEmpty;
          i++
        ) {
          await settle(1);
        }
        expect(
          find.byType(FlyApp),
          findsOneWidget,
          reason: find
              .byType(Text)
              .evaluate()
              .map((e) => (e.widget as Text).data)
              .join(' | '),
        );
        await settle();
      }

      ServiceClient? independent;
      try {
        debugPrint("P0 before boot");
        await boot();
        debugPrint("P0 boot complete");
        var container = ProviderScope.containerOf(
          tester.element(find.byType(FlyApp)),
        );
        expect(
          container.read(customerRepositoryProvider),
          isA<DesktopCustomerRepository>(),
        );
        expect(
          container.read(taskRepositoryProvider),
          isA<DesktopTaskRepository>(),
        );
        final controller = container.read(desktopServiceProvider)!;
        final status = await tester.runAsync(
          () => controller.client.request('GET', '/v1/status'),
        );
        final servicePid = status!['pid'];
        expect(controller.preferences.keepRunning, isTrue);
        await tester.runAsync(
          () => controller.setPreferences(keepRunning: true),
        );
        final customer = await action(
          () => container
              .read(customerRepositoryProvider)
              .createCustomer(name: 'Service customer', country: 'PT'),
        );
        expect(customer, isNotNull);
        container.read(appRouterProvider).go('/customers/all');
        await settle();
        expect(find.text('Service customer'), findsWidgets);
        await action(
          () => container
              .read(taskRepositoryProvider)
              .createTask(title: 'Service task', dueDate: DateTime.now()),
        );
        container.read(appRouterProvider).go('/tasks/today');
        await settle();
        expect(find.text('Service task'), findsWidgets);
        debugPrint("P0 before backup");
        final backupPath = await action(() => controller.backup(true));
        debugPrint("P0 backup complete");
        expect(await tester.runAsync(() => File(backupPath!).exists()), isTrue);
        await settle(); // The backup remounts the runtime and its close handler.
        final closeReply = Completer<ByteData?>();
        // Exercise the same native close request as the Windows window runner.
        // ignore: deprecated_member_use
        tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'fly/window_lifecycle',
          const StandardMethodCodec().encodeMethodCall(
            const MethodCall('prepareClose'),
          ),
          closeReply.complete,
        );
        final reply = await action(() => closeReply.future);
        expect(const StandardMethodCodec().decodeEnvelope(reply!), isTrue);
        await tester.pumpWidget(const SizedBox());
        await settle();
        independent = await tester.runAsync(
          () => ServiceClient.connect(root, launch: false),
        );
        expect(
          (await tester.runAsync(
            () => independent!.request('GET', '/v1/status'),
          ))!['pid'],
          servicePid,
        );
        await boot();
        container = ProviderScope.containerOf(
          tester.element(find.byType(FlyApp)),
        );
        expect(
          (await action(
            () => container
                .read(desktopServiceProvider)!
                .client
                .request('GET', '/v1/tasks'),
          ))['items'],
          hasLength(1),
        );
        expect(tester.takeException(), isNull);
      } finally {
        try {
          await tester.pumpWidget(const SizedBox());
          await settle(5);
          await tester.runAsync(() async {
            try {
              independent ??= await ServiceClient.connect(root, launch: false);
              await independent!.stop();
            } catch (_) {
              /* Dedicated test root only. */
            }
            independent?.dispose();
            CredentialVault.system().delete(ServiceIdentity.key(canonical));
            // Stop acknowledges shutdown before Windows necessarily releases all
            // handles. This freshly created synthetic root must still be deleted;
            // retry only sharing violations, bounded to eight seconds.
            for (var attempt = 0; ; attempt++) {
              try {
                if (await temp.exists()) {
                  await temp.delete(recursive: true);
                }
                break;
              } on FileSystemException catch (error) {
                if (error.osError?.errorCode != 32 || attempt >= 39) {
                  rethrow;
                }
                await Future<void>.delayed(const Duration(milliseconds: 200));
              }
            }
            expect(await temp.exists(), isFalse);
          });
        } finally {
          HttpOverrides.global = previousHttp;
          debugDefaultTargetPlatformOverride = null;
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        }
      }
    },
    skip: !Platform.isWindows || !File(binary).existsSync(),
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
