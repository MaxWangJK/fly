import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fly/core/database/app_database.dart';
import 'package:fly/features/family_finance/data/family_finance_repository.dart';
import 'package:fly/features/family_finance/domain/family_finance.dart';
import 'package:fly/features/sync/data/sync_outbox_repository.dart';
import 'package:fly/shared/backup/backup_service.dart';

const day = '2026-11-21';
const month = '2026-11';
Future<FamilyFinanceRepository> setup(AppDatabase db) async {
  final repo = FamilyFinanceRepository(db, clock: () => DateTime(2026, 11, 21));
  await repo.saveAccount(
    const FamilyAccount(
      id: 'bank',
      name: 'Bank',
      kind: FamilyAccountKind.bank,
      openingMinor: 100000,
    ),
  );
  await repo.saveAccount(
    const FamilyAccount(
      id: 'credit',
      name: 'Credit',
      kind: FamilyAccountKind.credit,
      openingMinor: 0,
    ),
  );
  return repo;
}

FamilyEntry entry(
  String id,
  FamilyEntryKind kind,
  int amount, {
  String account = 'bank',
  String? target,
  String? category,
  String? project,
  String? debt,
  String? refund,
  String? occurrence,
  String date = day,
}) => FamilyEntry(
  id: id,
  kind: kind,
  amountMinor: amount,
  accountId: account,
  targetAccountId: target,
  categoryId: category,
  planId: project,
  debtId: debt,
  refundOf: refund,
  recurrenceKey: occurrence,
  bookedDate: date,
);

