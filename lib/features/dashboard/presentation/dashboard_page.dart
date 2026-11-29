import '../../../shared/design_system/detent_sheet.dart';
import '../../customers/domain/customer.dart';
import '../../tasks/domain/task.dart';

import 'package:flutter/services.dart';

import '../../../shared/design_system/design_tokens.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/shell/mobile_details.dart';
import '../../../l10n/crm_copy.dart';
import '../../../l10n/fly_localizations.dart';
import '../../../l10n/service_error_copy.dart';
import '../../../shared/design_system/fly_color_scheme.dart';
import '../../../shared/design_system/responsive_layout.dart';
import '../../../shared/design_system/workspace_components.dart';
import '../../../shared/search/global_search_palette.dart';
import '../../../shared/search/quick_capture.dart';
import '../../ai/presentation/ai_client.dart';
import '../../ai/presentation/ai_workflow_panel.dart';
import '../../customers/presentation/customer_providers.dart';
import '../../tasks/domain/task_date_range.dart';
import '../../tasks/presentation/task_providers.dart';
import '../data/dashboard_service.dart';
import '../domain/dashboard_snapshot.dart';

final dashboardServiceProvider = Provider<DashboardService>(
  (ref) => DashboardService(ref.watch(databaseProvider)),
);
final dashboardProvider = StreamProvider.autoDispose<DashboardSnapshot>((ref) {
  ref.watch(localTodayProvider);
  return ref.watch(dashboardServiceProvider).watch();
});

class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key});
  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

enum _Source { customer, task, order }

class _ActionEntry {
  const _ActionEntry(this.source, this.record);
  final _Source source;
  final DashboardEntry record;
}

// A single collection subscription per source, not one persistent DB stream per scrolled row.
final _dashboardCustomerIndex = Provider.autoDispose<Map<String, Customer>>(
  (ref) => {
    for (final item
        in ref.watch(allCustomersProvider).valueOrNull ?? const <Customer>[])
      item.id: item,
  },
);
final _dashboardTaskIndex = Provider.autoDispose<Map<String, FlyTask>>(
  (ref) => {
    for (final item
        in ref.watch(allTasksProvider).valueOrNull ?? const <FlyTask>[])
      item.id: item,
  },
);

final _overdueDashboardTasks = Provider.autoDispose<List<DashboardEntry>>((
  ref,
) {
  final today = ref.watch(localTodayProvider);
  return [
    for (final task in ref.watch(allTasksProvider).valueOrNull ?? const [])
      if (TaskDateRange.isOverdue(task, today))
        DashboardEntry(id: task.id, title: task.title),
  ];
});

List<_ActionEntry> _entries(
  DashboardSnapshot data,
  String kind,
  List<DashboardEntry> overdue,
) => switch (kind) {
  'customers' => [
    for (final e in data.todayCustomers) _ActionEntry(_Source.customer, e),
  ],
  'tasks' => [for (final e in data.todayTasks) _ActionEntry(_Source.task, e)],
  'overdue' => [for (final e in overdue) _ActionEntry(_Source.task, e)],
  'important' => [
    for (final e in data.importantUrgentTasks) _ActionEntry(_Source.task, e),
  ],
  'urgent' => [
    for (final e in data.urgentOrders) _ActionEntry(_Source.order, e),
  ],
  _ => [for (final e in data.outstandingOrders) _ActionEntry(_Source.order, e)],
};

String _kindLabel(BuildContext context, String kind) => switch (kind) {
  'customers' => context.crmCopy('今天需跟进客户'),
  'tasks' => context.crmCopy('今天任务'),
  'overdue' => context.l10n.isZh ? '逾期任务' : 'Overdue tasks',
  'important' => context.l10n.t('importantUrgentLabel'),
  'urgent' => context.crmCopy('紧急订单'),
  _ => context.crmCopy('待收款订单'),
};

