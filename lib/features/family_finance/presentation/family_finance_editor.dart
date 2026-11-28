import '../../../l10n/fly_localizations.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/service_error_copy.dart';
import '../domain/family_finance.dart';
import 'family_finance_providers.dart';
import 'finance_labels.dart';

enum FamilyEditorKind { entry, plan, account, adjust, debt, schedule, category }

Future<void> showFamilyEditor(
  BuildContext context, {
  required FamilyEditorKind kind,
  required FamilyBook book,
  required String month,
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
}) => showDialog<void>(
  context: context,
  builder: (_) => FamilyFinanceEditor(
    kind: kind,
    book: book,
    month: month,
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
  ),
);

class FamilyFinanceEditor extends ConsumerStatefulWidget {
  const FamilyFinanceEditor({
    super.key,
    required this.kind,
    required this.book,
    required this.month,
    this.entry,
    this.plan,
    this.account,
    this.debt,
    this.schedule,
    this.category,
    this.categoryId,
    this.projectId,
    this.entryKind,
    this.planKind,
    this.refundOriginal,
  });
  final FamilyEditorKind kind;
  final FamilyBook book;
  final String month;
  final FamilyEntry? entry, refundOriginal;
  final FamilyPlan? plan;
  final FamilyAccount? account;
  final FamilyDebt? debt;
  final FamilySchedule? schedule;
  final FamilyCategory? category;
  final String? categoryId, projectId;
  final FamilyEntryKind? entryKind;
  final FamilyPlanKind? planKind;
  @override
  ConsumerState<FamilyFinanceEditor> createState() =>
      _FamilyFinanceEditorState();
}

class _FamilyFinanceEditorState extends ConsumerState<FamilyFinanceEditor> {
  final _name = TextEditingController(),
      _amount = TextEditingController(),
      _note = TextEditingController();
  final _party = TextEditingController(),
      _day = TextEditingController(text: '1');
  late String _id;
  late FamilyEntryKind _entryKind;
  late FamilyPlanKind _planKind;
  late FamilyAccountKind _accountKind;
  String? _accountId, _targetId, _categoryId, _projectId, _dueDate;
  late String _date;
  bool _borrowed = true, _alreadyInBalance = true, _incomeCategory = false;
  bool _archived = false, _enabled = true, _busy = false;
  String? _error;
  int _color = 0xff8fa58b;

