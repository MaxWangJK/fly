import 'package:fly/features/customers/presentation/customer_note_board.dart';
import 'package:fly/features/files/presentation/business_files_panel.dart';
import 'package:flutter/gestures.dart';
import 'package:fly/features/customers/domain/customer.dart';
import 'package:fly/features/customers/presentation/customer_detail_panel.dart';
import 'package:fly/features/customers/presentation/customer_note_drafts.dart';
import 'package:flutter/foundation.dart';
import 'package:drift/drift.dart' show Value;

import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/app/shell/business_details.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/core/storage/data_root_providers.dart';
import 'package:fly/features/customers/data/drift_customer_repository.dart';
import 'package:fly/features/customers/presentation/customer_followup_dialog.dart';
import 'package:fly/features/files/data/business_file_index.dart';
import 'package:fly/features/files/data/managed_file_repository.dart';
import 'package:fly/features/files/data/managed_file_storage.dart';
import 'package:fly/features/orders/data/drift_order_repository.dart';
import 'package:fly/features/tasks/data/drift_task_repository.dart';
import 'package:fly/features/tasks/presentation/task_detail_panel.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';
import 'package:fly/shared/design_system/scrollable_record_table.dart';
import 'package:fly/shared/design_system/workspace_list_columns.dart';

import 'input_continuity_widget_test.dart' as ui;

