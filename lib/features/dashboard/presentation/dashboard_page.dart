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
final _dashboardFilterProvider = StateProvider<String?>((ref) => null);

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Material(
    color: Theme.of(context).scaffoldBackgroundColor,
    child: SafeArea(
      child: Padding(
        padding: EdgeInsets.all(isPhoneLayout(context) ? 12 : 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FlyPageHeader(
              title: context.l10n.t('workspaceToday'),
              subtitle: context.l10n.t('workspaceIntro'),
              actions: [
                if (!isPhoneLayout(context))
                  TextButton.icon(
                    onPressed: () => showGlobalSearchPalette(context),
                    icon: const Icon(Icons.keyboard_command_key, size: 18),
                    label: Text(context.l10n.t('commandPalette')),
                  ),
                TextButton.icon(
                  onPressed: () => showQuickCapture(context),
                  icon: const Icon(Icons.add, size: 18),
                  label: Text(context.l10n.t('quickCapture')),
                ),
                if (ref.watch(aiClientProvider) != null)
                  TextButton.icon(
                    onPressed: () => showBusinessWorkflow(
                      context,
                      ref.read(aiClientProvider)!,
                      initial: 'daily_plan',
                      dashboard: true,
                    ),
                    icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                    label: Text(context.l10n.t('existingAiPlan')),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Expanded(
              child: ref
                  .watch(dashboardProvider)
                  .when(
                    loading: () => const Center(
                      child: CircularProgressIndicator.adaptive(),
                    ),
                    error: (error, _) => FlyErrorState(
                      message: context.flyError(error),
                      onRetry: () => ref.invalidate(dashboardProvider),
                    ),
                    data: (data) => _TodayWorkspace(data: data),
                  ),
            ),
          ],
        ),
      ),
    ),
  );
}

enum _Source { customer, task, order }

class _ActionEntry {
  const _ActionEntry(this.source, this.record);
  final _Source source;
  final DashboardEntry record;
}

class _TodayWorkspace extends ConsumerWidget {
  const _TodayWorkspace({required this.data});
  final DashboardSnapshot data;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(_dashboardFilterProvider);
    final tasks = <String, DashboardEntry>{
      for (final item in data.todayTasks) item.id: item,
      if (filter != 'tasks')
        for (final item in data.importantUrgentTasks) item.id: item,
    };
    final orders = <String, DashboardEntry>{
      if (filter != 'urgent')
        for (final item in data.outstandingOrders) item.id: item,
      if (filter != 'outstanding')
        for (final item in data.urgentOrders) item.id: item,
    };
    final entries = <_ActionEntry>[
      if (filter == null || filter == 'customers')
        for (final item in data.todayCustomers)
          _ActionEntry(_Source.customer, item),
      if (filter == null || filter == 'tasks' || filter == 'important')
        for (final item
            in filter == 'important' ? data.importantUrgentTasks : tasks.values)
          _ActionEntry(_Source.task, item),
      if (filter == null || filter == 'urgent' || filter == 'outstanding')
        for (final item in orders.values) _ActionEntry(_Source.order, item),
    ];
    void select(String? key) =>
        ref.read(_dashboardFilterProvider.notifier).state = filter == key
        ? null
        : key;
    final overview = _BusinessOverview(
      data: data,
      filter: filter,
      onSelected: select,
    );
    final queue = Material(
      color: context.flyColors.surface,
      borderRadius: BorderRadius.circular(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    context.l10n.t('actionQueue'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                Text(
                  '${entries.length} ${context.l10n.t('items')}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 6,
              children: [
                ChoiceChip(
                  label: Text(context.l10n.t('all')),
                  selected: filter == null,
                  onSelected: (_) => select(null),
                ),
                if (filter != null)
                  InputChip(
                    label: Text(context.l10n.t('dashboardFilter_$filter')),
                    onDeleted: () => select(null),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: entries.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.task_alt,
                            color: context.flyColors.textSecondary,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            context.l10n.t(
                              filter == null
                                  ? 'noActionsNow'
                                  : 'noMatchingActions',
                            ),
                            textAlign: TextAlign.center,
                          ),
                          if (filter != null)
                            TextButton(
                              onPressed: () => select(null),
                              child: Text(context.l10n.t('resetFilter')),
                            ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    key: PageStorageKey('dashboard-queue-$filter'),
                    itemCount: entries.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, indent: 48, endIndent: 16),
                    itemBuilder: (_, i) => _ActionRow(
                      key: ValueKey(
                        '${entries[i].source.name}-${entries[i].record.id}',
                      ),
                      entry: entries[i],
                      urgent:
                          entries[i].source == _Source.order &&
                          data.urgentOrders.any(
                            (order) => order.id == entries[i].record.id,
                          ),
                    ),
                  ),
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= 850) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 7, child: queue),
              const SizedBox(width: 20),
              Expanded(flex: 3, child: overview),
            ],
          );
        }
        if (box.maxHeight < 340) {
          // A phone in landscape still needs room for the queue's heading,
          // filters and rows. Let the workspace scroll instead of overflowing.
          return ListView(
            children: [
              SizedBox(height: 150, child: overview),
              const SizedBox(height: 12),
              SizedBox(height: 400, child: queue),
            ],
          );
        }
        return Column(
          children: [
            SizedBox(height: box.maxHeight < 420 ? 100 : 150, child: overview),
            const SizedBox(height: 12),
            Expanded(child: queue),
          ],
        );
      },
    );
  }
}