  @override
  void initState() {
    super.initState();
    final w = widget;
    _id =
        switch (w.kind) {
          FamilyEditorKind.entry => w.entry?.id,
          FamilyEditorKind.plan => w.plan?.id,
          FamilyEditorKind.account || FamilyEditorKind.adjust => w.account?.id,
          FamilyEditorKind.debt => w.debt?.id,
          FamilyEditorKind.schedule => w.schedule?.id,
          FamilyEditorKind.category => w.category?.id,
        } ??
        ref.read(familyFinanceRepositoryProvider).newId();
    _entryKind =
        w.entry?.kind ??
        (w.refundOriginal != null
            ? FamilyEntryKind.refund
            : w.entryKind ?? FamilyEntryKind.expense);
    _planKind = w.plan?.kind ?? w.planKind ?? FamilyPlanKind.monthly;
    _accountKind = w.account?.kind ?? FamilyAccountKind.bank;
    _name.text =
        w.plan?.name ??
        w.account?.name ??
        w.debt?.name ??
        w.schedule?.name ??
        w.category?.name ??
        '';
    _note.text =
        w.entry?.note ??
        w.debt?.note ??
        (w.schedule != null && w.kind == FamilyEditorKind.entry
            ? w.schedule!.name
            : '');
    final minor =
        w.entry?.amountMinor ??
        w.plan?.limitMinor ??
        w.account?.openingMinor ??
        w.debt?.openingMinor ??
        w.schedule?.amountMinor;
    _amount.text = minor == null
        ? ''
        : FamilyMoney.text(
            w.account?.kind == FamilyAccountKind.credit &&
                    w.kind == FamilyEditorKind.account
                ? minor.abs()
                : minor,
          );
    if (w.kind == FamilyEditorKind.adjust && w.account != null) {
      _amount.text = FamilyMoney.text(w.book.balance(w.account!.id));
    }
    if (w.refundOriginal != null) {
      final refunded = w.book.entries
          .where((e) => e.refundOf == w.refundOriginal!.id)
          .fold(0, (sum, e) => sum + e.amountMinor);
      _amount.text = FamilyMoney.text(w.refundOriginal!.amountMinor - refunded);
    }
    if (w.debt != null && w.kind == FamilyEditorKind.entry) {
      _amount.text =
          [
            FamilyEntryKind.repayBorrow,
            FamilyEntryKind.collectLend,
          ].contains(_entryKind)
          ? FamilyMoney.text(w.book.outstanding(w.debt!))
          : '';
    }
    if (w.debt != null && w.kind == FamilyEditorKind.debt) {
      _amount.text = FamilyMoney.text(w.book.outstanding(w.debt!));
    }
    _accountId =
        w.entry?.accountId ??
        w.refundOriginal?.accountId ??
        w.schedule?.accountId ??
        w.book.accounts.where((a) => !a.archived).firstOrNull?.id;
    _targetId = w.entry?.targetAccountId;
    _categoryId =
        w.entry?.categoryId ??
        w.refundOriginal?.categoryId ??
        w.plan?.categoryId ??
        w.categoryId ??
        w.schedule?.categoryId;
    _categoryId ??= w.book.categories
        .where(
          (c) =>
              !c.archived && c.income == (_entryKind == FamilyEntryKind.income),
        )
        .firstOrNull
        ?.id;
    _projectId = w.entry?.planId ?? w.refundOriginal?.planId ?? w.projectId;
    _party.text = w.debt?.party ?? '';
    _borrowed = w.debt?.borrowed ?? true;
    _incomeCategory = w.category?.income ?? false;
    _archived =
        w.account?.archived ??
        w.category?.archived ??
        w.plan?.archived ??
        false;
    _enabled = w.schedule?.enabled ?? true;
    _day.text = (w.schedule?.dayOfMonth ?? 1).toString();
    _color = w.category?.colorValue ?? _color;
    _dueDate = w.plan?.endDate ?? w.debt?.dueDate;
    final now = DateTime.now();
    final selected = familyMonthDate(w.month);
    _date =
        w.entry?.bookedDate ??
        (w.month.compareTo(familyMonth(now)) < 0
            ? familyDate(DateTime(selected.year, selected.month, 1))
            : familyDate(now));
  }

