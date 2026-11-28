import '../../../l10n/fly_localizations.dart';

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/service_error_copy.dart';
import '../../../shared/design_system/fly_color_scheme.dart';
import '../../../shared/design_system/responsive_layout.dart';
import '../domain/family_finance.dart';
import 'family_finance_editor.dart';
import 'family_finance_providers.dart';
import 'finance_labels.dart';

class FamilyFinancePage extends ConsumerStatefulWidget {
  const FamilyFinancePage({super.key});
  @override
  ConsumerState<FamilyFinancePage> createState() => _FamilyFinancePageState();
}

class _FamilyFinancePageState extends ConsumerState<FamilyFinancePage> {
  String _month = familyMonth(DateTime.now());
  int _tab = 0;
  String? _expandedPlan, _categoryFilter, _accountFilter;
  bool _showClosed = false;
  final _search = TextEditingController();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _act(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.flyError(error))));
      }
    }
  }

  Future<void> _edit(
    FamilyBook book,
    FamilyEditorKind kind, {
    FamilyEntry? entry,
    FamilyPlan? plan,
    FamilyAccount? account,
    FamilyDebt? debt,
    FamilySchedule? schedule,
    FamilyCategory? category,
    String? categoryId,
    String? projectId,
    FamilyEntryKind? entryKind,
    FamilyPlanKind? planKind,
    FamilyEntry? refundOriginal,
  }) => showFamilyEditor(
    context,
    kind: kind,
    book: book,
    month: _month,
    entry: entry,
    plan: plan,
    account: account,
    debt: debt,
    schedule: schedule,
    category: category,
    categoryId: categoryId,
    projectId: projectId,
    entryKind: entryKind,
    planKind: planKind,
    refundOriginal: refundOriginal,
  );

  void _stepMonth(int delta) {
    final current = familyMonthDate(_month);
    setState(() {
      _month = familyMonth(DateTime(current.year, current.month + delta));
      _expandedPlan = null;
    });
  }

  Future<void> _pickMonth() async {
    final date = await showDatePicker(
      context: context,
      initialDate: familyMonthDate(_month),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDatePickerMode: DatePickerMode.year,
    );
    if (mounted && date != null) {
      setState(() {
        _month = familyMonth(date);
        _expandedPlan = null;
      });
    }
  }

  Widget _card(
    Widget child, {
    EdgeInsetsGeometry padding = const EdgeInsets.all(18),
  }) => Container(
    padding: padding,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surface,
      border: Border.all(
        color: Theme.of(context).dividerColor.withValues(alpha: .55),
      ),
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );
  Widget _heading(String title, {Widget? action}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        ?action,
      ],
    ),
  );
  Widget _empty(String message, {String? action, VoidCallback? onTap}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 12),
        child: Column(
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (action != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: OutlinedButton(onPressed: onTap, child: Text(action)),
              ),
          ],
        ),
      );
  Widget _metric(
    String label,
    int value, {
    String? hint,
    bool emphasize = false,
  }) => _card(
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 10),
        Text(
          money(value),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 23,
            fontWeight: FontWeight.w700,
            color: value < 0
                ? Theme.of(context).colorScheme.error
                : emphasize
                ? context.flyColors.accent
                : null,
          ),
        ),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(hint, style: Theme.of(context).textTheme.bodySmall),
          ),
      ],
    ),
  );
  Widget _metrics(List<Widget> children) => LayoutBuilder(
    builder: (_, bounds) {
      final columns = bounds.maxWidth >= 1000
          ? 4
          : bounds.maxWidth >= 580
          ? 2
          : 1;
      final width = (bounds.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: children
            .map((w) => SizedBox(width: width, child: w))
            .toList(),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    // Desktop-only even if the widget is reached outside the router.
    if (isMobilePlatform) {
      return Center(child: Text(context.systemCopy('家庭财务仅在电脑端提供')));
    }
    final data = ref.watch(familyFinanceBookProvider);
    return Material(
      key: const ValueKey('family-finance-page'),
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        child: data.when(
          skipLoadingOnReload: true,
          loading: () =>
              const Center(child: CircularProgressIndicator.adaptive()),
          error: (error, _) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${context.systemCopy('账本读取失败：')}${context.flyError(error)}',
                ),
                TextButton(
                  onPressed: () => ref.invalidate(familyFinanceBookProvider),
                  child: Text(context.systemCopy('重试')),
                ),
              ],
            ),
          ),
          data: (book) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 12),
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 14,
                  runSpacing: 10,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ft(context, '家庭财务', 'Family finances'),
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          ft(
                            context,
                            '让每一笔花销，都有计划',
                            'Give every expense a plan',
                          ),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: context.systemCopy('上个月'),
                          onPressed: () => _stepMonth(-1),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        TextButton(
                          key: const ValueKey('family-month-picker'),
                          onPressed: _pickMonth,
                          child: Text(_month),
                        ),
                        IconButton(
                          tooltip: context.systemCopy('下个月'),
                          onPressed: () => _stepMonth(1),
                          icon: const Icon(Icons.chevron_right),
                        ),
                        if (_month != familyMonth(DateTime.now()))
                          TextButton(
                            onPressed: () => setState(
                              () => _month = familyMonth(DateTime.now()),
                            ),
                            child: Text(context.systemCopy('本月')),
                          ),
                      ],
                    ),
                    FilledButton.icon(
                      key: const ValueKey('family-add-entry'),
                      onPressed: () => _edit(book, FamilyEditorKind.entry),
                      icon: const Icon(Icons.add, size: 18),
                      label: Text(context.systemCopy('记一笔')),
                    ),
                    PopupMenuButton<String>(
                      tooltip: context.systemCopy('账本设置'),
                      onSelected: (v) {
                        if (v == 'categories') _manageCategories();
                        if (v == 'export') _act(() => _export(book));
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'categories',
                          child: Text(context.systemCopy('收支分类管理')),
                        ),
                        PopupMenuItem(
                          value: 'export',
                          child: Text(context.systemCopy('导出本月账单 CSV')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (index, title) in [
                      '总览',
                      '月度计划',
                      '账单',
                      '资产负债',
                    ].indexed)
                      ChoiceChip(
                        key: ValueKey('family-tab-$index'),
                        label: Text(title),
                        selected: _tab == index,
                        onSelected: (_) => setState(() => _tab = index),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _tab == 2
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
                        child: _ledger(book),
                      )
                    : SingleChildScrollView(
                        key: ValueKey('family-scroll-$_tab'),
                        padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
                        child: switch (_tab) {
                          0 => _overview(book),
                          1 => _plans(book),
                          _ => _assets(book),
                        },
                      ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 7,
                ),
                child: Text(
                  ft(
                    context,
                    '本机私有账本 · 人民币统一核算 · 随电脑备份保存 · 不参与设备同步',
                    'Local private ledger · CNY · Included in desktop backups · No device sync',
                  ),
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(fontSize: 11),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _overview(FamilyBook book) {
    final total = book.plans
        .where((p) => p.kind == FamilyPlanKind.total && p.month == _month)
        .firstOrNull;
    final spent = book.spent(_month), income = book.income(_month);
    final monthly = book.plans
        .where((p) => p.kind == FamilyPlanKind.monthly && p.month == _month)
        .toList();
    final plannedIds = monthly.map((p) => p.categoryId).toSet();
    final unplanned = book
        .inMonth(_month)
        .where((e) => !plannedIds.contains(e.categoryId))
        .fold(0, (s, e) => s + e.expenseMinor);
    final pending = book.schedules
        .where(
          (s) =>
              s.enabled &&
              s.startMonth.compareTo(_month) <= 0 &&
              !book.entries.any((e) => e.recurrenceKey == s.occurrence(_month)),
        )
        .fold(0, (s, e) => s + e.amountMinor);
    final budget = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(
          '本月的钱，准备花在哪里',
          action: TextButton(
            onPressed: () => setState(() => _tab = 1),
            child: Text(context.systemCopy('管理计划')),
          ),
        ),
        if (monthly.isEmpty)
          _card(
            _empty(
              '先为房租、买菜、衣服等安排预算，实际花销会自动汇总。',
              action: '制定第一项计划',
              onTap: () => _edit(book, FamilyEditorKind.plan),
            ),
          )
        else
          ...monthly.take(6).map((p) => _planRow(book, p, expandable: false)),
        if (unplanned > 0)
          Text(
            '未设置分类预算的净支出 ${money(unplanned)}；仍计入总支出。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading('家庭备忘'),
        _card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.systemCopy('本月固定待付')),
              const SizedBox(height: 8),
              Text(
                money(pending),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(context.systemCopy('待付事项不是已支出，确认支付后才入账。')),
              TextButton(
                onPressed: () => setState(() => _tab = 1),
                child: Text(context.systemCopy('查看固定账单')),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _card(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(context.systemCopy('当前家庭净资产')),
              const SizedBox(height: 8),
              Text(
                money(book.netAssets),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${context.systemCopy('应收')} ${money(book.receivable)}\n${context.systemCopy('应付')} ${money(book.payable)}',
              ),
              TextButton(
                onPressed: () => setState(() => _tab = 3),
                child: Text(context.systemCopy('资产与借还款')),
              ),
            ],
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _metrics([
          _metric('本月净支出', spent, hint: '支出扣除退款'),
          _metric('本月收入', income, hint: '不含借款和账户转账'),
          _metric('本月收支结余', income - spent, emphasize: true),
          total == null
              ? _card(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.systemCopy('月度总预算尚未设置')),
                      TextButton(
                        onPressed: () => _edit(
                          book,
                          FamilyEditorKind.plan,
                          planKind: FamilyPlanKind.total,
                        ),
                        child: Text(context.systemCopy('设置预算上限')),
                      ),
                    ],
                  ),
                )
              : _metric(
                  '总预算剩余',
                  total.limitMinor - spent,
                  hint: '上限 ${money(total.limitMinor)}',
                ),
        ]),
        const SizedBox(height: 12),
        if (book.accounts.isEmpty)
          _card(
            _empty(
              '先录入家庭账户和期初余额，再开始记账。',
              action: '添加家庭账户',
              onTap: () => _edit(book, FamilyEditorKind.account),
            ),
          ),
        if (book.accounts.any(
          (a) => a.kind != FamilyAccountKind.credit && book.balance(a.id) < 0,
        ))
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              context.systemCopy('有账户余额为负，请核对期初余额、漏记的收入或转账。'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        LayoutBuilder(
          builder: (_, bounds) => bounds.maxWidth >= 1000
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: budget),
                    const SizedBox(width: 18),
                    SizedBox(width: 310, child: side),
                  ],
                )
              : Column(children: [budget, side]),
        ),
        _heading('支出构成'),
        _card(_categoryBreakdown(book)),
        _heading('近六个月净支出'),
        _card(_trends(book)),
        _heading(
          '本月最近账单',
          action: TextButton(
            onPressed: () => setState(() => _tab = 2),
            child: Text(context.systemCopy('全部账单')),
          ),
        ),
        if (book.inMonth(_month).isEmpty)
          _empty('本月还没有实际账单，计划不会自动产生支出。')
        else
          ...book.inMonth(_month).take(5).map((e) => _entryRow(book, e)),
      ],
    );
  }

  Widget _categoryBreakdown(FamilyBook book) {
    final values = [
      for (final c in book.categories.where((c) => !c.income))
        (c, book.spent(_month, categoryId: c.id)),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    final positive = values.fold(
      1,
      (sum, row) => sum + (row.$2 > 0 ? row.$2 : 0),
    );
    return values.every((v) => v.$2 == 0)
        ? Text(context.systemCopy('记一笔后，按分类查看本月实际消费。'))
        : Column(
            children: [
              for (final (category, value) in values.where((v) => v.$2 != 0))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 110,
                        child: Text(
                          category.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: (value / positive).clamp(0, 1),
                          minHeight: 7,
                          color: Color(category.colorValue),
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                      const SizedBox(width: 12),
                      SizedBox(
                        width: 132,
                        child: Text(money(value), textAlign: TextAlign.right),
                      ),
                    ],
                  ),
                ),
            ],
          );
  }

  Widget _trends(FamilyBook book) {
    final selected = familyMonthDate(_month);
    final rows = [
      for (var i = 5; i >= 0; i--)
        (
          familyMonth(DateTime(selected.year, selected.month - i)),
          book.spent(familyMonth(DateTime(selected.year, selected.month - i))),
        ),
    ];
    final maximum = rows.fold(1, (m, r) => r.$2 > m ? r.$2 : m);
    return Column(
      children: [
        for (final (month, value) in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                SizedBox(width: 72, child: Text(month)),
                const SizedBox(width: 12),
                Expanded(
                  child: LinearProgressIndicator(
                    value: (value / maximum).clamp(0, 1),
                    minHeight: 7,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 132,
                  child: Text(money(value), textAlign: TextAlign.end),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _plans(FamilyBook book) {
    final monthly = book.plans
        .where((p) => p.month == _month && p.kind != FamilyPlanKind.project)
        .toList();
    final projects = book.plans
        .where(
          (p) =>
              p.kind == FamilyPlanKind.project && (_showClosed || !p.archived),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(
          '月度计划 · $_month',
          action: Wrap(
            spacing: 6,
            children: [
              TextButton(
                onPressed: () => _act(() async {
                  final count = await ref
                      .read(familyFinanceRepositoryProvider)
                      .copyPreviousMonth(_month);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          context.l10n.systemFormat(
                            '已沿用 {count} 项上月计划，已有计划未覆盖',
                            {'count': count},
                          ),
                        ),
                      ),
                    );
                  }
                }),
                child: Text(context.systemCopy('沿用上月')),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('family-add-plan'),
                onPressed: () => _edit(book, FamilyEditorKind.plan),
                icon: const Icon(Icons.add, size: 17),
                label: Text(context.systemCopy('添加计划')),
              ),
            ],
          ),
        ),
        Text(context.systemCopy('点击某项展开明细，直接在该计划下记一笔。分类预算和总预算分别核对，专项计划可跨月。')),
        const SizedBox(height: 12),
        if (monthly.isEmpty)
          _empty('本月尚未安排预算')
        else
          ...monthly.map((p) => _planRow(book, p)),
        _heading(
          '专项计划',
          action: TextButton.icon(
            onPressed: () => _edit(
              book,
              FamilyEditorKind.plan,
              planKind: FamilyPlanKind.project,
            ),
            icon: const Icon(Icons.add, size: 17),
            label: Text(context.systemCopy('旅游 / 聚餐等计划')),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilterChip(
            label: Text(context.systemCopy('显示已结束计划')),
            selected: _showClosed,
            onSelected: (v) => setState(() => _showClosed = v),
          ),
        ),
        const SizedBox(height: 8),
        if (projects.isEmpty)
          _empty('为一次旅游、家庭聚餐或大件消费设定单独上限。')
        else
          ...projects.map((p) => _planRow(book, p)),
        _heading(
          '每月固定账单',
          action: TextButton.icon(
            onPressed: () => _edit(book, FamilyEditorKind.schedule),
            icon: const Icon(Icons.add, size: 17),
            label: Text(context.systemCopy('添加固定事项')),
          ),
        ),
        if (book.schedules.isEmpty)
          _empty('房租、保险、通讯等可设固定日期。只提醒待付，不自动扣款或生成消费。')
        else
          ...book.schedules.map((s) {
            final paid = book.entries.any(
              (e) => e.recurrenceKey == s.occurrence(_month),
            );
            final active = s.enabled && s.startMonth.compareTo(_month) <= 0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _card(
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.name,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            '每月 ${s.dayOfMonth} 日 · 本期 ${familyDate(s.dueOn(_month))} · ${money(s.amountMinor)}',
                          ),
                          Text(
                            '${book.categoryName(s.categoryId)} · ${book.accountName(s.accountId)}${s.enabled ? '' : ' · 已停用'}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: paid || !active
                          ? null
                          : () => _edit(
                              book,
                              FamilyEditorKind.entry,
                              schedule: s,
                            ),
                      child: Text(
                        paid
                            ? '已入账'
                            : active
                            ? '确认支付'
                            : '未启用',
                      ),
                    ),
                    IconButton(
                      tooltip: context.systemCopy('编辑固定事项'),
                      onPressed: () =>
                          _edit(book, FamilyEditorKind.schedule, schedule: s),
                      icon: const Icon(Icons.more_horiz),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _planRow(FamilyBook book, FamilyPlan plan, {bool expandable = true}) {
    final spent = book.planSpent(plan), left = plan.limitMinor - spent;
    final expanded = expandable && _expandedPlan == plan.id;
    final rows = plan.kind == FamilyPlanKind.project
        ? book.entries.where((e) => e.planId == plan.id)
        : book
              .inMonth(plan.month!)
              .where(
                (e) =>
                    plan.kind == FamilyPlanKind.total ||
                    e.categoryId == plan.categoryId,
              );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: ValueKey('family-plan-${plan.id}'),
              onTap: () => setState(() {
                if (!expandable) _tab = 1;
                _expandedPlan = expanded ? null : plan.id;
              }),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    if (expandable)
                      Icon(
                        expanded ? Icons.expand_less : Icons.expand_more,
                        size: 19,
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            plan.name,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          if (plan.endDate != null)
                            Text(
                              '计划日期 ${plan.endDate}${plan.archived ? ' · 已结束' : ''}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      tooltip: context.systemCopy('计划操作'),
                      onSelected: (v) {
                        if (v == 'edit') {
                          _edit(book, FamilyEditorKind.plan, plan: plan);
                        }
                        if (v == 'delete') {
                          _confirm(
                            '删除此计划？实际账单仍然保留。',
                            () => ref
                                .read(familyFinanceRepositoryProvider)
                                .removePlan(plan.id),
                          );
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: 'edit',
                          child: Text(context.systemCopy('编辑计划')),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(context.systemCopy('删除计划')),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                Text('${context.systemCopy('计划')} ${money(plan.limitMinor)}'),
                Text('${context.systemCopy('已花')} ${money(spent)}'),
                Text(
                  left < 0 ? '超出 ${money(-left)}' : '剩余 ${money(left)}',
                  style: TextStyle(
                    color: left < 0
                        ? Theme.of(context).colorScheme.error
                        : context.flyColors.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: (spent / plan.limitMinor).clamp(0, 1),
              minHeight: 6,
              borderRadius: BorderRadius.circular(6),
              color: left < 0 ? Theme.of(context).colorScheme.error : null,
            ),
            if (expanded) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  key: ValueKey('family-plan-entry-${plan.id}'),
                  onPressed: () => _edit(
                    book,
                    FamilyEditorKind.entry,
                    categoryId: plan.categoryId,
                    projectId: plan.kind == FamilyPlanKind.project
                        ? plan.id
                        : null,
                  ),
                  icon: const Icon(Icons.add, size: 16),
                  label: Text(context.systemCopy('在这里记一笔')),
                ),
              ),
              if (rows.isEmpty)
                Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(context.systemCopy('还没有实际账单')),
                )
              else
                ...rows.take(8).map((e) => _entryRow(book, e)),
              if (rows.length > 8)
                TextButton(
                  onPressed: () => _showHistory(
                    plan.name,
                    (b) => plan.kind == FamilyPlanKind.project
                        ? b.entries.where((e) => e.planId == plan.id)
                        : b
                              .inMonth(plan.month!)
                              .where(
                                (e) =>
                                    plan.kind == FamilyPlanKind.total ||
                                    e.categoryId == plan.categoryId,
                              ),
                  ),
                  child: Text(
                    context.l10n.systemFormat('查看全部 {count} 笔', {
                      'count': rows.length,
                    }),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _ledger(FamilyBook book) {
    final query = _search.text.trim().toLowerCase();
    final rows = book
        .inMonth(_month)
        .where(
          (e) =>
              (_categoryFilter == null || e.categoryId == _categoryFilter) &&
              (_accountFilter == null ||
                  e.accountId == _accountFilter ||
                  e.targetAccountId == _accountFilter) &&
              (query.isEmpty ||
                  '${e.note} ${book.accountName(e.accountId)} ${book.categoryName(e.categoryId)} ${entryLabel(e.kind)}'
                      .toLowerCase()
                      .contains(query)),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(
          '${context.systemCopy('月度账单')} · $_month',
          action: Text('${rows.length} ${context.systemCopy('笔')}'),
        ),
        TextField(
          key: const ValueKey('family-ledger-search'),
          controller: _search,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: context.systemCopy('搜索备注、账户或分类'),
            prefixIcon: Icon(Icons.search),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            SizedBox(
              width: 200,
              child: DropdownButtonFormField<String>(
                initialValue: _categoryFilter,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: context.systemCopy('分类'),
                ),
                items: [
                  DropdownMenuItem<String>(
                    value: null,
                    child: Text(context.systemCopy('全部分类')),
                  ),
                  ...book.categories.map(
                    (c) => DropdownMenuItem(value: c.id, child: Text(c.name)),
                  ),
                ],
                onChanged: (v) => setState(() => _categoryFilter = v),
              ),
            ),
            SizedBox(
              width: 220,
              child: DropdownButtonFormField<String>(
                initialValue: _accountFilter,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: context.systemCopy('账户'),
                ),
                items: [
                  DropdownMenuItem<String>(
                    value: null,
                    child: Text(context.systemCopy('全部账户')),
                  ),
                  ...book.accounts.map(
                    (a) => DropdownMenuItem(value: a.id, child: Text(a.name)),
                  ),
                ],
                onChanged: (v) => setState(() => _accountFilter = v),
              ),
            ),
            TextButton(
              onPressed: () => _act(() => _export(book)),
              child: Text(context.systemCopy('导出本月账单')),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: rows.isEmpty
              ? _empty('当前条件下没有账单')
              : ListView.builder(
                  key: const ValueKey('family-ledger-list'),
                  itemCount: rows.length,
                  itemBuilder: (_, i) => _entryRow(book, rows[i]),
                ),
        ),
        const SizedBox(height: 14),
        Text(
          '本月全部实际收入 ${money(book.income(_month))} · 净支出 ${money(book.spent(_month))}；转账、余额校准及借还本金不作为日常收支。',
        ),
      ],
    );
  }

  Widget _entryRow(FamilyBook book, FamilyEntry entry) {
    final sign = entry.kind == FamilyEntryKind.adjustment
        ? ''
        : [
            FamilyEntryKind.expense,
            FamilyEntryKind.lend,
            FamilyEntryKind.repayBorrow,
          ].contains(entry.kind)
        ? '−'
        : entry.kind == FamilyEntryKind.transfer
        ? ''
        : '+';
    return ListTile(
      key: ValueKey('family-entry-${entry.id}'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(switch (entry.kind) {
        FamilyEntryKind.transfer => Icons.swap_horiz,
        FamilyEntryKind.refund => Icons.undo,
        FamilyEntryKind.expense => Icons.north_east,
        _ => Icons.south_west,
      }, size: 19),
      title: Text(
        entry.note.isEmpty ? entryLabel(entry.kind) : entry.note,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${entry.bookedDate} · ${entryLabel(entry.kind)}${entry.categoryId == null ? '' : ' · ${book.categoryName(entry.categoryId)}'} · ${book.accountName(entry.accountId)}${entry.targetAccountId == null ? '' : ' → ${book.accountName(entry.targetAccountId)}'}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$sign${money(entry.amountMinor)}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          PopupMenuButton<String>(
            tooltip: context.systemCopy('账单操作'),
            onSelected: (v) {
              if (v == 'edit') {
                _edit(book, FamilyEditorKind.entry, entry: entry);
              }
              if (v == 'refund') {
                _edit(book, FamilyEditorKind.entry, refundOriginal: entry);
              }
              if (v == 'delete') {
                _confirm('删除这笔账单？余额和预算会重新计算。', () async {
                  final deleted = await ref
                      .read(familyFinanceRepositoryProvider)
                      .removeEntry(entry.id);
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        duration: const Duration(seconds: 4),
                        content: Text(context.systemCopy('已删除账单')),
                        action: SnackBarAction(
                          label: '撤销',
                          onPressed: () => _act(
                            () => ref
                                .read(familyFinanceRepositoryProvider)
                                .saveEntry(deleted),
                          ),
                        ),
                      ),
                    );
                  }
                });
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'edit',
                child: Text(context.systemCopy('编辑')),
              ),
              if (entry.kind == FamilyEntryKind.expense)
                PopupMenuItem(
                  value: 'refund',
                  child: Text(context.systemCopy('记录退款')),
                ),
              PopupMenuItem(
                value: 'delete',
                child: Text(context.systemCopy('删除')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _assets(FamilyBook book) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _metrics([
        _metric('家庭总资产', book.assets, hint: '正余额、资产估值及应收本金'),
        _metric('家庭总负债', book.liabilities, hint: '账户欠款及应付本金'),
        _metric('家庭净资产', book.netAssets, emphasize: true),
        _metric(
          '现金与存款',
          book.accounts
              .where(
                (a) => [
                  FamilyAccountKind.cash,
                  FamilyAccountKind.bank,
                  FamilyAccountKind.savings,
                ].contains(a.kind),
              )
              .fold(0, (s, a) => s + book.balance(a.id)),
          hint: '不含借出款及非现金资产',
        ),
      ]),
      _heading(
        '家庭账户与资产',
        action: FilledButton.tonalIcon(
          key: const ValueKey('family-add-account'),
          onPressed: () => _edit(book, FamilyEditorKind.account),
          icon: const Icon(Icons.add, size: 17),
          label: Text(context.systemCopy('添加账户')),
        ),
      ),
      Text(
        context.systemCopy('信用卡欠款记在信用账户中，还款用账户转账；房产和投资按手动估值记录，估值变化用“校准余额”。'),
      ),
      const SizedBox(height: 12),
      if (book.accounts.isEmpty)
        _empty('添加现金、银行卡、储蓄、信用账户、房产或其他资产。')
      else
        ...book.accounts.map(
          (a) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _card(
              Row(
                children: [
                  const Icon(Icons.account_balance_wallet_outlined, size: 21),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.name,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Text(
                          '${accountLabel(a.kind)}${a.archived ? ' · 已停用' : ''}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    money(book.balance(a.id)),
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: context.systemCopy('账户操作'),
                    onSelected: (v) {
                      if (v == 'edit') {
                        _edit(book, FamilyEditorKind.account, account: a);
                      }
                      if (v == 'adjust') {
                        _edit(book, FamilyEditorKind.adjust, account: a);
                      }
                      if (v == 'history') {
                        _showHistory(
                          a.name,
                          (b) => b.entries.where(
                            (e) =>
                                e.accountId == a.id ||
                                e.targetAccountId == a.id,
                          ),
                        );
                      }
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'history',
                        child: Text(context.systemCopy('账户流水')),
                      ),
                      PopupMenuItem(
                        value: 'adjust',
                        child: Text(context.systemCopy('校准余额')),
                      ),
                      PopupMenuItem(
                        value: 'edit',
                        child: Text(context.systemCopy('编辑 / 停用账户')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      _heading(
        '借款与人情往来',
        action: TextButton.icon(
          key: const ValueKey('family-add-debt'),
          onPressed: () => _edit(book, FamilyEditorKind.debt),
          icon: const Icon(Icons.add, size: 17),
          label: Text(context.systemCopy('记录借入 / 借出')),
        ),
      ),
      Text(context.systemCopy('借还本金改变余额和债权债务，不计入收入或消费；送礼、人情支出请在“人情往来”分类记账。')),
      const SizedBox(height: 12),
      if (book.debts.isEmpty)
        _empty('暂无借款往来')
      else
        ...book.debts.map((d) {
          final outstanding = book.outstanding(d);
          final overdue =
              outstanding > 0 &&
              d.dueDate != null &&
              d.dueDate!.compareTo(familyDate(DateTime.now())) < 0;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _card(
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${d.name} · ${d.party}',
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              '${d.borrowed ? '应付本金' : '应收本金'}${d.dueDate == null ? '' : ' · 约定 ${d.dueDate}'}${overdue ? ' · 已逾期' : ''}',
                              style: TextStyle(
                                color: overdue
                                    ? Theme.of(context).colorScheme.error
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        outstanding == 0 ? '已结清' : money(outstanding),
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      PopupMenuButton<String>(
                        tooltip: context.systemCopy('借款操作'),
                        onSelected: (v) {
                          if (v == 'edit') {
                            _edit(book, FamilyEditorKind.debt, debt: d);
                          }
                          if (v == 'delete') {
                            _confirm(
                              '删除此借款记录？有关联流水的记录不能删除。',
                              () => ref
                                  .read(familyFinanceRepositoryProvider)
                                  .removeDebt(d.id),
                            );
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'edit',
                            child: Text(context.systemCopy('编辑往来信息')),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text(context.systemCopy('删除记录')),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: () => _showHistory(
                          d.name,
                          (b) => b.entries.where((e) => e.debtId == d.id),
                        ),
                        child: Text(context.systemCopy('往来明细')),
                      ),
                      TextButton(
                        onPressed: () => _edit(
                          book,
                          FamilyEditorKind.entry,
                          debt: d,
                          entryKind: d.borrowed
                              ? FamilyEntryKind.borrow
                              : FamilyEntryKind.lend,
                        ),
                        child: Text(d.borrowed ? '追加借入' : '追加借出'),
                      ),
                      FilledButton.tonal(
                        onPressed: outstanding <= 0
                            ? null
                            : () => _edit(
                                book,
                                FamilyEditorKind.entry,
                                debt: d,
                                entryKind: d.borrowed
                                    ? FamilyEntryKind.repayBorrow
                                    : FamilyEntryKind.collectLend,
                              ),
                        child: Text(d.borrowed ? '归还本金' : '收回本金'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
    ],
  );

  Future<void> _confirm(String message, Future<void> Function() action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.systemCopy('确认操作')),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(context.systemCopy('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.systemCopy('确认')),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _act(action);
  }

  Future<void> _showHistory(
    String title,
    Iterable<FamilyEntry> Function(FamilyBook) filter,
  ) => showDialog<void>(
    context: context,
    builder: (ctx) => Consumer(
      builder: (_, ref, _) {
        final book =
            ref.watch(familyFinanceBookProvider).valueOrNull ??
            const FamilyBook();
        final entries = filter(book).toList();
        return AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 740,
            height: 480,
            child: entries.isEmpty
                ? _empty('暂无流水')
                : ListView.builder(
                    itemCount: entries.length,
                    itemBuilder: (_, i) => _entryRow(book, entries[i]),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(context.systemCopy('关闭')),
            ),
          ],
        );
      },
    ),
  );
  Future<void> _manageCategories() => showDialog<void>(
    context: context,
    builder: (ctx) => Consumer(
      builder: (_, ref, _) {
        final book =
            ref.watch(familyFinanceBookProvider).valueOrNull ??
            const FamilyBook();
        return AlertDialog(
          title: Text(context.systemCopy('收支分类')),
          content: SizedBox(
            width: 480,
            height: 450,
            child: ListView(
              children: [
                for (final c in book.categories)
                  ListTile(
                    title: Text(c.name),
                    subtitle: Text(
                      '${c.income ? '收入' : '支出'}${c.archived ? ' · 已停用' : ''}',
                    ),
                    trailing: const Icon(Icons.edit_outlined, size: 18),
                    onTap: () =>
                        _edit(book, FamilyEditorKind.category, category: c),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(context.systemCopy('关闭')),
            ),
            FilledButton(
              onPressed: () => _edit(book, FamilyEditorKind.category),
              child: Text(context.systemCopy('新增分类')),
            ),
          ],
        );
      },
    ),
  );
  Future<void> _export(FamilyBook book) async {
    final location = await getSaveLocation(
      suggestedName: 'Family-ledger-$_month.csv',
    );
    if (location == null) return;
    String cell(String value) {
      final safe = RegExp(r'^[=+\-@\t\r]').hasMatch(value) ? "'$value" : value;
      return '"${safe.replaceAll('"', '""')}"';
    }

    final rows = <List<String>>[
      ['日期', '类型', '金额CNY', '账户', '转入账户', '分类', '备注'],
      ...book
          .inMonth(_month)
          .map(
            (e) => [
              e.bookedDate,
              entryLabel(e.kind),
              FamilyMoney.text(e.amountMinor),
              book.accountName(e.accountId),
              book.accountName(e.targetAccountId),
              book.categoryName(e.categoryId),
              e.note,
            ],
          ),
    ];
    await File(location.path).writeAsString(
      '\ufeff${rows.map((r) => r.map(cell).join(',')).join('\r\n')}',
    );
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.systemCopy('已导出本月账单'))));
    }
  }
}
