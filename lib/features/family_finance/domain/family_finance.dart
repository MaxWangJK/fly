enum FamilyAccountKind { cash, bank, savings, investment, property, credit }

enum FamilyEntryKind {
  expense,
  income,
  transfer,
  refund,
  adjustment,
  borrow,
  repayBorrow,
  lend,
  collectLend,
}

enum FamilyPlanKind { monthly, total, project }

abstract final class FamilyMoney {
  // All monetary arithmetic uses integer cents. Never parse through double.
  static int parse(String raw, {bool signed = false, bool zero = false}) {
    final trimmed = raw.trim();
    if (trimmed.contains(',') &&
        !RegExp(
          signed
              ? r'^-?\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?$'
              : r'^\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?$',
        ).hasMatch(trimmed)) {
      throw const FormatException('金额分组格式不正确');
    }
    final text = trimmed.replaceAll(',', '');
    final pattern = signed
        ? r'^-?\d{1,10}(?:\.\d{1,2})?$'
        : r'^\d{1,10}(?:\.\d{1,2})?$';
    if (!RegExp(pattern).hasMatch(text)) {
      throw const FormatException('请输入金额，最多两位小数');
    }
    final parts = text.replaceFirst('-', '').split('.');
    var value =
        int.parse(parts.first) * 100 +
        int.parse(parts.length == 1 ? '00' : parts.last.padRight(2, '0'));
    if (text.startsWith('-')) value = -value;
    if (!zero && value == 0) throw const FormatException('金额必须大于零');
    return value;
  }

  static String text(int minor) =>
      '${minor < 0 ? '-' : ''}${minor.abs() ~/ 100}.${(minor.abs() % 100).toString().padLeft(2, '0')}';
}

String familyMonth(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}';
String familyDate(DateTime date) =>
    '${familyMonth(date)}-${date.day.toString().padLeft(2, '0')}';
DateTime familyMonthDate(String month) => DateTime.parse('$month-01');

class FamilyAccount {
  const FamilyAccount({
    required this.id,
    required this.name,
    required this.kind,
    required this.openingMinor,
    this.archived = false,
  });
  final String id, name;
  final FamilyAccountKind kind;
  final int openingMinor;
  final bool archived;
}

class FamilyCategory {
  const FamilyCategory({
    required this.id,
    required this.name,
    required this.income,
    required this.colorValue,
    this.archived = false,
  });
  final String id, name;
  final bool income, archived;
  final int colorValue;
}

class FamilyPlan {
  const FamilyPlan({
    required this.id,
    required this.name,
    required this.kind,
    required this.limitMinor,
    this.month,
    this.categoryId,
    this.endDate,
    this.archived = false,
  });
  final String id, name;
  final FamilyPlanKind kind;
  final int limitMinor;
  final String? month, categoryId, endDate;
  final bool archived;
}

class FamilyEntry {
  const FamilyEntry({
    required this.id,
    required this.kind,
    required this.amountMinor,
    required this.accountId,
    required this.bookedDate,
    this.targetAccountId,
    this.categoryId,
    this.planId,
    this.debtId,
    this.recurrenceKey,
    this.refundOf,
    this.note = '',
  });
  final String id, accountId, bookedDate, note;
  final FamilyEntryKind kind;
  final int amountMinor;
  final String? targetAccountId,
      categoryId,
      planId,
      debtId,
      recurrenceKey,
      refundOf;
  int get expenseMinor => switch (kind) {
    FamilyEntryKind.expense => amountMinor,
    FamilyEntryKind.refund => -amountMinor,
    _ => 0,
  };
  int effectOn(String account) {
    if (kind == FamilyEntryKind.transfer && targetAccountId == account) {
      return amountMinor;
    }
    if (accountId != account) return 0;
    return switch (kind) {
      FamilyEntryKind.expense ||
      FamilyEntryKind.transfer ||
      FamilyEntryKind.lend ||
      FamilyEntryKind.repayBorrow => -amountMinor,
      _ => amountMinor,
    };
  }
}

