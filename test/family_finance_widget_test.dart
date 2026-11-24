import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/app/app.dart';
import 'package:fly/app/settings/navigation_settings.dart';
import 'package:fly/app/settings/settings_center.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/features/family_finance/data/family_finance_repository.dart';
import 'package:fly/features/family_finance/domain/family_finance.dart';
import 'package:fly/features/family_finance/presentation/family_finance_editor.dart';
import 'package:fly/features/family_finance/presentation/family_finance_page.dart';
import 'package:fly/features/family_finance/presentation/family_finance_providers.dart';
import 'package:fly/features/tasks/presentation/task_providers.dart';

import 'input_continuity_widget_test.dart' as ui;

Future<void> seed(FamilyFinanceRepository repo) async {
  final now = DateTime.now();
  final month = familyMonth(now);
  await repo.saveAccount(
    const FamilyAccount(
      id: 'bank',
      name: '家庭储蓄',
      kind: FamilyAccountKind.bank,
      openingMinor: 856000,
    ),
  );
  await repo.saveAccount(
    const FamilyAccount(
      id: 'cash',
      name: '日常现金',
      kind: FamilyAccountKind.cash,
      openingMinor: 120000,
    ),
  );
  await repo.saveAccount(
    const FamilyAccount(
      id: 'credit',
      name: '信用账户',
      kind: FamilyAccountKind.credit,
      openingMinor: -36000,
    ),
  );
  for (final (id, title, amount) in [
    ('family-rent', '房租与居住', 320000),
    ('family-groceries', '买菜与食材', 180000),
    ('family-fruit', '水果零食', 40000),
    ('family-clothes', '衣服鞋包', 80000),
  ]) {
    await repo.savePlan(
      FamilyPlan(
        id: 'p-$id',
        name: title,
        kind: FamilyPlanKind.monthly,
        limitMinor: amount,
        month: month,
        categoryId: id,
      ),
    );
  }
  await repo.savePlan(
    FamilyPlan(
      id: 'total',
      name: '月度总预算',
      kind: FamilyPlanKind.total,
      limitMinor: 700000,
      month: month,
    ),
  );
  await repo.savePlan(
    const FamilyPlan(
      id: 'trip',
      name: '冬季家庭旅行',
      kind: FamilyPlanKind.project,
      limitMinor: 1200000,
      endDate: '2027-02-01',
    ),
  );
  for (final (id, cat, amount, note) in [
    ('e-food', 'family-groceries', 52300, '周末买菜与食材'),
    ('e-fruit', 'family-fruit', 18200, '水果采购'),
    ('e-clothes', 'family-clothes', 32600, '冬季衣物'),
  ]) {
    await repo.saveEntry(
      FamilyEntry(
        id: id,
        kind: FamilyEntryKind.expense,
        amountMinor: amount,
        accountId: 'bank',
        bookedDate: familyDate(now),
        categoryId: cat,
        note: note,
      ),
    );
  }
  await repo.saveSchedule(
    FamilySchedule(
      id: 'rent',
      name: '每月房租',
      amountMinor: 320000,
      categoryId: 'family-rent',
      accountId: 'bank',
      dayOfMonth: 25,
      startMonth: month,
    ),
  );
  await repo.createDebt(
    const FamilyDebt(
      id: 'lent',
      name: '亲友临时周转',
      party: '家庭往来',
      borrowed: false,
      openingMinor: 200000,
      dueDate: '2026-12-31',
    ),
  );
}