class _DashboardPageState extends ConsumerState<DashboardPage> {
  bool drawerOpen = false;
  Future<void> openQueue(String kind, BuildContext origin) async {
    if (drawerOpen) return;
    drawerOpen = true;
    final render = origin.findRenderObject();
    final source = render is RenderBox
        ? render.localToGlobal(Offset.zero) & render.size
        : null;
    try {
      if (isPhoneLayout(context)) {
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useRootNavigator: true,
          useSafeArea: true,
          sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
              ? AnimationStyle.noAnimation
              : AnimationStyle(
                  duration: FlyMotion.drawer,
                  reverseDuration: FlyMotion.expand,
                ),
          builder: (_) => FlyDetentSheet(
            builder: (context, scroll, grip) => _ActionDrawer(
              kind: kind,
              scrollController: scroll,
              dragHandle: grip,
            ),
          ),
        );
      } else {
        await showGeneralDialog<void>(
          context: context,
          barrierDismissible: true,
          barrierLabel: context.l10n.t('close'),
          barrierColor: Colors.black.withValues(alpha: .22),
          transitionDuration: FlyMotion.duration(context, FlyMotion.drawer),
          pageBuilder: (_, _, _) => Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: MediaQuery.sizeOf(context).width.clamp(0, 520),
              height: double.infinity,
              child: _ActionDrawer(kind: kind),
            ),
          ),
          transitionBuilder: (routeContext, animation, _, child) =>
              LayoutBuilder(
                builder: (context, box) {
                  final target = Rect.fromLTWH(
                    (box.maxWidth - 520).clamp(0, box.maxWidth),
                    0,
                    box.maxWidth.clamp(0, 520),
                    box.maxHeight,
                  );
                  final rect = Rect.lerp(
                    source ?? target.translate(30, 0),
                    target,
                    Curves.easeOutCubic.transform(animation.value),
                  )!;
                  return Stack(
                    children: [
                      Positioned.fromRect(
                        rect: rect,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(
                            24 * (1 - animation.value),
                          ),
                          child: OverflowBox(
                            alignment: Alignment.topRight,
                            minWidth: target.width,
                            maxWidth: target.width,
                            minHeight: target.height,
                            maxHeight: target.height,
                            child: FadeTransition(
                              opacity: animation,
                              child: child,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
        );
      }
    } finally {
      drawerOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final zh = context.l10n.isZh;
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: SafeArea(
        child: ref
            .watch(dashboardProvider)
            .when(
              loading: () =>
                  const Center(child: CircularProgressIndicator.adaptive()),
              error: (error, _) => FlyErrorState(
                message: context.flyError(error),
                onRetry: () => ref.invalidate(dashboardProvider),
              ),
              data: (data) => LayoutBuilder(
                builder: (context, box) {
                  final compact = box.maxWidth < 760;
                  final overdue = ref.watch(_overdueDashboardTasks);
                  return SingleChildScrollView(
                    key: const PageStorageKey('dashboard-cockpit'),
                    padding: EdgeInsets.all(compact ? 16 : 28),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'FLY / BUSINESS COCKPIT',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(letterSpacing: 2),
                        ),
                        const SizedBox(height: 10),
                        FlyPageHeader(
                          title: context.l10n.t('workspaceToday'),
                          subtitle:
                              '${context.l10n.shortDate(ref.watch(localTodayProvider))}  ·  ${zh ? '让重要的进展，被看见' : 'Make room for meaningful progress'}',
                          actions: [
                            if (!isPhoneLayout(context))
                              IconButton(
                                tooltip: context.l10n.t('commandPalette'),
                                onPressed: () =>
                                    showGlobalSearchPalette(context),
                                icon: const Icon(Icons.search),
                              ),
                            FilledButton.icon(
                              onPressed: () => showQuickCapture(context),
                              icon: const Icon(Icons.add, size: 18),
                              label: Text(context.l10n.t('quickCapture')),
                            ),
                            if (ref.watch(aiClientProvider) != null)
                              OutlinedButton.icon(
                                onPressed: () => showBusinessWorkflow(
                                  context,
                                  ref.read(aiClientProvider)!,
                                  initial: 'daily_plan',
                                  dashboard: true,
                                ),
                                icon: const Icon(
                                  Icons.auto_awesome_outlined,
                                  size: 17,
                                ),
                                label: Text(context.l10n.t('existingAiPlan')),
                              ),
                          ],
                        ),
                        const SizedBox(height: 28),
                        if (compact) ...[
                          _hero(data),
                          const SizedBox(height: 12),
                          _followUps(data),
                        ] else
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 7, child: _hero(data)),
                              const SizedBox(width: 16),
                              Expanded(flex: 5, child: _followUps(data)),
                            ],
                          ),
                        const SizedBox(height: 16),
                        LayoutBuilder(
                          builder: (context, metricsBox) {
                            final columns = metricsBox.maxWidth >= 1000
                                ? 4
                                : metricsBox.maxWidth >= 440
                                ? 2
                                : 1;
                            return Wrap(
                              spacing: 16,
                              runSpacing: 16,
                              children: [
                                for (final kind in [
                                  'tasks',
                                  'overdue',
                                  'outstanding',
                                  'important',
                                ])
                                  SizedBox(
                                    width:
                                        (metricsBox.maxWidth -
                                            16 * (columns - 1)) /
                                        columns,
                                    child: _metric(data, kind, overdue),
                                  ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 28),
                        Text(
                          zh ? '今日重点' : 'Today, in focus',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 14),
                        for (final kind in [
                          'customers',
                          'overdue',
                          'tasks',
                          'urgent',
                        ])
                          _FocusGroup(
                            kind: kind,
                            entries: _entries(data, kind, overdue),
                            onOpen: (source) => openQueue(kind, source),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
      ),
    );
  }

  Widget _hero(DashboardSnapshot data) {
    final colors = context.flyColors;
    return Builder(
      builder: (source) => _CockpitCard(
        key: const ValueKey('dashboard-metric-outstanding-hero'),
        background: colors.inkSurface,
        foreground: Colors.white,
        onTap: () => openQueue('outstanding', source),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.t('receivablesByCurrency'),
                    style: const TextStyle(
                      fontSize: 13,
                      color: Color(0xFFD5E0D7),
                    ),
                  ),
                ),
                const Icon(Icons.north_east, size: 20),
              ],
            ),
            const SizedBox(height: 24),
            if (data.outstandingByCurrency.isEmpty)
              Text(
                context.l10n.isZh ? '暂无待收款' : 'No receivables',
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w600,
                ),
              )
            else
              for (final amount in data.outstandingByCurrency.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: FlyMoneyText(
                    '${amount.key == 'CNY' ? 'RMB' : amount.key} ${(amount.value / 100).toStringAsFixed(2)}',
                    color: Colors.white,
                    style: const TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -.8,
                    ),
                  ),
                ),
            const SizedBox(height: 24),
            const Divider(color: Color(0xFF406052)),
            const SizedBox(height: 12),
            Wrap(
              spacing: 32,
              runSpacing: 16,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (context.l10n.isZh
                          ? '本月预估利润'
                          : 'Estimated profit · month'),
                      style: const TextStyle(
                        color: Color(0xFFD5E0D7),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 6),
                    FlyMoneyText(
                      'RMB ${(data.monthProfitRmb / 100).toStringAsFixed(2)}',
                      color: colors.jade,
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.crmCopy('待收款订单'),
                      style: const TextStyle(
                        color: Color(0xFFD5E0D7),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${data.outstandingOrders.length}',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              context.l10n.t('estimatedProfitNotice'),
              style: const TextStyle(fontSize: 12, color: Color(0xFFD5E0D7)),
            ),
            if (data.monthMissingRateCount > 0)
              Text(
                '${data.monthMissingRateCount} ${context.l10n.t('missingRateOrders')}',
                style: TextStyle(color: colors.jade),
              ),
          ],
        ),
      ),
    );
  }

  Widget _followUps(DashboardSnapshot data) => Builder(
    builder: (source) => _CockpitCard(
      key: const ValueKey('dashboard-metric-customers'),
      background: context.flyColors.jade,
      foreground: context.flyColors.onJade,
      onTap: () => openQueue('customers', source),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _kindLabel(context, 'customers'),
                  style: const TextStyle(fontSize: 14),
                ),
              ),
              const Icon(Icons.north_east, size: 20),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            '${data.todayCustomers.length}'.padLeft(2, '0'),
            style: const TextStyle(
              fontSize: 56,
              height: 1.1,
              fontWeight: FontWeight.w600,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 18),
          if (data.todayCustomers.isEmpty)
            Text(context.l10n.t('noActionsNow'))
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final e in data.todayCustomers.take(3))
                  Tooltip(
                    message: e.title,
                    child: CircleAvatar(
                      radius: 18,
                      backgroundColor: Colors.white.withValues(alpha: .55),
                      foregroundColor: context.flyColors.onJade,
                      child: Text(
                        e.title.characters.take(1).toString().toUpperCase(),
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: Text(
                  context.l10n.isZh ? '展开跟进队列' : 'Open follow-up queue',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const Icon(Icons.arrow_forward, size: 19),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _metric(
    DashboardSnapshot data,
    String kind,
    List<DashboardEntry> overdue,
  ) => Builder(
    builder: (source) {
      final count = _entries(data, kind, overdue).length;
      final attention = kind == 'overdue' && count > 0;
      return _CockpitCard(
        key: ValueKey('dashboard-metric-$kind'),
        background: attention
            ? context.flyColors.amberSurface
            : context.flyColors.surface,
        foreground: attention
            ? context.flyColors.onAmber
            : context.flyColors.textPrimary,
        onTap: () => openQueue(kind, source),
        compact: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _kindLabel(context, kind),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                const Icon(Icons.north_east, size: 16),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              '$count',
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w600,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _CockpitCard extends StatefulWidget {
  const _CockpitCard({
    required this.background,
    required this.foreground,
    required this.child,
    required this.onTap,
    this.compact = false,
    super.key,
  });
  final Color background, foreground;
  final Widget child;
  final VoidCallback onTap;
  final bool compact;
  @override
  State<_CockpitCard> createState() => _CockpitCardState();
}

class _CockpitCardState extends State<_CockpitCard> {
  bool pressed = false;
  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: pressed ? .985 : 1,
    duration: FlyMotion.duration(context, FlyMotion.press),
    child: Material(
      color: widget.background,
      borderRadius: BorderRadius.circular(widget.compact ? 20 : 24),
      child: InkWell(
        onTap: widget.onTap,
        onHighlightChanged: (value) => setState(() => pressed = value),
        borderRadius: BorderRadius.circular(widget.compact ? 20 : 24),
        child: Padding(
          padding: EdgeInsets.all(widget.compact ? 20 : 26),
          child: IconTheme(
            data: IconThemeData(color: widget.foreground),
            child: DefaultTextStyle(
              style: Theme.of(context).textTheme.bodyMedium!
                  .copyWith(color: widget.foreground),
              child: widget.child,
            ),
          ),
        ),
      ),
    ),
  );
}

class _FocusGroup extends StatelessWidget {
  const _FocusGroup({
    required this.kind,
    required this.entries,
    required this.onOpen,
  });
  final String kind;
  final List<_ActionEntry> entries;
  final ValueChanged<BuildContext> onOpen;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: context.flyColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    _kindLabel(context, kind),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  '${entries.length}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                IconButton(
                  tooltip: context.l10n.isZh ? '查看全部' : 'View all',
                  onPressed: () => onOpen(context),
                  icon: const Icon(Icons.arrow_forward, size: 18),
                ),
              ],
            ),
            if (entries.isEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  context.l10n.t('noActionsNow'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              )
            else
              for (final entry in entries.take(3))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    entry.record.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 17),
                  onTap: () => switch (entry.source) {
                    _Source.customer => showCustomerDetailSheet(
                      context,
                      entry.record.id,
                    ),
                    _Source.task => showTaskDetailSheet(
                      context,
                      entry.record.id,
                    ),
                    _Source.order => showOrderDetailSheet(
                      context,
                      entry.record.id,
                    ),
                  },
                ),
          ],
        ),
      ),
    ),
  );
}