class FamilyDebt {
  const FamilyDebt({
    required this.id,
    required this.name,
    required this.party,
    required this.borrowed,
    required this.openingMinor,
    this.dueDate,
    this.note = '',
  });
  final String id, name, party, note;
  final bool borrowed;
  final int openingMinor;
  final String? dueDate;
}

class FamilySchedule {
  const FamilySchedule({
    required this.id,
    required this.name,
    required this.amountMinor,
    required this.categoryId,
    required this.accountId,
    required this.dayOfMonth,
    required this.startMonth,
    this.enabled = true,
  });
  final String id, name, categoryId, accountId, startMonth;
  final int amountMinor, dayOfMonth;
  final bool enabled;
  String occurrence(String month) => '$id:$month';
  DateTime dueOn(String month) {
    final first = familyMonthDate(month);
    final last = DateTime(first.year, first.month + 1, 0).day;
    return DateTime(first.year, first.month, dayOfMonth.clamp(1, last));
  }
}

class FamilyBook {
  const FamilyBook({
    this.accounts = const [],
    this.categories = const [],
    this.plans = const [],
    this.entries = const [],
    this.debts = const [],
    this.schedules = const [],
  });
  final List<FamilyAccount> accounts;
  final List<FamilyCategory> categories;
  final List<FamilyPlan> plans;
  final List<FamilyEntry> entries;
  final List<FamilyDebt> debts;
  final List<FamilySchedule> schedules;
  Iterable<FamilyEntry> inMonth(String month) =>
      entries.where((entry) => entry.bookedDate.startsWith('$month-'));
  int balance(String accountId) =>
      accounts.firstWhere((a) => a.id == accountId).openingMinor +
      entries.fold(0, (sum, e) => sum + e.effectOn(accountId));
  int income(String month) =>
      inMonth(month)
          .where((e) => e.kind == FamilyEntryKind.income)
          .fold(0, (sum, e) => sum + e.amountMinor);
  int spent(String month, {String? categoryId}) =>
      inMonth(month)
          .where((e) => categoryId == null || e.categoryId == categoryId)
          .fold(0, (sum, e) => sum + e.expenseMinor);
  int planSpent(FamilyPlan plan) => plan.kind == FamilyPlanKind.project
      ? entries
            .where((e) => e.planId == plan.id)
            .fold(0, (sum, e) => sum + e.expenseMinor)
      : spent(
          plan.month!,
          categoryId: plan.kind == FamilyPlanKind.total
              ? null
              : plan.categoryId,
        );
  int outstanding(FamilyDebt debt) => entries
      .where((e) => e.debtId == debt.id)
      .fold(
        debt.openingMinor,
        (sum, e) =>
            sum +
            switch (e.kind) {
              FamilyEntryKind.borrow || FamilyEntryKind.lend => e.amountMinor,
              FamilyEntryKind.repayBorrow ||
              FamilyEntryKind.collectLend => -e.amountMinor,
              _ => 0,
            },
      );
  int get receivable =>
      debts.where((d) => !d.borrowed).fold(0, (sum, d) => sum + outstanding(d));
  int get payable =>
      debts.where((d) => d.borrowed).fold(0, (sum, d) => sum + outstanding(d));
  int get assets =>
      accounts.fold(
        0,
        (sum, a) => sum + (balance(a.id) > 0 ? balance(a.id) : 0),
      ) +
      receivable;
  int get liabilities =>
      accounts.fold(
        0,
        (sum, a) => sum + (balance(a.id) < 0 ? -balance(a.id) : 0),
      ) +
      payable;
  int get netAssets => assets - liabilities;
  String accountName(String? id) =>
      accounts.where((a) => a.id == id).firstOrNull?.name ?? '—';
  String categoryName(String? id) =>
      categories.where((c) => c.id == id).firstOrNull?.name ?? '—';
}