void main() {
  testWidgets(
    'large monthly ledger builds only visible rows and reaches the final entry',
    (tester) async {
      ui.viewport(tester, false);
      tester.view.physicalSize = const Size(1000, 700);
      final today = familyDate(DateTime.now());
      final book = FamilyBook(
        accounts: const [
          FamilyAccount(
            id: 'a',
            name: 'Test bank',
            kind: FamilyAccountKind.bank,
            openingMinor: 1000000,
          ),
        ],
        categories: const [
          FamilyCategory(
            id: 'c',
            name: 'Test category',
            income: false,
            colorValue: 0xff779977,
          ),
        ],
        entries: List.generate(
          1000,
          (i) => FamilyEntry(
            id: 'row$i',
            kind: FamilyEntryKind.expense,
            amountMinor: 100,
            accountId: 'a',
            categoryId: 'c',
            bookedDate: today,
            note: 'Entry $i',
          ),
        ),
      );
      final container = ProviderContainer(
        overrides: [
          familyFinanceBookProvider.overrideWith((_) => Stream.value(book)),
        ],
      );
      try {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: ui.app(const FamilyFinancePage()),
          ),
        );
        await ui.settle(tester);
        await tester.tap(find.byKey(const ValueKey('family-tab-2')));
        await ui.settle(tester);
        final builtRows = find.byWidgetPredicate(
          (w) =>
              w.key is ValueKey<String> &&
              (w.key! as ValueKey<String>).value.startsWith('family-entry-'),
        );
        expect(builtRows.evaluate().length, lessThan(50));
        final scrollable = tester.state<ScrollableState>(
          find
              .descendant(
                of: find.byKey(const ValueKey('family-ledger-list')),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
        await ui.settle(tester);
        expect(
          find.byKey(const ValueKey('family-entry-row999')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets('desktop navigation switches enable independent modules', (
    tester,
  ) async {
    ui.viewport(tester, false);
    final db = AppDatabase(NativeDatabase.memory());
    final container = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(db)],
    );
    try {
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: ui.app(const SettingsCenter(initialCategory: '导航')),
        ),
      );
      await ui.settle(tester);
      final finance = find.byKey(const ValueKey('family-finance-visible'));
      await ui.reveal(tester, finance);
      await tester.tap(finance);
      await ui.settle(tester);
      expect(
        container.read(navigationSettingsProvider).value.familyFinanceVisible,
        isTrue,
      );
      expect(
        container.read(navigationSettingsProvider).value.focusVisible,
        isFalse,
      );
      final focus = find.byKey(const ValueKey('task-focus-visible'));
      await ui.reveal(tester, focus);
      await tester.tap(focus);
      await ui.settle(tester);
      expect(
        container.read(navigationSettingsProvider).value.focusVisible,
        isTrue,
      );
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      container.dispose();
      await ui.settle(tester);
      await tester.runAsync(db.close);
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets(
    'loan repayments and recurring payments each create a unique ledger entry',
    (tester) async {
      ui.viewport(tester, false);
      final db = AppDatabase(NativeDatabase.memory());
      final repo = FamilyFinanceRepository(db);
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          familyFinanceRepositoryProvider.overrideWithValue(repo),
        ],
      );
      final month = familyMonth(DateTime.now());
      Future<void> open(
        FamilyEditorKind kind, {
        FamilyDebt? debt,
        FamilyEntryKind? entryKind,
        FamilySchedule? schedule,
        String? period,
      }) async {
        final book = (await tester.runAsync(repo.snapshot))!;
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: ui.app(
              Builder(
                builder: (ctx) => TextButton(
                  onPressed: () => showFamilyEditor(
                    ctx,
                    kind: kind,
                    book: book,
                    month: period ?? month,
                    debt: debt,
                    entryKind: entryKind,
                    schedule: schedule,
                  ),
                  child: const Text('Open form'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open form'));
        await ui.settle(tester);
      }

      Future<void> save() async {
        await tester.tap(find.byKey(const ValueKey('family-form-save')));
        await ui.settle(tester);
        expect(find.byType(FamilyFinanceEditor), findsNothing);
      }

      try {
        await tester.runAsync(() async {
          await repo.saveAccount(
            const FamilyAccount(
              id: 'bank',
              name: 'Bank',
              kind: FamilyAccountKind.bank,
              openingMinor: 100000,
            ),
          );
        });
        await open(FamilyEditorKind.debt);
        await tester.enterText(
          find.byKey(const ValueKey('family-form-name')),
          'Existing family loan',
        );
        await tester.enterText(
          find.byKey(const ValueKey('family-form-party')),
          'Person',
        );
        await tester.enterText(
          find.byKey(const ValueKey('family-form-amount')),
          '100',
        );
        await save();
        var book = (await tester.runAsync(repo.snapshot))!;
        final debt = book.debts.single;
        for (final amount in ['30', '20']) {
          await open(
            FamilyEditorKind.entry,
            debt: debt,
            entryKind: FamilyEntryKind.repayBorrow,
          );
          await tester.enterText(
            find.byKey(const ValueKey('family-form-amount')),
            amount,
          );
          await save();
        }
        book = (await tester.runAsync(repo.snapshot))!;
        expect(book.entries.map((e) => e.id).toSet(), hasLength(2));
        expect(book.entries.every((e) => e.id != debt.id), isTrue);
        expect(book.payable, 5000);
        expect(book.spent(month), 0);
        await open(FamilyEditorKind.schedule);
        await tester.enterText(
          find.byKey(const ValueKey('family-form-name')),
          'Monthly rent',
        );
        await tester.enterText(
          find.byKey(const ValueKey('family-form-amount')),
          '25',
        );
        await tester.enterText(
          find.byKey(const ValueKey('family-form-day')),
          '31',
        );
        await save();
        book = (await tester.runAsync(repo.snapshot))!;
        final schedule = book.schedules.single;
        final now = DateTime.now();
        for (final period in [
          month,
          familyMonth(DateTime(now.year, now.month + 1)),
        ]) {
          await open(
            FamilyEditorKind.entry,
            schedule: schedule,
            period: period,
          );
          await save();
        }
        book = (await tester.runAsync(repo.snapshot))!;
        expect(book.entries.map((e) => e.id).toSet(), hasLength(4));
        expect(book.entries.every((e) => e.id != schedule.id), isTrue);
        expect(book.spent(month), 5000);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
        await ui.settle(tester);
        await tester.runAsync(db.close);
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  testWidgets(
    'focus and family finance are opt-in, persistent, and hidden on mobile',
    (tester) async {
      ui.viewport(tester, false);
      tester.view.physicalSize = const Size(1500, 900);
      final db = AppDatabase(NativeDatabase.memory());
      final container = ProviderContainer(
        overrides: [databaseProvider.overrideWithValue(db)],
      );
      try {
        await tester.runAsync(db.ensureBuiltInData);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const FlyApp(),
          ),
        );
        await ui.settle(tester);
        await tester.tap(find.byKey(const ValueKey('primary-tasks')));
        await ui.settle(tester);
        expect(find.text('我的聚焦'), findsNothing);
        expect(find.text('家庭财务'), findsNothing);
        final nav = container.read(navigationSettingsProvider);
        await tester.runAsync(
          () => nav.update(nav.value.copyWith(familyFinanceVisible: true)),
        );
        await ui.settle(tester);
        await tester.tap(find.text('家庭财务'));
        await ui.settle(tester);
        expect(find.byType(FamilyFinancePage), findsOneWidget);
        expect(
          tester.getSize(find.byType(FamilyFinancePage)).width,
          greaterThan(850),
        );
        await tester.runAsync(
          () => nav.update(
            nav.value.copyWith(familyFinanceVisible: false, focusVisible: true),
          ),
        );
        await ui.settle(tester);
        expect(find.byType(FamilyFinancePage), findsNothing);
        expect(find.text('我的聚焦'), findsOneWidget);
        expect(
          StartupWorkspaceResolver.allowed('/tasks/finance', nav.value),
          isFalse,
        );
        expect(
          StartupWorkspaceResolver.allowed(
            '/tasks/finance',
            nav.value.copyWith(familyFinanceVisible: true),
            mobile: true,
          ),
          isFalse,
        );
        final copy = NavigationSettingsController(db);
        await tester.runAsync(() => copy.ready);
        expect(copy.value.focusVisible, isTrue);
        expect(copy.value.familyFinanceVisible, isFalse);
        copy.dispose();
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        container.dispose();
        await ui.settle(tester);
        await tester.runAsync(db.close);
        debugDefaultTargetPlatformOverride = null;
      }
    },
  );

  for (final (size, dark, scale) in [
    (const Size(1220, 900), false, 1.0),
    (const Size(760, 680), true, 1.3),
  ]) {
    testWidgets(
      'family finance tabs, category plan capture and continuous amount entry at $size',
      (tester) async {
        ui.viewport(tester, false);
        tester.view.physicalSize = size;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        final db = AppDatabase(NativeDatabase.memory());
        final repo = FamilyFinanceRepository(db);
        final container = ProviderContainer(
          overrides: [
            databaseProvider.overrideWithValue(db),
            familyFinanceRepositoryProvider.overrideWithValue(repo),
          ],
        );
        final capture = GlobalKey();
        try {
          await tester.runAsync(() async {
            await ui.fonts();
            await seed(repo);
          });
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: RepaintBoundary(
                key: capture,
                child: ui.app(const FamilyFinancePage(), phone: dark),
              ),
            ),
          );
          await ui.settle(tester);
          expect(find.text('本月净支出'), findsOneWidget);
          for (var tab = 0; tab < 4; tab++) {
            await tester.tap(find.byKey(ValueKey('family-tab-$tab')));
            await ui.settle(tester);
            if (const bool.fromEnvironment('FLY_FAMILY_CAPTURE')) {
              await ui.capture(
                tester,
                capture,
                'family-${size.width.toInt()}-tab$tab',
              );
            }
            expect(tester.takeException(), isNull);
          }
          await tester.tap(find.byKey(const ValueKey('family-tab-1')));
          await ui.settle(tester);
          final plan = find.byKey(
            const ValueKey('family-plan-p-family-clothes'),
          );
          await ui.reveal(tester, plan);
          await tester.tap(plan);
          await ui.settle(tester);
          final add = find.byKey(
            const ValueKey('family-plan-entry-p-family-clothes'),
          );
          await ui.reveal(tester, add);
          await tester.tap(add);
          await ui.settle(tester);
          final amount = find.byKey(const ValueKey('family-form-amount'));
          await tester.enterText(amount, '1');
          await ui.settle(tester);
          await tester.enterText(amount, '1500');
          await ui.settle(tester);
          expect(
            tester.widget<TextField>(amount).controller!.selection.baseOffset,
            4,
          );
          expect(find.textContaining('保存后超出'), findsWidgets);
          if (const bool.fromEnvironment('FLY_FAMILY_CAPTURE')) {
            await ui.capture(
              tester,
              capture,
              'family-${size.width.toInt()}-entry',
            );
          }
          await tester.tap(find.byKey(const ValueKey('family-form-save')));
          await ui.settle(tester);
          expect(find.byType(FamilyFinanceEditor), findsNothing);
          final book = (await tester.runAsync(repo.snapshot))!;
          expect(book.entries.length, 4);
          expect(
            book.spent(
              familyMonth(DateTime.now()),
              categoryId: 'family-clothes',
            ),
            182600,
          );
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          container.dispose();
          await ui.settle(tester);
          await tester.runAsync(db.close);
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      'mobile $platform never loads the private household repository',
      (tester) async {
        ui.viewport(tester, true);
        debugDefaultTargetPlatformOverride = platform;
        final container = ProviderContainer(
          overrides: [
            familyFinanceRepositoryProvider.overrideWith(
              (_) => throw StateError('must not load on mobile'),
            ),
          ],
        );
        try {
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: ui.app(const FamilyFinancePage(), phone: true),
            ),
          );
          await ui.settle(tester);
          expect(find.byKey(const ValueKey('family-add-entry')), findsNothing);
          expect(find.text('家庭财务仅在电脑端提供'), findsOneWidget);
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          container.dispose();
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }
}