class _BusinessOverview extends StatelessWidget {
  const _BusinessOverview({
    required this.data,
    required this.filter,
    required this.onSelected,
  });
  final DashboardSnapshot data;
  final String? filter;
  final ValueChanged<String?> onSelected;
  @override
  Widget build(BuildContext context) => Material(
    color: context.flyColors.surface,
    borderRadius: BorderRadius.circular(12),
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.l10n.t('businessOverview'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          for (final metric in [
            (
              'customers',
              context.crmCopy('今天需跟进客户'),
              data.todayCustomers.length,
              Icons.people_outline,
            ),
            (
              'tasks',
              context.crmCopy('今天任务'),
              data.todayTasks.length,
              Icons.check_box_outlined,
            ),
            (
              'outstanding',
              context.crmCopy('待收款订单'),
              data.outstandingOrders.length,
              Icons.account_balance_wallet_outlined,
            ),
            (
              'urgent',
              context.crmCopy('紧急订单'),
              data.urgentOrders.length,
              Icons.priority_high,
            ),
            (
              'important',
              context.l10n.t('importantUrgentLabel'),
              data.importantUrgentTasks.length,
              Icons.flag_outlined,
            ),
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: ListTile(
                key: ValueKey('dashboard-metric-${metric.$1}'),
                selected: filter == metric.$1,
                selectedTileColor: context.flyColors.selected,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                leading: Icon(metric.$4, size: 19),
                title: Text(
                  metric.$2,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                trailing: Text(
                  '${metric.$3}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                onTap: () => onSelected(metric.$1),
              ),
            ),
          if (data.outstandingByCurrency.isNotEmpty) ...[
            const Divider(),
            const SizedBox(height: 12),
            Text(
              context.l10n.t('receivablesByCurrency'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            for (final currency in data.outstandingByCurrency.entries)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FlyMoneyText(
                  '${currency.key == 'CNY' ? 'RMB' : currency.key} ${(currency.value / 100).toStringAsFixed(2)}',
                  color: context.flyColors.moneyOutstanding,
                ),
              ),
          ],
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 16),
          Text(
            context.crmCopy('本月利润'),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 6),
          FlyMoneyText(
            'RMB ${(data.monthProfitRmb / 100).toStringAsFixed(2)}',
            color: data.monthProfitRmb < 0
                ? context.flyColors.moneyNegative
                : context.flyColors.moneyPositive,
          ),
          const SizedBox(height: 6),
          Text(
            context.l10n.t('estimatedProfitNotice'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (data.monthMissingRateCount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${data.monthMissingRateCount} ${context.l10n.t('missingRateOrders')}',
                style: TextStyle(color: context.flyColors.warning),
              ),
            ),
        ],
      ),
    ),
  );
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
          .watch(customerProvider(entry.record.id))
          .valueOrNull
          ?.nextFollowUpDate;
      final today = ref.watch(localTodayProvider);
      overdue = due != null && due.isBefore(today);
    } else if (entry.source == _Source.task) {
      final task = ref.watch(taskProvider(entry.record.id)).valueOrNull;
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