void main() {
  test('money is parsed in cents with no rounding or malformed grouping', () {
    expect(FamilyMoney.parse('0.29'), 29);
    expect(FamilyMoney.parse('1,234.50'), 123450);
    expect(FamilyMoney.parse('-123.4', signed: true), -12340);
    expect(FamilyMoney.text(-12340), '-123.40');
    for (final invalid in [
      '0',
      '1.999',
      'NaN',
      'Infinity',
      '1e5',
      '12,34.50',
      '-1',
      '100000000000',
    ]) {
      expect(
        () => FamilyMoney.parse(invalid),
        throwsFormatException,
        reason: invalid,
      );
    }
  });

  test('credit expenses, transfers, refunds and balance corrections do not double-count', () async {
    final db = AppDatabase(NativeDatabase.memory());
    try {
      final repo = await setup(db);
      await repo.saveEntry(
        entry(
          'salary',
          FamilyEntryKind.income,
          20000,
          category: 'family-salary',
        ),
      );
      await repo.saveEntry(
        entry(
          'clothes',
          FamilyEntryKind.expense,
          10000,
          account: 'credit',
          category: 'family-clothes',
        ),
      );
      await repo.saveEntry(
        entry(
          'repay-credit',
          FamilyEntryKind.transfer,
          10000,
          target: 'credit',
        ),
      );
      var book = await repo.snapshot();
      expect(book.balance('credit'), 0);
      expect(book.balance('bank'), 110000);
      expect(book.income(month), 20000);
      expect(book.spent(month), 10000);
      await repo.saveEntry(
        entry(
          'refund',
          FamilyEntryKind.refund,
          2500,
          category: 'family-clothes',
          refund: 'clothes',
        ),
      );
      book = await repo.snapshot();
      expect(book.spent(month), 7500);
      expect(book.netAssets, 112500);
      await repo.adjustBalance('bank', 113000, 'statement reconciliation');
      book = await repo.snapshot();
      expect(book.netAssets, 113000);
      expect(book.spent(month), 7500);
      expect(book.income(month), 20000);
      await expectLater(
        repo.saveEntry(
          entry(
            'bad-refund',
            FamilyEntryKind.refund,
            8000,
            category: 'family-clothes',
            refund: 'clothes',
          ),
        ),
        throwsStateError,
      );
      await expectLater(repo.removeEntry('clothes'), throwsStateError);
      await expectLater(
        repo.saveEntry(
          entry('same-bank', FamilyEntryKind.transfer, 1000, target: 'bank'),
        ),
        throwsStateError,
      );
      expect((await repo.snapshot()).entries, hasLength(5));
    } finally {
      await db.close();
    }
  });

  test('borrowing, lending and partial repayments preserve net assets and cannot over-repay', () async {
    final db = AppDatabase(NativeDatabase.memory());
    try {
      final repo = await setup(db);
      await repo.createDebt(
        const FamilyDebt(
          id: 'loan',
          name: 'Borrowed',
          party: 'Person A',
          borrowed: true,
          openingMinor: 50000,
        ),
        accountId: 'bank',
        alreadyInBalance: false,
      );
      await repo.createDebt(
        const FamilyDebt(
          id: 'lent',
          name: 'Lent',
          party: 'Person B',
          borrowed: false,
          openingMinor: 20000,
        ),
        accountId: 'bank',
        alreadyInBalance: false,
      );
      await repo.saveEntry(
        entry('repayment', FamilyEntryKind.repayBorrow, 20000, debt: 'loan'),
      );
      await repo.saveEntry(
        entry('collection', FamilyEntryKind.collectLend, 5000, debt: 'lent'),
      );
      var book = await repo.snapshot();
      expect(book.balance('bank'), 115000);
      expect(book.payable, 30000);
      expect(book.receivable, 15000);
      expect(book.netAssets, 100000);
      expect(book.income(month), 0);
      expect(book.spent(month), 0);
      await expectLater(
        repo.saveEntry(
          entry('over', FamilyEntryKind.repayBorrow, 30001, debt: 'loan'),
        ),
        throwsStateError,
      );
      await expectLater(
        repo.saveEntry(
          entry(
            'wrong-direction',
            FamilyEntryKind.collectLend,
            1000,
            debt: 'loan',
          ),
        ),
        throwsStateError,
      );
      final borrowing = book.entries.firstWhere(
        (e) => e.kind == FamilyEntryKind.borrow,
      );
      await expectLater(repo.removeEntry(borrowing.id), throwsStateError);
      await repo.saveEntry(
        entry('settle', FamilyEntryKind.repayBorrow, 30000, debt: 'loan'),
      );
      book = await repo.snapshot();
      expect(book.payable, 0);
      expect(book.netAssets, 100000);
      await expectLater(repo.removeDebt('loan'), throwsStateError);
    } finally {
      await db.close();
    }
  });

  test('monthly and project plans aggregate the same actual entry without creating expenses', () async {
    final db = AppDatabase(NativeDatabase.memory());
    try {
      final repo = await setup(db);
      await repo.savePlan(
        const FamilyPlan(
          id: 'budget',
          name: 'Clothes',
          kind: FamilyPlanKind.monthly,
          limitMinor: 10000,
          month: month,
          categoryId: 'family-clothes',
        ),
      );
      await repo.savePlan(
        const FamilyPlan(
          id: 'total',
          name: 'Overall',
          kind: FamilyPlanKind.total,
          limitMinor: 20000,
          month: month,
        ),
      );
      await repo.savePlan(
        const FamilyPlan(
          id: 'trip',
          name: 'Travel',
          kind: FamilyPlanKind.project,
          limitMinor: 15000,
        ),
      );
      expect((await repo.snapshot()).spent(month), 0);
      await repo.saveEntry(
        entry(
          'purchase',
          FamilyEntryKind.expense,
          12000,
          category: 'family-clothes',
          project: 'trip',
        ),
      );
      var book = await repo.snapshot();
      for (final plan in book.plans) {
        expect(book.planSpent(plan), 12000);
      }
      expect(book.spent(month), 12000);
      final removed = await repo.removeEntry('purchase');
      expect((await repo.snapshot()).spent(month), 0);
      await repo.saveEntry(removed);
      expect((await repo.snapshot()).spent(month), 12000);
      expect(await repo.copyPreviousMonth('2026-12'), 2);
      expect(await repo.copyPreviousMonth('2026-12'), 0);
      book = await repo.snapshot();
      expect(book.spent('2026-12'), 0);
      await expectLater(
        repo.saveEntry(
          entry(
            'future',
            FamilyEntryKind.expense,
            100,
            category: 'family-clothes',
            date: '2026-12-01',
          ),
        ),
        throwsStateError,
      );
      await repo.removePlan('trip');
      expect((await repo.snapshot()).spent(month), 12000);
    } finally {
      await db.close();
    }
  });

  test(
    'recurring expenses use calendar month-end and a unique paid occurrence',
    () async {
      final db = AppDatabase(NativeDatabase.memory());
      try {
        final repo = await setup(db);
        const schedule = FamilySchedule(
          id: 'rent',
          name: 'Rent',
          amountMinor: 20000,
          categoryId: 'family-rent',
          accountId: 'bank',
          dayOfMonth: 31,
          startMonth: '2026-01',
        );
        await repo.saveSchedule(schedule);
        expect(schedule.dueOn('2026-02'), DateTime(2026, 2, 28));
        expect(schedule.dueOn('2024-02'), DateTime(2024, 2, 29));
        expect((await repo.snapshot()).entries, isEmpty);
        await repo.saveEntry(
          entry(
            'rent-paid',
            FamilyEntryKind.expense,
            20000,
            category: 'family-rent',
            occurrence: schedule.occurrence(month),
          ),
        );
        await expectLater(
          repo.saveEntry(
            entry(
              'rent-paid-twice',
              FamilyEntryKind.expense,
              20000,
              category: 'family-rent',
              occurrence: schedule.occurrence(month),
            ),
          ),
          throwsStateError,
        );
        await repo.saveEntry(
          entry(
            'next-paid-in-advance',
            FamilyEntryKind.expense,
            20000,
            category: 'family-rent',
            occurrence: schedule.occurrence('2026-12'),
          ),
        );
        expect((await repo.snapshot()).spent(month), 40000);
        expect((await repo.snapshot()).spent('2026-12'), 0);
      } finally {
        await db.close();
      }
    },
  );

  test(
    'private household tables survive backup and never enter sync outbox',
    () async {
      final root = await Directory.systemTemp.createTemp('fly-family-backup-');
      final db = AppDatabase(NativeDatabase(File('${root.path}/fly.db')));
      try {
        await db.ensureBuiltInData();
        final outbox = SyncOutboxRepository(db);
        await outbox.bind('family-privacy-test');
        final before = await outbox.pendingCount();
        final repo = await setup(db);
        await repo.saveEntry(
          entry(
            'private',
            FamilyEntryKind.expense,
            12345,
            category: 'family-groceries',
          ),
        );
        expect(await outbox.pendingCount(), before);
        final triggers = await db
            .customSelect(
              "SELECT name FROM sqlite_master WHERE type='trigger' AND name LIKE '%family_%'",
            )
            .get();
        expect(triggers, isEmpty);
        final service = FlyBackupService(database: db, dataRootPath: root.path);
        final backup = await service.createBackup();
        final prepared = await service.prepareRestore(backup.path);
        final restored = AppDatabase(
          NativeDatabase(File('${prepared.directory.path}/fly.db')),
        );
        try {
          final copy = await FamilyFinanceRepository(restored).snapshot();
          expect(copy.entries.single.id, 'private');
          expect(copy.balance('bank'), 87655);
          expect(restored.schemaVersion, 26);
        } finally {
          await restored.close();
          await prepared.dispose();
        }
      } finally {
        await db.close();
        await root.delete(recursive: true);
      }
    },
  );

  test('version20 migration adds private tables without losing prior task or focus data', () async {
    final root = await Directory.systemTemp.createTemp('fly-family-migrate-');
    final file = File('${root.path}/fly.db');
    var db = AppDatabase(NativeDatabase(file));
    try {
      await db.ensureBuiltInData();
      await db.customStatement(
        "INSERT INTO dashboard_focuses(id,focus_type,content,created_at,updated_at) VALUES ('keep-focus','life','Preserve old focus',1,1)",
      );
      for (final name in [
        'family_accounts',
        'family_categories',
        'family_plans',
        'family_entries',
        'family_debts',
        'family_schedules',
      ]) {
        await db.customStatement('DROP TABLE $name');
      }
      await db.customStatement('PRAGMA user_version=20');
      await db.close();
      db = AppDatabase(NativeDatabase(file));
      final repo = await setup(db);
      expect((await repo.snapshot()).accounts, hasLength(2));
      expect(
        (await db.select(db.dashboardFocuses).get()).single.content,
        'Preserve old focus',
      );
      expect(
        (await db.customSelect('PRAGMA user_version').getSingle()).read<int>(
          'user_version',
        ),
        26,
      );
      expect(await db.customSelect('PRAGMA foreign_key_check').get(), isEmpty);
    } finally {
      await db.close();
      await root.delete(recursive: true);
    }
  });
}