void main() {
  late AppDatabase db;
  late Directory root;
  late DriftCustomerRepository customers;
  late DriftOrderRepository orders;
  setUp(() async {
    db = AppDatabase(NativeDatabase.memory());
    await db.ensureBuiltInData();
    root = await Directory.systemTemp.createTemp('fly-detail-workflow-');
    customers = DriftCustomerRepository(db);
    orders = DriftOrderRepository(db);
  });
  tearDown(() async {
    await db.close();
    await root.delete(recursive: true);
  });
  Future<void> mount(
    WidgetTester tester,
    Widget child, {
    bool phone = false,
  }) async {
    ui.viewport(tester, phone);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(db),
          dataRootPathProvider.overrideWithValue(root.path),
        ],
        child: ui.app(child, phone: phone),
      ),
    );
    await ui.settle(tester);
  }

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await ui.settle(tester);
    debugDefaultTargetPlatformOverride = null;
  }

  test('empty customer and order roots stay virtual; no database folders are created by reading', () async {
    await customers.createCustomer(name: 'GS');
    final index = BusinessFileIndex(db);
    final snapshot = await index.load();
    expect(snapshot.folders(null), isEmpty);
    expect(await db.select(db.fileFolders).get(), isEmpty);
  });
  test('legacy attachments and new folders project as GS / GS001wpc without replacing IDs', () async {
    final customer = await customers.createCustomer(name: 'GS');
    final order = await orders.createOrder(
      customerId: customer.id,
      orderNumber: 'GS001wpc',
    );
    final index = BusinessFileIndex(db);
    Future<void> old(String id, String owner, String ownerId, String name) => db
        .into(db.attachments)
        .insert(
          AttachmentsCompanion.insert(
            id: id,
            ownerType: owner,
            ownerId: ownerId,
            fileName: name,
            originalName: name,
            relativePath: 'attachments/$name',
            mimeType: const Value('application/pdf'),
            fileSize: 3,
            createdAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
        )
        .then((_) {});
    await old('card', 'customer', customer.id, 'card.pdf');
    await old('pi', 'order', order.id, 'PI.pdf');
    await old('co', 'order', order.id, 'CO.pdf');
    var snapshot = await index.load();
    final gs = snapshot.folders(null).single;
    expect(gs.name, 'GS');
    expect(snapshot.contents(gs.id).single.id, 'card');
    final pi = snapshot.folders(gs.id).single;
    expect(pi.name, 'GS001wpc');
    expect(snapshot.contents(pi.id).map((f) => f.id), ['co', 'pi']);
    await index.createFolder('客户的产品', gs);
    await index.createFolder('报关资料', pi);
    await index.createFolder('生产图', pi);
    snapshot = await index.load();
    expect(
      snapshot.folders(gs.id).map((f) => f.name),
      containsAll(['GS001wpc', '客户的产品']),
    );
    expect(
      snapshot.folders(pi.id).map((f) => f.name),
      containsAll(['报关资料', '生产图']),
    );
    expect((await db.select(db.attachments).get()).map((f) => f.ownerType), [
      'customer',
      'order',
      'order',
    ]);
    final owner = await index.ensureOwner(customer.id, orderId: order.id);
    await ManagedFileRepository(db).commit(
      const ImportedFile(
        id: 'new',
        relativePath: 'files/new.jpg',
        name: 'new.jpg',
        size: 1,
        sha256: 'fake-test-hash',
      ),
      folderId: owner,
    );
    snapshot = await index.load();
    expect(snapshot.contents(pi.id).map((f) => f.id), contains('new'));
  });
  test('note ordering is durable, rejects foreign IDs and is not undone by a stale editor save', () async {
    final c = await customers.createCustomer(name: 'GS');
    final a = await customers.addNote(c.id, content: 'A');
    final b = await customers.addNote(c.id, content: 'B');
    expect((await customers.watchNotes(c.id).first).map((n) => n.id), [
      a.id,
      b.id,
    ]);
    await customers.reorderNotes(c.id, [b.id, a.id]);
    await customers.saveNote(a.copyWith(content: 'A edited'));
    expect((await customers.watchNotes(c.id).first).map((n) => n.id), [
      b.id,
      a.id,
    ]);
    await expectLater(
      customers.reorderNotes(c.id, [a.id, 'other-customer-note']),
      throwsStateError,
    );
    expect((await customers.watchNotes(c.id).first).first.id, b.id);
  });
  test('month follow-up presets clamp to real calendar months', () {
    expect(
      customerFollowUpPresetDate(DateTime(2027, 1, 31), 30),
      DateTime(2027, 2, 28),
    );
    expect(
      customerFollowUpPresetDate(DateTime(2027, 1, 31), 60),
      DateTime(2027, 3, 31),
    );
    expect(
      customerFollowUpPresetDate(DateTime(2028, 1, 31), 30),
      DateTime(2028, 2, 29),
    );
  });
  test(
    'note draft survives failed save and retries without duplicate records',
    () async {
      final c = await customers.createCustomer(name: 'GS');
      final repository = _FailingNoteRepository(db);
      final draft = CustomerNoteDraft(repository: repository, customerId: c.id)
        ..text = 'Keep this draft';
      await expectLater(draft.flush(), throwsStateError);
      expect(draft.dirty, isTrue);
      expect(draft.text, 'Keep this draft');
      expect(await customers.watchNotes(c.id).first, isEmpty);
      repository.reject = false;
      await draft.flush();
      draft.text = 'Keep this draft 15';
      await Future.wait([draft.flush(), draft.flush()]);
      expect(
        (await customers.watchNotes(c.id).first).single.content,
        'Keep this draft 15',
      );
      expect(draft.dirty, isFalse);
    },
  );
  testWidgets(
    'business files folder navigation and blank-space context creation share durable ownership',
    (tester) async {
      final c = (await tester.runAsync(
        () => customers.createCustomer(name: 'GS'),
      ))!;
      await mount(tester, BusinessFilesPanel(customerId: c.id));
      final blank = find.text('拖入文件，或新建文件夹');
      await tester.tapAt(
        tester.getCenter(blank),
        buttons: kSecondaryMouseButton,
      );
      await ui.settle(tester);
      await tester.tap(find.text('新建文件夹').last);
      await ui.settle(tester);
      await tester.enterText(find.byType(TextField).last, '客户的产品');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(FilledButton),
        ),
      );
      await ui.settle(tester);
      expect(find.text('客户的产品'), findsOneWidget);
      await tester.tap(find.text('客户的产品'));
      await ui.settle(tester);
      final snapshot = (await tester.runAsync(
        () => BusinessFileIndex(db).load(),
      ))!;
      final gs = snapshot.folders(null).single;
      final folder = snapshot.folders(gs.id).single;
      expect(folder.customerId, c.id);
      expect(folder.name, '客户的产品');
      expect(find.text('拖入文件，或新建文件夹'), findsOneWidget);
      await dispose(tester);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'successive new note cards create separate records and keep the first editor',
    (tester) async {
      final c = (await tester.runAsync(
        () => customers.createCustomer(name: 'GS'),
      ))!;
      await mount(
        tester,
        SingleChildScrollView(child: CustomerNoteBoard(customerId: c.id)),
      );
      await tester.tap(find.byType(TextField).first);
      await tester.enterText(find.byType(TextField).first, 'First note 15');
      FocusManager.instance.primaryFocus?.unfocus();
      await ui.settle(tester);
      expect(
        (await tester.runAsync(() => customers.watchNotes(c.id).first))!
            .single
            .content,
        'First note 15',
      );
      await tester.tap(find.byKey(const ValueKey('customer-add-note')));
      await ui.settle(tester);
      await tester.tap(find.byType(TextField).last);
      await tester.enterText(find.byType(TextField).last, 'Second note');
      FocusManager.instance.primaryFocus?.unfocus();
      await ui.settle(tester);
      final notes = (await tester.runAsync(
        () => customers.watchNotes(c.id).first,
      ))!;
      expect(notes.map((n) => n.content), ['First note 15', 'Second note']);
      expect(notes.map((n) => n.id).toSet(), hasLength(2));
      await dispose(tester);
      expect(tester.takeException(), isNull);
    },
  );
  for (final phone in [false, true]) {
    testWidgets(
      'customer sections and inline notes preserve focus phone=$phone',
      (tester) async {
        final (c, a, b) = (await tester.runAsync(() async {
          final c = await customers.createCustomer(name: 'GS');
          await orders.createOrder(customerId: c.id, orderNumber: 'GS001wpc');
          final a = await customers.addNote(c.id, content: 'Preference A');
          final b = await customers.addNote(c.id, content: 'Preference B');
          return (c, a, b);
        }))!;
        await mount(tester, CustomerDetailBody(id: c.id), phone: phone);
        expect(find.text('基本信息'), findsOneWidget);
        expect(find.text('文件'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('customer-order-summary')),
          findsNothing,
        );
        final field = find.descendant(
          of: find.byKey(ValueKey(a.id)),
          matching: find.byType(TextField),
        );
        await tester.ensureVisible(field);
        await tester.tap(field);
        await tester.enterText(field, 'Preference A 15');
        final state = tester.state(
          find.descendant(of: field, matching: find.byType(EditableText)),
        );
        await tester.tap(find.text('订单').first);
        await ui.settle(tester);
        expect(find.text('GS001wpc'), findsOneWidget);
        await tester.tap(find.text('概览').first);
        await ui.settle(tester);
        expect(
          tester.state(
            find.descendant(of: field, matching: find.byType(EditableText)),
          ),
          same(state),
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await ui.settle(tester);
        expect(
          (await tester.runAsync(() => customers.watchNotes(c.id).first))!
              .first
              .content,
          'Preference A 15',
        );
        final reorder = tester.widget<ReorderableListView>(
          find.byType(ReorderableListView),
        );
        reorder.onReorderItem!(0, 1);
        await ui.settle(tester);
        expect(
          (await tester.runAsync(() => customers.watchNotes(c.id).first))!
              .map((n) => n.id),
          [b.id, a.id],
        );
        await dispose(tester);
        expect(tester.takeException(), isNull);
      },
    );
    testWidgets(
      'task title and notes share one surface, attributes stay expanded phone=$phone',
      (tester) async {
        final task = (await tester.runAsync(
          () => DriftTaskRepository(db).createTask(title: '明天打电话给司机，检查货物'),
        ))!;
        await mount(tester, TaskDetailPanel(taskId: task.id), phone: phone);
        final surface = find.byKey(const ValueKey('task-document-editor'));
        expect(
          find.descendant(of: surface, matching: find.byType(TextField)),
          findsNWidgets(2),
        );
        final title = find
            .descendant(of: surface, matching: find.byType(TextField))
            .first;
        expect(
          tester.widget<TextField>(title).style!.fontWeight,
          FontWeight.w700,
        );
        await tester.enterText(title, '司机电话 15');
        await tester.enterText(
          find.byKey(const ValueKey('task-description-input')),
          '附加说明 https://example.com',
        );
        await tester.pump(const Duration(seconds: 2));
        await ui.settle(tester);
        final saved = await tester.runAsync(
          () => DriftTaskRepository(db).watchTask(task.id).first,
        );
        expect(saved!.title, '司机电话 15');
        expect(saved.description, contains('附加说明'));
        expect(find.byType(ExpansionTile), findsNothing);
        expect(find.text('优先级'), findsNothing);
        await dispose(tester);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'follow-up form validates and saves the typed record instead of a placeholder',
    (tester) async {
      final c = (await tester.runAsync(
        () => customers.createCustomer(name: 'GS'),
      ))!;
      await mount(
        tester,
        Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => CustomerFollowUpDialog(customer: c),
            ),
            child: const Text('Open'),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await ui.settle(tester);
      await tester.tap(find.text('保存跟进'));
      await ui.settle(tester);
      expect(
        await tester.runAsync(() => customers.watchFollowUps(c.id).first),
        isEmpty,
      );
      await tester.enterText(
        find.byKey(const ValueKey('customer-followup-input')),
        '确认样品，周五发送报价',
      );
      await tester.tap(find.text('保存跟进'));
      await ui.settle(tester);
      expect(
        (await tester.runAsync(() => customers.watchFollowUps(c.id).first))!
            .single
            .content,
        '确认样品，周五发送报价',
      );
      await dispose(tester);
    },
  );
  for (final width in [300.0, 480.0, 900.0]) {
    testWidgets(
      'table headings remain single-line and aligned at width $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final columns = WorkspaceListColumns(
          primary: const Text('客户名称'),
          secondary: const Text('国家'),
          status: const Text('客户状态'),
          date: const Text('最近跟进'),
        );
        await tester.pumpWidget(
          ui.app(
            FlyScrollableRecordTable(
              children: [
                WorkspaceListHeader(child: columns),
                const Expanded(child: SizedBox()),
              ],
            ),
          ),
        );
        for (final name in ['客户名称', '国家', '客户状态', '最近跟进']) {
          final text = tester.renderObject<RenderParagraph>(find.text(name));
          expect(text.maxLines, 1);
          expect(text.didExceedMaxLines, isFalse);
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}

class _FailingNoteRepository extends DriftCustomerRepository {
  _FailingNoteRepository(super.db);
  bool reject = true;
  @override
  Future<CustomerNote> addNote(String customerId, {required String content}) {
    if (reject) throw StateError('synthetic save failure');
    return super.addNote(customerId, content: content);
  }
}
