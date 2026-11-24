import 'package:flutter/material.dart';

import '../../../l10n/fly_localizations.dart';
import '../domain/family_finance.dart';

String ft(BuildContext context, String zh, String en) =>
    context.l10n.isZh ? zh : en;
String money(int minor) {
  final value = FamilyMoney.text(minor);
  final parts = value.split('.');
  final sign = minor < 0 ? '-' : '';
  final digits = parts.first.replaceAll('-', '');
  final grouped = digits.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  return '$sign¥$grouped.${parts.last}';
}

String entryLabel(FamilyEntryKind kind) => switch (kind) {
  FamilyEntryKind.expense => '支出',
  FamilyEntryKind.income => '收入',
  FamilyEntryKind.transfer => '转账',
  FamilyEntryKind.refund => '退款',
  FamilyEntryKind.adjustment => '余额校准',
  FamilyEntryKind.borrow => '借入本金',
  FamilyEntryKind.repayBorrow => '归还本金',
  FamilyEntryKind.lend => '借出本金',
  FamilyEntryKind.collectLend => '收回本金',
};
String accountLabel(FamilyAccountKind kind) => switch (kind) {
  FamilyAccountKind.cash => '现金',
  FamilyAccountKind.bank => '银行卡',
  FamilyAccountKind.savings => '储蓄',
  FamilyAccountKind.investment => '投资资产',
  FamilyAccountKind.property => '房产及其他资产',
  FamilyAccountKind.credit => '信用账户',
};
