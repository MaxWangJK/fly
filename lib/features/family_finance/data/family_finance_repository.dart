import 'dart:async';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../domain/family_finance.dart';

/// Local-only tables: no sync triggers, cloud serialization or business exports.
/// The normal SQLite backup snapshot includes the entire household ledger.
class FamilyFinanceRepository {
  FamilyFinanceRepository(this.db, {DateTime Function()? clock})
    : clock = clock ?? DateTime.now;
  final AppDatabase db;
  final DateTime Function() clock;
  final _uuid = const Uuid();
  Future<void>? _defaults;
  Future<void> initialize() => _defaults ??= db.transaction(() async {
    for (final (id, name, income, color) in const [
      ('rent', '房租与居住', false, 0xff9eac87),
      ('groceries', '买菜与食材', false, 0xff7b9c84),
      ('fruit', '水果零食', false, 0xffcaa36d),
      ('clothes', '衣服鞋包', false, 0xffb399b9),
      ('dining', '外出吃饭', false, 0xffd69d84),
      ('travel', '旅游与出行', false, 0xff83a6b8),
      ('cosmetics', '护肤化妆', false, 0xffc598b0),
      ('gifts', '人情往来', false, 0xffbd928d),
      ('daily', '日常用品', false, 0xff8faeaa),
      ('transport', '交通通讯', false, 0xff879cb6),
      ('health', '医疗保险', false, 0xff8cad92),
      ('education', '教育与家庭', false, 0xffa49cba),
      ('interest', '利息与手续费', false, 0xffad9e91),
      ('other', '其他支出', false, 0xff9eaaa8),
      ('salary', '工资收入', true, 0xff7b9c84),
      ('bonus', '奖金与其他收入', true, 0xffb49b6d),
    ]) {
      await db
          .into(db.familyCategories)
          .insert(
            FamilyCategoriesCompanion.insert(
              id: 'family-$id',
              name: name,
              income: Value(income),
              colorValue: color,
              updatedAt: clock(),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
  });

  Stream<FamilyBook> watchBook() => Stream.multi((out) {
    var cancelled = false, loading = false, again = false;
    Future<void> reload() async {
      again = true;
      if (loading) return;
      loading = true;
      while (again && !cancelled) {
        again = false;
        try {
          final book = await snapshot();
          if (!cancelled) out.add(book);
        } catch (error, stack) {
          if (!cancelled) out.addError(error, stack);
        }
      }
      loading = false;
    }

    final sub = db
        .tableUpdates(
          TableUpdateQuery.onAllTables([
            db.familyAccounts,
            db.familyCategories,
            db.familyPlans,
            db.familyEntries,
            db.familyDebts,
            db.familySchedules,
          ]),
        )
        .listen((_) => unawaited(reload()));
    out.onCancel = () async {
      cancelled = true;
      await sub.cancel();
    };
    unawaited(reload());
  });

  Future<FamilyBook> snapshot() async {
    await initialize();
    return db.transaction(
      () async => FamilyBook(
        accounts: (await db.select(db.familyAccounts).get())
            .map(
              (r) => FamilyAccount(
                id: r.id,
                name: r.name,
                kind: FamilyAccountKind.values.byName(r.kind),
                openingMinor: r.openingMinor,
                archived: r.archived,
              ),
            )
            .toList(),
        categories: (await db.select(db.familyCategories).get())
            .map(
              (r) => FamilyCategory(
                id: r.id,
                name: r.name,
                income: r.income,
                colorValue: r.colorValue,
                archived: r.archived,
              ),
            )
            .toList(),
        plans:
            (await (db.select(
                  db.familyPlans,
                )..where((r) => r.deletedAt.isNull())).get())
                .map(
                  (r) => FamilyPlan(
                    id: r.id,
                    name: r.name,
                    kind: FamilyPlanKind.values.byName(r.kind),
                    limitMinor: r.limitMinor,
                    month: r.month,
                    categoryId: r.categoryId,
                    endDate: r.endDate,
                    archived: r.archived,
                  ),
                )
                .toList(),
        entries:
            (await (db.select(db.familyEntries)
                      ..where((r) => r.deletedAt.isNull())
                      ..orderBy([
                        (r) => OrderingTerm.desc(r.bookedDate),
                        (r) => OrderingTerm.desc(r.createdAt),
                      ]))
                    .get())
                .map(_entry)
                .toList(),
        debts:
            (await (db.select(
                  db.familyDebts,
                )..where((r) => r.deletedAt.isNull())).get())
                .map(
                  (r) => FamilyDebt(
                    id: r.id,
                    name: r.name,
                    party: r.party,
                    borrowed: r.borrowed,
                    openingMinor: r.openingMinor,
                    dueDate: r.dueDate,
                    note: r.note,
                  ),
                )
                .toList(),
        schedules: (await db.select(db.familySchedules).get())
            .map(
              (r) => FamilySchedule(
                id: r.id,
                name: r.name,
                amountMinor: r.amountMinor,
                categoryId: r.categoryId,
                accountId: r.accountId,
                dayOfMonth: r.dayOfMonth,
                startMonth: r.startMonth,
                enabled: r.enabled,
              ),
            )
            .toList(),
      ),
    );
  }

  FamilyEntry _entry(FamilyEntryRecord r) => FamilyEntry(
    id: r.id,
    kind: FamilyEntryKind.values.byName(r.kind),
    amountMinor: r.amountMinor,
    accountId: r.accountId,
    targetAccountId: r.targetAccountId,
    categoryId: r.categoryId,
    planId: r.planId,
    debtId: r.debtId,
    recurrenceKey: r.recurrenceKey,
    refundOf: r.refundOf,
    bookedDate: r.bookedDate,
    note: r.note,
  );
  String newId() => _uuid.v7();
  void _require(bool condition, String message) {
    if (!condition) throw StateError(message);
  }

  void _name(String name) => _require(
    name.trim().isNotEmpty && name.trim().length <= 100,
    '请填写名称，最多100个字',
  );
  void _amount(int value, {bool signed = false, bool zero = false}) => _require(
    value.abs() <= 999999999999 &&
        (signed || value >= 0) &&
        (zero || value != 0),
    '金额无效或超出支持范围',
  );

  Future<void> saveAccount(FamilyAccount account) async {
    await initialize();
    _name(account.name);
    _amount(account.openingMinor, signed: true, zero: true);
    await db.transaction(() async {
      final book = await snapshot();
      _require(
        !book.accounts.any(
          (a) =>
              a.id != account.id &&
              a.name.toLowerCase() == account.name.trim().toLowerCase(),
        ),
        '账户名称已存在',
      );
      final old = book.accounts.where((a) => a.id == account.id).firstOrNull;
      if (old != null &&
          book.entries.any(
            (e) => e.accountId == old.id || e.targetAccountId == old.id,
          )) {
        _require(old.openingMinor == account.openingMinor, '已有流水，请通过校准余额调整余额');
      }
      if (account.archived && old != null) {
        _require(book.balance(old.id) == 0, '账户余额不为零，不能停用');
        _require(
          !book.schedules.any((s) => s.enabled && s.accountId == old.id),
          '请先停用此账户的固定账单',
        );
      }
      await db
          .into(db.familyAccounts)
          .insertOnConflictUpdate(
            FamilyAccountsCompanion.insert(
              id: account.id,
              name: account.name.trim(),
              kind: account.kind.name,
              openingMinor: account.openingMinor,
              archived: Value(account.archived),
              updatedAt: clock(),
            ),
          );
    });
  }

  Future<void> saveCategory(FamilyCategory category) async {
    await initialize();
    _name(category.name);
    await db.transaction(() async {
      final book = await snapshot();
      _require(
        !book.categories.any(
          (c) =>
              c.id != category.id &&
              c.income == category.income &&
              c.name == category.name.trim(),
        ),
        '同类分类名称已存在',
      );
      final old = book.categories.where((c) => c.id == category.id).firstOrNull;
      if (old != null) _require(old.income == category.income, '分类收支方向不能修改');
      await db
          .into(db.familyCategories)
          .insertOnConflictUpdate(
            FamilyCategoriesCompanion.insert(
              id: category.id,
              name: category.name.trim(),
              income: Value(category.income),
              colorValue: category.colorValue,
              archived: Value(category.archived),
              updatedAt: clock(),
            ),
          );
    });
  }

  Future<void> savePlan(FamilyPlan plan) async {
    await initialize();
    _name(plan.name);
    _amount(plan.limitMinor);
    await db.transaction(() async {
      final book = await snapshot();
      if (plan.kind != FamilyPlanKind.project) {
        _require(
          plan.month != null &&
              RegExp(r'^\d{4}-(0[1-9]|1[0-2])$').hasMatch(plan.month!),
          '月份无效',
        );
        _require(
          !book.plans.any(
            (p) =>
                p.id != plan.id &&
                p.kind == plan.kind &&
                p.month == plan.month &&
                p.categoryId == plan.categoryId,
          ),
          '本月此项预算已存在，请编辑原计划',
        );
      }
      if (plan.kind == FamilyPlanKind.monthly) {
        _require(
          book.categories.any((c) => c.id == plan.categoryId && !c.income),
          '请选择支出分类',
        );
      }
      if (plan.endDate != null) DateTime.parse(plan.endDate!);
      await db
          .into(db.familyPlans)
          .insertOnConflictUpdate(
            FamilyPlansCompanion.insert(
              id: plan.id,
              name: plan.name.trim(),
              kind: plan.kind.name,
              limitMinor: plan.limitMinor,
              month: Value(plan.month),
              categoryId: Value(plan.categoryId),
              endDate: Value(plan.endDate),
              archived: Value(plan.archived),
              updatedAt: clock(),
            ),
          );
    });
  }

  Future<void> removePlan(String id) async {
    await initialize();
    await (db.update(db.familyPlans)..where((r) => r.id.equals(id))).write(
      FamilyPlansCompanion(
        deletedAt: Value(clock()),
        updatedAt: Value(clock()),
      ),
    );
    // Existing entries retain their link and continue to count in cashflow.
  }

  Future<int> copyPreviousMonth(String month) async {
    await initialize();
    return db.transaction(() async {
      final current = familyMonthDate(month);
      final prior = familyMonth(DateTime(current.year, current.month - 1));
      final book = await snapshot();
      var count = 0;
      for (final p in book.plans.where(
        (p) => p.month == prior && p.kind != FamilyPlanKind.project,
      )) {
        if (book.plans.any(
          (n) =>
              n.month == month &&
              n.kind == p.kind &&
              n.categoryId == p.categoryId,
        )) {
          continue;
        }
        await savePlan(
          FamilyPlan(
            id: newId(),
            name: p.name,
            kind: p.kind,
            limitMinor: p.limitMinor,
            month: month,
            categoryId: p.categoryId,
          ),
        );
        count++;
      }
      return count;
    });
  }

  Future<void> saveEntry(FamilyEntry entry) async {
    await initialize();
    await db.transaction(() async {
      final book = await snapshot();
      final old = book.entries.where((e) => e.id == entry.id).firstOrNull;
      _amount(
        entry.amountMinor,
        signed: entry.kind == FamilyEntryKind.adjustment,
      );
      _require(
        RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(entry.bookedDate) &&
            familyDate(DateTime.parse(entry.bookedDate)) == entry.bookedDate,
        '日期无效',
      );
      _require(
        entry.bookedDate.compareTo(familyDate(clock())) <= 0,
        '未来开销请先做计划，实际账单日期不能晚于今天',
      );
      _require(
        book.accounts.any(
          (a) =>
              a.id == entry.accountId &&
              (!a.archived || old?.accountId == a.id),
        ),
        '请选择可用账户',
      );
      if (entry.kind == FamilyEntryKind.transfer) {
        _require(
          entry.targetAccountId != entry.accountId &&
              book.accounts.any(
                (a) => a.id == entry.targetAccountId && !a.archived,
              ),
          '转入和转出账户必须不同且可用',
        );
      }
      if ([
        FamilyEntryKind.expense,
        FamilyEntryKind.income,
        FamilyEntryKind.refund,
      ].contains(entry.kind)) {
        _require(
          book.categories.any(
            (c) =>
                c.id == entry.categoryId &&
                c.income == (entry.kind == FamilyEntryKind.income) &&
                (!c.archived || old?.categoryId == c.id),
          ),
          '请选择正确的收支分类',
        );
      }
      if (entry.planId != null) {
        _require(
          book.plans.any(
                (p) => p.id == entry.planId && p.kind == FamilyPlanKind.project,
              ) ||
              old?.planId == entry.planId,
          '专项计划不存在',
        );
      }
      if ([
        FamilyEntryKind.borrow,
        FamilyEntryKind.repayBorrow,
        FamilyEntryKind.lend,
        FamilyEntryKind.collectLend,
      ].contains(entry.kind)) {
        _require(
          book.debts.any(
            (d) =>
                d.id == entry.debtId &&
                d.borrowed ==
                    [
                      FamilyEntryKind.borrow,
                      FamilyEntryKind.repayBorrow,
                    ].contains(entry.kind),
          ),
          '借还款方向与债务记录不符',
        );
      } else {
        _require(entry.debtId == null, '普通收支不能作为借还本金');
      }
      final entries = [...book.entries.where((e) => e.id != entry.id), entry];
      if (entry.recurrenceKey != null) {
        _require(
          !entries.any(
            (e) => e.id != entry.id && e.recurrenceKey == entry.recurrenceKey,
          ),
          '这期固定账单已入账，请勿重复记录',
        );
      }
      _validateRelations(book, entries);
      final record = await (db.select(
        db.familyEntries,
      )..where((r) => r.id.equals(entry.id))).getSingleOrNull();
      await db
          .into(db.familyEntries)
          .insertOnConflictUpdate(
            FamilyEntriesCompanion.insert(
              id: entry.id,
              kind: entry.kind.name,
              amountMinor: entry.amountMinor,
              accountId: entry.accountId,
              targetAccountId: Value(entry.targetAccountId),
              categoryId: Value(entry.categoryId),
              planId: Value(entry.planId),
              debtId: Value(entry.debtId),
              recurrenceKey: Value(entry.recurrenceKey),
              refundOf: Value(entry.refundOf),
              bookedDate: entry.bookedDate,
              note: Value(entry.note.trim()),
              createdAt: record?.createdAt ?? clock(),
              updatedAt: clock(),
              deletedAt: const Value(null),
            ),
          );
    });
  }

  void _validateRelations(FamilyBook book, List<FamilyEntry> entries) {
    final changed = FamilyBook(debts: book.debts, entries: entries);
    for (final debt in book.debts) {
      _require(changed.outstanding(debt) >= 0, '还款不能超过未还本金；请检查关联借款与还款');
    }
    for (final refund in entries.where(
      (e) => e.kind == FamilyEntryKind.refund,
    )) {
      final original = entries
          .where(
            (e) => e.id == refund.refundOf && e.kind == FamilyEntryKind.expense,
          )
          .firstOrNull;
      _require(
        original != null &&
            original.categoryId == refund.categoryId &&
            original.planId == refund.planId,
        '退款必须关联原支出并使用相同分类和计划',
      );
      final refunded = entries
          .where((e) => e.refundOf == original!.id)
          .fold(0, (sum, e) => sum + e.amountMinor);
      _require(refunded <= original!.amountMinor, '累计退款不能超过原支出');
    }
  }

  Future<FamilyEntry> removeEntry(String id) async {
    await initialize();
    return db.transaction(() async {
      final book = await snapshot();
      final entry = book.entries.firstWhere((e) => e.id == id);
      _validateRelations(book, book.entries.where((e) => e.id != id).toList());
      await (db.update(db.familyEntries)..where((r) => r.id.equals(id))).write(
        FamilyEntriesCompanion(
          deletedAt: Value(clock()),
          updatedAt: Value(clock()),
        ),
      );
      return entry;
    });
  }

  Future<void> adjustBalance(
    String accountId,
    int targetMinor,
    String note,
  ) async {
    await initialize();
    await db.transaction(() async {
      final book = await snapshot();
      final delta = targetMinor - book.balance(accountId);
      if (delta == 0) return;
      await saveEntry(
        FamilyEntry(
          id: newId(),
          kind: FamilyEntryKind.adjustment,
          amountMinor: delta,
          accountId: accountId,
          bookedDate: familyDate(clock()),
          note: note,
        ),
      );
    });
  }

  Future<void> createDebt(
    FamilyDebt debt, {
    String? accountId,
    bool alreadyInBalance = true,
  }) async {
    await initialize();
    _name(debt.name);
    _name(debt.party);
    _amount(debt.openingMinor);
    await db.transaction(() async {
      _require(
        (await (db.select(
          db.familyDebts,
        )..where((r) => r.id.equals(debt.id))).get()).isEmpty,
        '借款记录已存在',
      );
      await db
          .into(db.familyDebts)
          .insert(
            FamilyDebtsCompanion.insert(
              id: debt.id,
              name: debt.name.trim(),
              party: debt.party.trim(),
              borrowed: debt.borrowed,
              openingMinor: alreadyInBalance ? debt.openingMinor : 0,
              dueDate: Value(debt.dueDate),
              note: Value(debt.note),
              updatedAt: clock(),
            ),
          );
      if (!alreadyInBalance) {
        _require(accountId != null, '新发生借款请选择账户');
        await saveEntry(
          FamilyEntry(
            id: newId(),
            kind: debt.borrowed ? FamilyEntryKind.borrow : FamilyEntryKind.lend,
            amountMinor: debt.openingMinor,
            accountId: accountId!,
            debtId: debt.id,
            bookedDate: familyDate(clock()),
            note: debt.note,
          ),
        );
      }
    });
  }

  Future<void> updateDebtDetails(
    String id, {
    required String name,
    required String party,
    String? dueDate,
    required String note,
  }) async {
    await initialize();
    _name(name);
    _name(party);
    if (dueDate != null) DateTime.parse(dueDate);
    await (db.update(
      db.familyDebts,
    )..where((r) => r.id.equals(id) & r.deletedAt.isNull())).write(
      FamilyDebtsCompanion(
        name: Value(name.trim()),
        party: Value(party.trim()),
        dueDate: Value(dueDate),
        note: Value(note.trim()),
        updatedAt: Value(clock()),
      ),
    );
  }

  Future<void> removeDebt(String id) async {
    await initialize();
    await db.transaction(() async {
      final book = await snapshot();
      _require(
        !book.entries.any((e) => e.debtId == id),
        '此借款有关联流水，不能删除；本金归零后会显示已结清',
      );
      await (db.update(db.familyDebts)..where((r) => r.id.equals(id))).write(
        FamilyDebtsCompanion(
          deletedAt: Value(clock()),
          updatedAt: Value(clock()),
        ),
      );
    });
  }

  Future<void> saveSchedule(FamilySchedule schedule) async {
    await initialize();
    _name(schedule.name);
    _amount(schedule.amountMinor);
    await db.transaction(() async {
      final book = await snapshot();
      _require(
        schedule.dayOfMonth >= 1 && schedule.dayOfMonth <= 31,
        '每月日期应为1至31日',
      );
      _require(
        book.categories.any((c) => c.id == schedule.categoryId && !c.income),
        '请选择支出分类',
      );
      _require(
        book.accounts.any(
          (a) =>
              a.id == schedule.accountId && (!a.archived || !schedule.enabled),
        ),
        '请选择可用账户',
      );
      familyMonthDate(schedule.startMonth);
      await db
          .into(db.familySchedules)
          .insertOnConflictUpdate(
            FamilySchedulesCompanion.insert(
              id: schedule.id,
              name: schedule.name.trim(),
              amountMinor: schedule.amountMinor,
              categoryId: schedule.categoryId,
              accountId: schedule.accountId,
              dayOfMonth: schedule.dayOfMonth,
              startMonth: schedule.startMonth,
              enabled: Value(schedule.enabled),
              updatedAt: clock(),
            ),
          );
    });
  }
}
