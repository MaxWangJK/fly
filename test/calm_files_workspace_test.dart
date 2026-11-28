import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/app/app.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/storage/data_root_providers.dart';
import 'package:fly/features/customers/data/drift_customer_repository.dart';
import 'package:fly/features/files/data/managed_file_repository.dart';
import 'package:fly/features/files/data/managed_file_storage.dart';
import 'package:fly/features/files/presentation/file_workspace_status.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';
import 'package:fly/shared/attachments/attachment_providers.dart';
import 'package:fly/shared/attachments/attachment_storage.dart';

import 'input_continuity_widget_test.dart' as ui;

class _Opener extends PlatformAttachmentOpener {
  final opened = <String>[];
  @override
  Future<void> open(String path) async {
    opened.add(path);
  }
}

void main() {
  testWidgets(
    'file type filters, local availability and keyboard preview use real metadata',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = AppDatabase(NativeDatabase.memory());
      final root = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('fly-calm-files-'),
      ))!;
      await tester.runAsync(() async {
        await db.ensureBuiltInData();
        final repo = ManagedFileRepository(db);
        for (final name in [
          'photo.png',
          'invoice.pdf',
          'clip.mp4',
          'archive.zip',
        ]) {
          final file = File('${root.path}/files/$name');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(
            name.endsWith('.png')
                ? base64Decode(
                    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+a2ioAAAAASUVORK5CYII=',
                  )
                : [1, 2, 3],
          );
          await repo.commit(
            ImportedFile(
              id: name,
              relativePath: 'files/$name',
              name: name,
              size: 3,
              sha256: name,
            ),
          );
        }
        expect(
          FileKindFilter.images.matches((await repo.find('photo.png'))!),
          isTrue,
        );
        expect(
          FileKindFilter.documents.matches((await repo.find('invoice.pdf'))!),
          isTrue,
        );
        expect(
          FileKindFilter.videos.matches((await repo.find('clip.mp4'))!),
          isTrue,
        );
        expect(
          FileKindFilter.other.matches((await repo.find('archive.zip'))!),
          isTrue,
        );
      });
      final opener = _Opener();
      final scope = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          dataRootPathProvider.overrideWithValue(root.path),
          attachmentOpenerProvider.overrideWithValue(opener),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(container: scope, child: const FlyApp()),
      );
      await ui.settle(tester);
      scope.read(appRouterProvider).go('/files');
      await ui.settle(tester);
      await tester.tap(find.byKey(const ValueKey('files-settings')));
      await ui.settle(tester);
      await tester.tap(
        find.widgetWithText(CheckedPopupMenuItem<FileKindFilter>, '图片'),
      );
      await ui.settle(tester);
      expect(find.byKey(const ValueKey('file-item-photo.png')), findsOneWidget);
      expect(find.byKey(const ValueKey('file-item-invoice.pdf')), findsNothing);
      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('files-kind-chip')),
          matching: find.byIcon(Icons.close),
        ),
      );
      await ui.settle(tester);
      final file = find.byKey(const ValueKey('file-item-invoice.pdf'));
      await tester.tap(file);
      await ui.settle(tester);
      expect(opener.opened, isEmpty);
      expect(find.text('本地可用'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await ui.settle(tester);
      expect(find.text('使用系统程序打开'), findsOneWidget);
      expect(opener.opened, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await ui.settle(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await ui.settle(tester);
      expect(opener.opened.single, endsWith('invoice.pdf'));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      scope.dispose();
      await ui.settle(tester);
      await tester.runAsync(() async {
        await db.close();
        await root.delete(recursive: true);
      });
      await tester.pump(Duration.zero);
    },
  );

  testWidgets(
    'command follow-up saves through the existing customer composer',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = AppDatabase(NativeDatabase.memory());
      final customer = await tester.runAsync(() async {
        await db.ensureBuiltInData();
        return DriftCustomerRepository(db)
            .createCustomer(name: 'Command customer');
      });
      final scope = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(container: scope, child: const FlyApp()),
      );
      await ui.settle(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await ui.settle(tester);
      await tester.tap(find.text('记录客户跟进'));
      await ui.settle(tester);
      await tester.tap(find.text('Command customer').last);
      await ui.settle(tester);
      await tester.enterText(
        find.byKey(const ValueKey('new-followup-input')),
        'Confirm the sample colour',
      );
      await tester.tap(find.byKey(const ValueKey('save-customer-record')));
      await ui.settle(tester);
      expect(
        (await tester.runAsync(
          () => DriftCustomerRepository(db).watchFollowUps(customer!.id).first,
        ))!.single.content,
        'Confirm the sample colour',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      scope.dispose();
      await ui.settle(tester);
      await tester.runAsync(db.close);
      await tester.pump(Duration.zero);
    },
  );
}