class _ActionDrawer extends ConsumerStatefulWidget {
  const _ActionDrawer({
    required this.kind,
    this.scrollController,
    this.dragHandle,
  });
  final String kind;
  final ScrollController? scrollController;
  final Widget? dragHandle;
  @override
  ConsumerState<_ActionDrawer> createState() => _ActionDrawerState();
}

class _ActionDrawerState extends ConsumerState<_ActionDrawer> {
  String query = '';
  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final snapshot = ref.watch(dashboardProvider);
    final all = snapshot.hasValue
        ? _entries(
            snapshot.requireValue,
            widget.kind,
            ref.watch(_overdueDashboardTasks),
          )
        : <_ActionEntry>[];
    final visible = all
        .where(
          (e) => '${e.record.title} ${e.record.subtitle}'
              .toLowerCase()
              .contains(query.toLowerCase()),
        )
        .toList();
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
      },
      child: Actions(
        actions: {
          DismissIntent: CallbackAction<DismissIntent>(
            onInvoke: (_) {
              Navigator.of(context).pop();
              return null;
            },
          ),
        },
        child: Material(
          key: const ValueKey('dashboard-action-drawer'),
          color: context.flyColors.surface,
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!keyboardOpen && widget.dragHandle != null)
                    widget.dragHandle!,
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      20,
                      keyboardOpen ? 8 : 20,
                      8,
                      keyboardOpen ? 4 : 12,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${_kindLabel(context, widget.kind)} · ${all.length}',
                            maxLines: keyboardOpen ? 1 : 2,
                            overflow: TextOverflow.ellipsis,
                            style: keyboardOpen
                                ? Theme.of(context).textTheme.titleMedium
                                : Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('dashboard-queue-close'),
                          tooltip: context.l10n.t('close'),
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: TextField(
                      key: const ValueKey('dashboard-queue-search'),
                      onChanged: (value) => setState(() => query = value),
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        hintText: context.l10n.isZh
                            ? '搜索当前队列'
                            : 'Search this queue',
                      ),
                    ),
                  ),
                  if (!keyboardOpen)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      child: Text(
                        '${visible.length} / ${all.length}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  Expanded(
                    child: snapshot.isLoading
                        ? const Center(
                            child: CircularProgressIndicator.adaptive(),
                          )
                        : snapshot.hasError
                        ? FlyErrorState(
                            message: context.flyError(snapshot.error!),
                            onRetry: () => ref.invalidate(dashboardProvider),
                          )
                        : visible.isEmpty
                        ? ListView(
                            controller: widget.scrollController,
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(24),
                                child: Center(
                                  child: Text(
                                    context.l10n.t('noMatchingActions'),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : ListView.separated(
                            key: PageStorageKey('cockpit-queue-${widget.kind}'),
                            controller: widget.scrollController,
                            padding: const EdgeInsets.only(bottom: 24),
                            itemCount: visible.length,
                            separatorBuilder: (_, _) => const Divider(
                              height: 1,
                              indent: 20,
                              endIndent: 20,
                            ),
                            itemBuilder: (_, i) => _ActionRow(
                              key: ValueKey('queue-${visible[i].record.id}'),
                              entry: visible[i],
                              urgent: widget.kind == 'urgent',
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionRow extends ConsumerWidget {
  const _ActionRow({required this.entry, required this.urgent, super.key});
  final _ActionEntry entry;
  final bool urgent;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    DateTime? due;
    var overdue = false;
    if (entry.source == _Source.customer) {
      due = ref
          .watch(
            _dashboardCustomerIndex.select((items) => items[entry.record.id]),
          )
          ?.nextFollowUpDate;
      final today = ref.watch(localTodayProvider);
      overdue = due != null && due.isBefore(today);
    } else if (entry.source == _Source.task) {
      final task = ref.watch(
        _dashboardTaskIndex.select((items) => items[entry.record.id]),
      );
      due = task?.dueDate;
      overdue =
          task != null &&
          TaskDateRange.isOverdue(task, ref.watch(localTodayProvider));
    }
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: Icon(switch (entry.source) {
        _Source.customer => Icons.people_outline,
        _Source.task => Icons.check_box_outlined,
        _Source.order => Icons.receipt_long_outlined,
      }, color: context.flyColors.textSecondary),
      title: Text(
        entry.record.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            FlyStatusChip(
              label: context.l10n.t('actionSource_${entry.source.name}'),
            ),
            if (due != null)
              Text(
                context.l10n.shortDate(due),
                style: TextStyle(
                  color: overdue
                      ? context.flyColors.warning
                      : context.flyColors.textSecondary,
                ),
              ),
            if (overdue)
              FlyStatusChip(
                label: context.l10n.t('overdue'),
                tone: FlyStatusTone.attention,
              ),
            if (urgent)
              FlyStatusChip(
                label: context.l10n.t('urgent'),
                tone: FlyStatusTone.attention,
              ),
            if (entry.record.subtitle.trim().isNotEmpty)
              Text(
                entry.record.subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
      ),
      trailing: const Icon(Icons.chevron_right, size: 18),
      onTap: () => switch (entry.source) {
        _Source.customer => showCustomerDetailSheet(context, entry.record.id),
        _Source.task => showTaskDetailSheet(context, entry.record.id),
        _Source.order => showOrderDetailSheet(context, entry.record.id),
      },
    );
  }
}