  @override
  void dispose() {
    for (final c in [_name, _amount, _note, _party, _day]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _title => switch (widget.kind) {
    FamilyEditorKind.entry =>
      '${widget.entry == null ? '记录' : '编辑'}${entryLabel(_entryKind)}',
    FamilyEditorKind.account => widget.account == null ? '添加账户 / 资产' : '编辑账户',
    FamilyEditorKind.adjust => '校准账户余额',
    FamilyEditorKind.plan => widget.plan == null ? '制定计划' : '编辑计划',
    FamilyEditorKind.debt => widget.debt == null ? '记录借款往来' : '借款信息',
    FamilyEditorKind.schedule => widget.schedule == null ? '固定月度账单' : '编辑固定账单',
    FamilyEditorKind.category => widget.category == null ? '新增收支分类' : '编辑分类',
  };
  Widget _field(
    String label,
    TextEditingController controller, {
    bool amount = false,
    bool enabled = true,
    int lines = 1,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextField(
      key: ValueKey(
        'family-form-${controller == _amount
            ? 'amount'
            : controller == _name
            ? 'name'
            : controller == _note
            ? 'note'
            : controller == _party
            ? 'party'
            : 'day'}',
      ),
      controller: controller,
      enabled: enabled,
      minLines: lines,
      maxLines: lines == 1 ? 1 : lines + 2,
      keyboardType: amount
          ? const TextInputType.numberWithOptions(decimal: true, signed: true)
          : TextInputType.multiline,
      decoration: InputDecoration(
        labelText: label,
        prefixText: amount ? '¥ ' : null,
      ),
      onChanged: amount && widget.kind == FamilyEditorKind.entry
          ? (_) => setState(() {})
          : null,
    ),
  );
  Widget _choice<T>(
    String label,
    T? value,
    List<(T, String)> items,
    ValueChanged<T?> change, {
    bool enabled = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: DropdownButtonFormField<T>(
      key: ValueKey('family-choice-$label-$value'),
      initialValue: items.any((i) => i.$1 == value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: items
          .map(
            (i) => DropdownMenuItem<T>(
              value: i.$1,
              child: Text(i.$2, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: !enabled ? null : (v) => setState(() => change(v)),
    ),
  );
  Widget _dateField(
    String label,
    String? value,
    ValueChanged<String?> change, {
    bool optional = false,
    bool pastOnly = false,
  }) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    subtitle: Text(value ?? '未设置'),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (optional && value != null)
          IconButton(
            tooltip: context.systemCopy('清除日期'),
            onPressed: () => setState(() => change(null)),
            icon: const Icon(Icons.close, size: 18),
          ),
        const Icon(Icons.calendar_today_outlined, size: 18),
      ],
    ),
    onTap: () async {
      final picked = await showDatePicker(
        context: context,
        initialDate: value == null ? DateTime.now() : DateTime.parse(value),
        firstDate: DateTime(1900),
        lastDate: pastOnly ? DateTime.now() : DateTime(2100),
      );
      if (mounted && picked != null) setState(() => change(familyDate(picked)));
    },
  );

  List<Widget> _fields(FamilyBook book) {
    final accounts = book.accounts
        .where((a) => !a.archived || a.id == _accountId)
        .map((a) => (a.id, '${a.name} · ${money(book.balance(a.id))}'))
        .toList();
    final categories = book.categories
        .where((c) => !c.archived || c.id == _categoryId)
        .where((c) => c.income == (_entryKind == FamilyEntryKind.income))
        .map((c) => (c.id, c.name))
        .toList();
    switch (widget.kind) {
      case FamilyEditorKind.entry:
        return [
          if (widget.entry == null &&
              widget.debt == null &&
              widget.refundOriginal == null &&
              widget.schedule == null)
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: SegmentedButton<FamilyEntryKind>(
                segments: [
                  for (final k in [
                    FamilyEntryKind.expense,
                    FamilyEntryKind.income,
                    FamilyEntryKind.transfer,
                  ])
                    ButtonSegment(value: k, label: Text(entryLabel(k))),
                ],
                selected: {_entryKind},
                onSelectionChanged: (v) => setState(() {
                  _entryKind = v.first;
                  _categoryId = book.categories
                      .where(
                        (c) =>
                            !c.archived &&
                            c.income == (_entryKind == FamilyEntryKind.income),
                      )
                      .firstOrNull
                      ?.id;
                  _projectId = null;
                }),
              ),
            ),
          _field('金额', _amount, amount: true),
          if (accounts.isEmpty)
            Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(context.systemCopy('请先在资产负债页添加账户，再记一笔。')),
            ),
          _choice('账户', _accountId, accounts, (v) => _accountId = v),
          if (_entryKind == FamilyEntryKind.transfer)
            _choice(
              '转入账户',
              _targetId,
              accounts.where((a) => a.$1 != _accountId).toList(),
              (v) => _targetId = v,
            ),
          if ([
            FamilyEntryKind.expense,
            FamilyEntryKind.income,
            FamilyEntryKind.refund,
          ].contains(_entryKind))
            _choice(
              '收支分类',
              _categoryId,
              categories,
              (v) => _categoryId = v,
              enabled: _entryKind != FamilyEntryKind.refund,
            ),
          if (_entryKind == FamilyEntryKind.expense)
            _choice<String>(
              '专项计划（可选）',
              _projectId,
              [
                (null, '不关联专项计划'),
                ...book.plans
                    .where(
                      (p) =>
                          p.kind == FamilyPlanKind.project &&
                          (!p.archived || p.id == _projectId),
                    )
                    .map((p) => (p.id, p.name)),
              ].where((i) => i.$1 != null).map((i) => (i.$1!, i.$2)).toList(),
              (v) => _projectId = v,
            ),
          if (_projectId != null && _entryKind == FamilyEntryKind.expense)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _projectId = null),
                child: Text(context.systemCopy('取消关联专项计划')),
              ),
            ),
          _dateField('发生日期', _date, (v) => _date = v!, pastOnly: true),
          _field('备注（可选）', _note, lines: 2),
          ..._budgetWarnings(book),
          if ([
            FamilyEntryKind.borrow,
            FamilyEntryKind.repayBorrow,
            FamilyEntryKind.lend,
            FamilyEntryKind.collectLend,
          ].contains(_entryKind))
            Text(context.systemCopy('这里只记录本金；利息请另记支出或收入，本金不计入月度消费。')),
        ];
      case FamilyEditorKind.account:
        final used =
            widget.account != null &&
            book.entries.any(
              (e) =>
                  e.accountId == widget.account!.id ||
                  e.targetAccountId == widget.account!.id,
            );
        return [
          _field('账户或资产名称', _name),
          _choice('账户类型', _accountKind, [
            for (final k in FamilyAccountKind.values) (k, accountLabel(k)),
          ], (v) => _accountKind = v!),
          _field(
            _accountKind == FamilyAccountKind.credit
                ? '期初欠款（填正数）'
                : '期初余额 / 估值',
            _amount,
            amount: true,
            enabled: !used,
          ),
          Text(
            used
                ? '已有流水时，请在账户菜单使用“校准余额”。校准不计入收入或支出。'
                : '填写开始记账时已有的金额；房产、投资按你的估值录入。本期先使用人民币统一核算。',
          ),
          if (widget.account != null)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.systemCopy('停用账户（余额需为零）')),
              value: _archived,
              onChanged: (v) => setState(() => _archived = v!),
            ),
        ];
      case FamilyEditorKind.adjust:
        return [
          Text(
            '账户：${widget.account!.name} · 当前 ${money(book.balance(widget.account!.id))}',
          ),
          const SizedBox(height: 16),
          _field('核对后的实际余额（可为负数）', _amount, amount: true),
          _field('校准说明', _note),
          Text(context.systemCopy('仅记录账面校准，不计入日常收入、消费或预算。')),
        ];
      case FamilyEditorKind.plan:
        return [
          _choice(
            '计划类型',
            _planKind,
            const [
              (FamilyPlanKind.monthly, '月度分类预算'),
              (FamilyPlanKind.project, '旅游 / 聚餐等专项计划'),
              (FamilyPlanKind.total, '月度总预算'),
            ],
            (v) => _planKind = v!,
            enabled: widget.plan == null,
          ),
          if (_planKind == FamilyPlanKind.monthly)
            _choice(
              '预算分类',
              _categoryId,
              book.categories
                  .where(
                    (c) => !c.income && (!c.archived || c.id == _categoryId),
                  )
                  .map((c) => (c.id, c.name))
                  .toList(),
              (v) {
                _categoryId = v;
                _name.text = book.categoryName(v);
              },
            ),
          if (_planKind == FamilyPlanKind.project)
            _field('计划名称，如周末聚餐 / 假期旅游', _name),
          if (_planKind != FamilyPlanKind.project)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text('${context.systemCopy('计划月份：')}${widget.month}'),
            ),
          _field('计划上限', _amount, amount: true),
          if (_planKind == FamilyPlanKind.project) ...[
            _dateField('计划完成日期', _dueDate, (v) => _dueDate = v, optional: true),
            if (widget.plan != null)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.systemCopy('计划已结束')),
                value: _archived,
                onChanged: (v) => setState(() => _archived = v!),
              ),
          ],
          Text(
            context.systemCopy(
              '记录真实支出后自动统计已花和剩余；超额会提示，不会阻止保存真实账单。月度总预算和分类预算分别核对，不重复相加。',
            ),
          ),
        ];
      case FamilyEditorKind.debt:
        return [
          _field('名称，如装修借款 / 借给家人', _name),
          _field('往来对象', _party),
          _choice(
            '往来方向',
            _borrowed,
            const [(true, '我借入的 / 应付'), (false, '我借出的 / 应收')],
            (v) => _borrowed = v!,
            enabled: widget.debt == null,
          ),
          _field('本金', _amount, amount: true, enabled: widget.debt == null),
          if (widget.debt == null) ...[
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.systemCopy('已有借款，资金已包含在账户期初余额中')),
              subtitle: Text(context.systemCopy('取消勾选表示现在发生，同时记录资金流入或流出。')),
              value: _alreadyInBalance,
              onChanged: (v) => setState(() => _alreadyInBalance = v!),
            ),
            if (!_alreadyInBalance)
              _choice('资金账户', _accountId, accounts, (v) => _accountId = v),
          ],
          _dateField('约定归还日期', _dueDate, (v) => _dueDate = v, optional: true),
          _field('备注', _note, lines: 2),
          Text(
            context.systemCopy('分次归还或收回本金请使用借款卡片上的按钮；信用卡欠款在信用账户中记录，不要在这里重复录入。'),
          ),
        ];
      case FamilyEditorKind.schedule:
        return [
          _field('固定账单名称，如每月房租', _name),
          _field('每期预计金额', _amount, amount: true),
          _choice(
            '支出分类',
            _categoryId,
            book.categories
                .where((c) => !c.income)
                .map((c) => (c.id, c.name))
                .toList(),
            (v) => _categoryId = v,
          ),
          _choice('支付账户', _accountId, accounts, (v) => _accountId = v),
          _field('每月几号（1–31）', _day),
          Text(
            '从 ${widget.schedule?.startMonth ?? widget.month} 起；遇到较短月份自动使用月末。确认支付才会记账，不会自动扣款。',
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.systemCopy('启用固定账单')),
            value: _enabled,
            onChanged: (v) => setState(() => _enabled = v),
          ),
        ];
      case FamilyEditorKind.category:
        return [
          _field('分类名称', _name),
          _choice(
            '分类方向',
            _incomeCategory,
            const [(false, '支出'), (true, '收入')],
            (v) => _incomeCategory = v!,
            enabled: widget.category == null,
          ),
          if (widget.category != null)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.systemCopy('停用此分类（历史记录保留）')),
              value: _archived,
              onChanged: (v) => setState(() => _archived = v!),
            ),
        ];
    }
  }

  List<Widget> _budgetWarnings(FamilyBook book) {
    if (_entryKind != FamilyEntryKind.expense) return [];
    int amount;
    try {
      amount = FamilyMoney.parse(_amount.text);
    } on FormatException {
      return [];
    }
    final old = widget.entry;
    final candidate = FamilyEntry(
      id: _id,
      kind: _entryKind,
      amountMinor: amount,
      accountId: _accountId ?? '',
      bookedDate: _date,
      categoryId: _categoryId,
      planId: _projectId,
    );
    final projected = FamilyBook(
      entries: [...book.entries.where((e) => e.id != old?.id), candidate],
    );
    return [
      for (final plan in book.plans.where(
        (p) =>
            !p.archived &&
            (p.kind == FamilyPlanKind.project
                ? p.id == _projectId
                : p.month == _date.substring(0, 7) &&
                      (p.kind == FamilyPlanKind.total ||
                          p.categoryId == _categoryId)),
      ))
        if (projected.planSpent(plan) > plan.limitMinor)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '${plan.name}：保存后超出 ${money(projected.planSpent(plan) - plan.limitMinor)}',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
    ];
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(familyFinanceRepositoryProvider);
      switch (widget.kind) {
        case FamilyEditorKind.entry:
          final debtFlow = [
            FamilyEntryKind.borrow,
            FamilyEntryKind.repayBorrow,
            FamilyEntryKind.lend,
            FamilyEntryKind.collectLend,
          ].contains(_entryKind);
          await repo.saveEntry(
            FamilyEntry(
              id: _id,
              kind: _entryKind,
              amountMinor: FamilyMoney.parse(
                _amount.text,
                signed: _entryKind == FamilyEntryKind.adjustment,
              ),
              accountId: _accountId ?? '',
              targetAccountId: _entryKind == FamilyEntryKind.transfer
                  ? _targetId
                  : null,
              categoryId:
                  [
                    FamilyEntryKind.expense,
                    FamilyEntryKind.income,
                    FamilyEntryKind.refund,
                  ].contains(_entryKind)
                  ? _categoryId
                  : null,
              planId:
                  [
                    FamilyEntryKind.expense,
                    FamilyEntryKind.refund,
                  ].contains(_entryKind)
                  ? _projectId
                  : null,
              debtId: debtFlow ? widget.debt?.id ?? widget.entry?.debtId : null,
              recurrenceKey:
                  widget.entry?.recurrenceKey ??
                  (widget.schedule?.occurrence(widget.month)),
              refundOf: widget.refundOriginal?.id ?? widget.entry?.refundOf,
              bookedDate: _date,
              note: _note.text,
            ),
          );
        case FamilyEditorKind.account:
          var amount = FamilyMoney.parse(
            _amount.text,
            signed: true,
            zero: true,
          );
          if (_accountKind == FamilyAccountKind.credit &&
              widget.account == null) {
            amount = -amount.abs();
          }
          if (widget.account != null &&
              widget.book.entries.any(
                (e) =>
                    e.accountId == widget.account!.id ||
                    e.targetAccountId == widget.account!.id,
              )) {
            amount = widget.account!.openingMinor;
          } else if (_accountKind == FamilyAccountKind.credit) {
            amount = -amount.abs();
          }
          await repo.saveAccount(
            FamilyAccount(
              id: _id,
              name: _name.text,
              kind: _accountKind,
              openingMinor: amount,
              archived: _archived,
            ),
          );
        case FamilyEditorKind.adjust:
          await repo.adjustBalance(
            widget.account!.id,
            FamilyMoney.parse(_amount.text, signed: true, zero: true),
            _note.text,
          );
        case FamilyEditorKind.plan:
          final label = _planKind == FamilyPlanKind.total
              ? '月度总预算'
              : _planKind == FamilyPlanKind.monthly
              ? (ref.read(familyFinanceBookProvider).valueOrNull ?? widget.book)
                    .categoryName(_categoryId)
              : _name.text;
          await repo.savePlan(
            FamilyPlan(
              id: _id,
              name: label,
              kind: _planKind,
              limitMinor: FamilyMoney.parse(_amount.text),
              month: _planKind == FamilyPlanKind.project ? null : widget.month,
              categoryId: _planKind == FamilyPlanKind.monthly
                  ? _categoryId
                  : null,
              endDate: _planKind == FamilyPlanKind.project ? _dueDate : null,
              archived: _archived,
            ),
          );
        case FamilyEditorKind.debt:
          if (widget.debt == null) {
            await repo.createDebt(
              FamilyDebt(
                id: _id,
                name: _name.text,
                party: _party.text,
                borrowed: _borrowed,
                openingMinor: FamilyMoney.parse(_amount.text),
                dueDate: _dueDate,
                note: _note.text,
              ),
              accountId: _accountId,
              alreadyInBalance: _alreadyInBalance,
            );
          } else {
            await repo.updateDebtDetails(
              _id,
              name: _name.text,
              party: _party.text,
              dueDate: _dueDate,
              note: _note.text,
            );
          }
        case FamilyEditorKind.schedule:
          await repo.saveSchedule(
            FamilySchedule(
              id: _id,
              name: _name.text,
              amountMinor: FamilyMoney.parse(_amount.text),
              accountId: _accountId ?? '',
              categoryId: _categoryId ?? '',
              dayOfMonth: int.tryParse(_day.text) ?? 0,
              startMonth: widget.schedule?.startMonth ?? widget.month,
              enabled: _enabled,
            ),
          );
        case FamilyEditorKind.category:
          await repo.saveCategory(
            FamilyCategory(
              id: _id,
              name: _name.text,
              income: _incomeCategory,
              colorValue: _color,
              archived: _archived,
            ),
          );
      }
      if (mounted) {
        setState(() => _busy = false);
        Navigator.pop(context);
      }
    } catch (error) {
      if (mounted) setState(() => _error = context.flyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final book =
        ref.watch(familyFinanceBookProvider).valueOrNull ?? widget.book;
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: Text(_title),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: AbsorbPointer(
              absorbing: _busy,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ..._fields(book),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        _error!,
                        key: const ValueKey('family-form-error'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(context.systemCopy('取消')),
          ),
          FilledButton(
            key: const ValueKey('family-form-save'),
            onPressed: _busy ? null : _save,
            child: Text(_busy ? '保存中…' : '保存'),
          ),
        ],
      ),
    );
  }
}
