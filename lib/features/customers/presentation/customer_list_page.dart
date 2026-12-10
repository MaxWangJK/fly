import '../../../shared/design_system/reorderable_navigation.dart';

import 'dart:async';

import 'package:flutter/services.dart';

import '../../sync/presentation/mobile_sync_button.dart';

import 'customer_followup_dialog.dart';
import '../../../shared/design_system/scrollable_record_table.dart';
import '../../../shared/design_system/overlay_anchor.dart';
import '../../../shared/design_system/record_identity.dart';
import '../../../shared/design_system/workspace_components.dart';
import '../../../shared/design_system/success_feedback.dart';
import '../../../shared/design_system/adaptive_workspace.dart';
import 'customer_view_preferences.dart';
import 'customer_view_state.dart';
import 'customer_board.dart';
import '../../../app/settings/workspace_preferences.dart';
import '../../../shared/design_system/fly_color_scheme.dart';
import '../../../shared/design_system/workspace_intents.dart';
import 'customer_create_dialog.dart';
import '../domain/customer_lifecycle.dart';
import '../../../l10n/service_error_copy.dart';

import 'package:flutter/material.dart';

import '../../../l10n/crm_copy.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../l10n/fly_localizations.dart';

import '../../../shared/design_system/design_tokens.dart';
import '../../../shared/design_system/destructive_action.dart';
import '../../../shared/formatters/relative_date_formatter.dart';
import '../../../shared/export/fly_excel_export_action.dart';
import '../../orders/domain/order.dart';
import '../../orders/presentation/order_providers.dart';
import '../../orders/presentation/order_create_dialog.dart';
import '../domain/customer.dart';
import '../import/customer_import_dialog.dart';
import 'customer_providers.dart';
import '../../../app/shell/mobile_details.dart';
import '../../../shared/design_system/responsive_layout.dart';
import '../../../shared/design_system/mobile_workspace_actions.dart';
import '../../../shared/design_system/workspace_list_columns.dart';

class CustomerListPage extends ConsumerStatefulWidget {
  const CustomerListPage({
    required this.projection,
    this.categoryId,
    super.key,
  });

  final CustomerProjection projection;
  final String? categoryId;

  @override
  ConsumerState<CustomerListPage> createState() => _CustomerListPageState();
}

class _CustomerListPageState extends ConsumerState<CustomerListPage> {
  static const _captureContextMenu = bool.fromEnvironment(
    'FLY_CAPTURE_CUSTOMER_CONTEXT_MENU',
  );
  final _workspaceSearchFocus = FocusNode();
  final _searchController = TextEditingController();
  final _followUpPending = <String>{};

  void _openCustomer(Customer customer) {
    ref.read(workspaceDetailRequestProvider('customers').notifier).state++;
    ref.read(selectedCustomerIdProvider.notifier).state = customer.id;
    if (MediaQuery.sizeOf(context).width < FlyBreakpoints.splitPane) {
      showCustomerDetailSheet(context, customer.id);
    }
  }

  void _reconcileSelection() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // Read the current route's latest result: an older frame may have been
      // scheduled before the user switched categories or changed the search.
      final current = ref.read(
        customerListProvider((
          projection: widget.projection,
          categoryId: widget.categoryId,
        )),
      );
      if (current.isLoading || current.hasError || !current.hasValue) return;
      final visible = current.requireValue;
      final selected = ref.read(selectedCustomerIdProvider);
      if (visible.any((item) => item.id == selected)) return;
      final next = visible.firstOrNull?.id;
      if (selected != next) {
        ref.read(selectedCustomerIdProvider.notifier).state = next;
      }
      if (ref.read(customerDetailExtensionProvider) !=
          DetailExtensionType.none) {
        ref.read(customerDetailExtensionProvider.notifier).state =
            DetailExtensionType.none;
      }
    });
  }

  Future<void> _toggleFollowUp(Customer customer, Offset position) async {
    if (!_followUpPending.add(customer.id)) return;
    try {
      if (customer.followedUpToday(DateTime.now())) {
        if (isPhoneLayout(context)) {
          unawaited(showCustomerDetailSheet(context, customer.id));
        }
        ref.read(selectedCustomerIdProvider.notifier).state = customer.id;
        ref.read(customerDetailExtensionProvider.notifier).state =
            DetailExtensionType.followUps;
        return;
      }
      final completed =
          await showDialog<bool>(
            context: context,
            builder: (_) => CustomerFollowUpDialog(customer: customer),
          ) ==
          true;
      if (!completed) return;
      if (!mounted) return;
      showFlySuccess(context, globalPosition: position);
    } catch (error) {
      if (!mounted) return;
      final text =
          error is StateError && error.message == 'quickFollowUpUndoUnsafe'
          ? (context.l10n.isZh
                ? '该客户已有新的跟进记录或修改，请在跟进记录中修改。'
                : 'This customer has newer follow-ups or changes. Please edit the follow-up history.')
          : context.flyError(error);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(text), duration: const Duration(seconds: 2)),
      );
    } finally {
      _followUpPending.remove(customer.id);
    }
  }

  @override
  void initState() {
    super.initState();
    _searchController.text = ref.read(customerSearchProvider);
    if (_captureContextMenu) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await Future<void>.delayed(const Duration(seconds: 2));
        if (!mounted) return;
        await showFlyDeleteContextMenu(
          context,
          const Offset(550, 235),
          label: context.crmCopy('删除客户'),
        );
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _workspaceSearchFocus.dispose();
    super.dispose();
  }

  Future<void> _showCustomerDeleteMenu(
    Customer customer,
    int orderCount,
    Offset position,
  ) async {
    ref.read(selectedCustomerIdProvider.notifier).state = customer.id;
    final action = await showMenu<String>(
      context: context,
      position: flyMenuAnchor(context, position),
      items: [
        PopupMenuItem(
          value: 'order',
          key: const ValueKey('customer-context-new-order'),
          child: Row(
            children: [
              const Icon(Icons.receipt_long_outlined, size: 18),
              const SizedBox(width: 8),
              Text(context.crmCopy('新建订单')),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: Text(
            context.crmCopy('删除客户'),
            style: const TextStyle(color: FlyColors.danger),
          ),
        ),
      ],
    );
    if (!mounted || action == null) return;
    if (action == 'order') {
      final order = await showDialog<SalesOrder>(
        context: context,
        builder: (_) => OrderCreateDialog(
          customerId: customer.id,
          customerName: customer.name,
        ),
      );
      if (order == null || !mounted) return;
      ref.read(orderCustomerFilterProvider.notifier).state = customer.id;
      ref.read(orderSearchProvider.notifier).state = '';
      ref.read(selectedOrderIdProvider.notifier).state = order.id;
      ref.read(orderExtensionProvider.notifier).state = OrderExtensionType.none;
      context.go('/orders/all');
      return;
    }
    final confirmed = await confirmFlyDestructiveAction(
      context,
      title: context.l10n.isZh
          ? '确定删除客户“${customer.name}”？'
          : 'Delete customer “${customer.name}”?',
      message: orderCount == 0
          ? context.crmCopy('客户将进入“已删除”。')
          : (context.l10n.isZh
                ? '${customer.name} 有 $orderCount 个关联订单。\n\n'
                      '删除客户后，客户将进入“已删除”，订单不会删除。是否继续？'
                : '${customer.name} has $orderCount linked orders.\n\nThe customer will move to Deleted; orders will be retained. Continue?'),
      confirmLabel: context.crmCopy('删除客户'),
    );
    if (!confirmed) return;
    await ref.read(customerRepositoryProvider).softDeleteCustomer(customer.id);
    if (ref.read(selectedCustomerIdProvider) == customer.id) {
      ref.read(selectedCustomerIdProvider.notifier).state = null;
      ref.read(customerDetailExtensionProvider.notifier).state =
          DetailExtensionType.none;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(context.crmCopy('已移动到已删除'))));
  }

  String _title(List<CustomerCategory> categories) =>
      switch (widget.projection) {
        CustomerProjection.today => context.crmCopy('今天需要联系'),
        CustomerProjection.next7Days => context.crmCopy('未来7天'),
        CustomerProjection.inbox => context.crmCopy('收集箱'),
        CustomerProjection.all => context.crmCopy('全部客户'),
        CustomerProjection.deleted => context.crmCopy('已删除'),
        CustomerProjection.category =>
          categories
                  .where((item) => item.id == widget.categoryId)
                  .firstOrNull
                  ?.name ??
              context.crmCopy('客户级别'),
      };

  @override
  Widget build(BuildContext context) {
    ref.listen(
      workspaceSearchRequestProvider,
      (_, _) => _workspaceSearchFocus.requestFocus(),
    );
    final route = (
      projection: widget.projection,
      categoryId: widget.categoryId,
    );
    final customers = ref.watch(customerListProvider(route));
    final visibleItems = customers.valueOrNull;
    if (visibleItems != null) _reconcileSelection();
    final categories =
        ref.watch(customerCategoriesProvider).valueOrNull ?? const [];
    final statuses =
        ref.watch(allCustomerStatusesProvider).valueOrNull ?? const [];
    final allOrders =
        ref
            .watch(
              ordersProvider(const OrderQuery(projection: OrderProjection.all)),
            )
            .valueOrNull ??
        const [];
    final orderCounts = <String, int>{};
    for (final order in allOrders) {
      final customerId = order.customerId;
      if (customerId != null) {
        orderCounts[customerId] = (orderCounts[customerId] ?? 0) + 1;
      }
    }
    final canCreate = widget.projection != CustomerProjection.deleted;

    if (useCompactLayout(context)) {
      return _phoneCustomers(customers, categories, statuses, orderCounts);
    }

    return SafeArea(
      child: ColoredBox(
        color: Theme.of(context).colorScheme.surface,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FlyPageHeader(
                title: _title(categories),
                actions: [
                  if (canCreate)
                    FilledButton.icon(
                      key: const ValueKey('customer-add-button'),
                      onPressed: _addOnPhone,
                      icon: const Icon(Icons.add),
                      label: Text(context.l10n.isZh ? '新建客户' : 'New customer'),
                    ),
                  if (!isMobilePlatform) ...[
                    IconButton(
                      key: const ValueKey('import-customers'),
                      tooltip: context.crmCopy('导入 Excel'),
                      onPressed: () => showDialog<Object?>(
                        context: context,
                        builder: (context) => const CustomerImportDialog(),
                      ),
                      icon: const Icon(Icons.table_view_outlined, size: 18),
                    ),
                    IconButton(
                      key: const ValueKey('export-customers'),
                      tooltip: context.crmCopy('导出 Excel'),
                      onPressed: () => showFlyExcelExport(
                        context,
                        ref,
                        origin: FlyExportOrigin.customers,
                        currentIds:
                            customers.valueOrNull
                                ?.map((item) => item.id)
                                .toSet() ??
                            <String>{},
                      ),
                      icon: const Icon(Icons.file_download_outlined, size: 18),
                    ),
                  ],
                  IconButton(
                    tooltip: context.l10n.t('customerFilters'),
                    onPressed: () => showCustomerFilters(context, ref),
                    icon: const Icon(Icons.filter_list, size: 19),
                  ),
                  if (canCreate)
                    IconButton(
                      tooltip: context.l10n.t(
                        ref.watch(customerBoardViewProvider)
                            ? 'customerListView'
                            : 'customerBoard',
                      ),
                      onPressed: () =>
                          ref.read(customerBoardViewProvider.notifier).state =
                              !ref.read(customerBoardViewProvider),
                      icon: Icon(
                        ref.watch(customerBoardViewProvider)
                            ? Icons.view_list_outlined
                            : Icons.view_kanban_outlined,
                        size: 19,
                      ),
                    ),
                  _SortButton(
                    value: ref.watch(customerSortProvider),
                    onChanged: (value) =>
                        ref.read(customerSortProvider.notifier).state = value,
                  ),
                ],
              ),
              const SizedBox(height: FlySpacing.sm),
              SizedBox(
                height: 36,
                child: TextField(
                  key: const ValueKey('customer-search'),
                  controller: _searchController,
                  focusNode: _workspaceSearchFocus,
                  onChanged: (value) =>
                      ref.read(customerSearchProvider.notifier).state = value,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: context.crmCopy(
                      '搜索名称、公司、Email、WhatsApp、Facebook',
                    ),
                    prefixIcon: const Icon(Icons.search, size: 17),
                    prefixIconColor: Theme.of(context)
                        .colorScheme
                        .onSurfaceVariant,
                    prefixIconConstraints: const BoxConstraints(minWidth: 36),
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            icon: const Icon(Icons.close, size: 16),
                            onPressed: () {
                              _searchController.clear();
                              ref.read(customerSearchProvider.notifier).state =
                                  '';
                              setState(() {});
                            },
                          ),
                    suffixIconConstraints: const BoxConstraints(minWidth: 34),
                  ),
                ),
              ),
              const SizedBox(height: FlySpacing.xs),
              const CustomerFilterBar(),
              Expanded(
                child: FlyScrollableRecordTable(
                  children: [
                    if (!ref.watch(customerBoardViewProvider) || !canCreate)
                      WorkspaceListHeader(
                        key: const ValueKey('customer-list-columns'),
                        child: WorkspaceListColumns(
                          leadingWidth: 40,
                          dateWidth: context.l10n.isZh ? 64 : 88,
                          trailingWidth: 0,
                          primary: Text(context.crmCopy('客户名称')),
                          secondary: Text(context.crmCopy('国家')),
                          status: Text(context.crmCopy('客户状态')),
                          date: Text(
                            context.crmCopy('最近跟进'),
                            textAlign: TextAlign.right,
                          ),
                          nextDate: Text(
                            context.crmCopy('下次跟进'),
                            textAlign: TextAlign.right,
                          ),
                        ),
                      ),
                    Expanded(
                      child: customers.when(
                        loading: () => const Center(
                          child: CircularProgressIndicator.adaptive(),
                        ),
                        error: (error, stack) => Center(
                          child: Text(
                            context.l10n.isZh
                                ? '客户读取失败：${context.flyError(error)}'
                                : 'Unable to load customers: ${context.flyError(error)}',
                          ),
                        ),
                        data: (items) => items.isEmpty
                            ? (ref.watch(customerUiFiltersProvider).active ||
                                      ref
                                          .watch(customerSearchProvider)
                                          .isNotEmpty
                                  ? _filteredEmpty()
                                  : const _EmptyCustomerList())
                            : ref.watch(customerBoardViewProvider) && canCreate
                            ? CustomerBoard(
                                customers: items,
                                statuses: statuses,
                              )
                            : ListView.separated(
                                key: PageStorageKey(
                                  'customers-${widget.projection.name}-${widget.categoryId}',
                                ),
                                padding: const EdgeInsets.only(bottom: 16),
                                itemCount: items.length,
                                separatorBuilder: (_, _) => Divider(
                                  height: 1,
                                  color: context.flyColors.divider.withValues(
                                    alpha: .55,
                                  ),
                                ),
                                itemBuilder: (context, index) => _CustomerRow(
                                  customer: items[index],
                                  status: statuses
                                      .where(
                                        (status) =>
                                            status.id == items[index].statusId,
                                      )
                                      .firstOrNull,
                                  selected:
                                      ref.watch(selectedCustomerIdProvider) ==
                                      items[index].id,
                                  deletedView:
                                      widget.projection ==
                                      CustomerProjection.deleted,
                                  onSelect: () => _openCustomer(items[index]),
                                  onComplete: (position) =>
                                      _toggleFollowUp(items[index], position),
                                  onRestore: () => ref
                                      .read(customerRepositoryProvider)
                                      .restoreCustomer(items[index].id),
                                  onSecondaryTapDown:
                                      widget.projection ==
                                          CustomerProjection.deleted
                                      ? null
                                      : (details) => _showCustomerDeleteMenu(
                                          items[index],
                                          orderCounts[items[index].id] ?? 0,
                                          details.globalPosition,
                                        ),
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filteredEmpty() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(context.l10n.t('noMatchingCustomers')),
        TextButton(
          onPressed: () {
            _searchController.clear();
            ref.read(customerSearchProvider.notifier).state = '';
          },
          child: Text(context.l10n.t('clearSearch')),
        ),
        TextButton(
          onPressed: () => ref.read(customerUiFiltersProvider.notifier).state =
              const CustomerUiFilters(),
          child: Text(context.l10n.t('resetFilter')),
        ),
      ],
    ),
  );

  Future<void> _addOnPhone() async {
    final customer = await showDialog<Customer>(
      context: context,
      builder: (_) => CustomerCreateDialog(
        categoryId: widget.projection == CustomerProjection.category
            ? widget.categoryId
            : null,
      ),
    );
    if (!mounted || customer == null) return;
    ref.read(selectedCustomerIdProvider.notifier).state = customer.id;
    ref.read(customerSearchProvider.notifier).state = '';
    _searchController.clear();
    // Keep the sidebar projection and its linked tag after creating a customer.
    // The dialog already defaults to the current category.
  }

  Widget _phoneCustomers(
    AsyncValue<List<Customer>> customers,
    List<CustomerCategory> categories,
    List<CustomerStatus> statuses,
    Map<String, int> orderCounts,
  ) {
    final zh = context.l10n.isZh;
    return MobileWorkspaceActions(
      actionId: 'customer',
      query: ref.watch(customerSearchProvider),
      searchHint: zh ? '搜索客户' : 'Search customers',
      onSearchChanged: (value) =>
          ref.read(customerSearchProvider.notifier).state = value,
      onAdd: widget.projection == CustomerProjection.deleted
          ? null
          : _addOnPhone,
      addInHeader: true,
      headerActions: const [MobileSyncButton(compact: true)],
      addLabel: zh ? '添加客户' : 'Add customer',
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final option in [
                            ('/customers/all', zh ? '全部' : 'All'),
                            ('/customers/today', zh ? '今天' : 'Today'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                label: Text(option.$2),
                                selected:
                                    GoRouterState.of(context).uri.path ==
                                    option.$1,
                                onSelected: (_) => context.go(option.$1),
                              ),
                            ),
                          FlyNavigationGroup(
                            group: 'customer-categories',
                            horizontal: true,
                            items: [
                              for (final c in categories)
                                (
                                  c.id,
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: ChoiceChip(
                                      label: Text(c.name),
                                      selected:
                                          GoRouterState.of(context).uri.path ==
                                          '/customers/category/${c.id}',
                                      onSelected: (_) {
                                        ref
                                                .read(
                                                  customerTagFilterProvider
                                                      .notifier,
                                                )
                                                .state =
                                            {};
                                        context.go(
                                          '/customers/category/${c.id}',
                                        );
                                      },
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: context.l10n.t('customerFilters'),
                    onPressed: () => showCustomerFilters(context, ref),
                    icon: const Icon(Icons.filter_list),
                  ),
                ],
              ),
              Expanded(
                child: customers.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator.adaptive()),
                  error: (error, _) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(context.flyError(error)),
                        TextButton(
                          onPressed: () => ref.invalidate(
                            customerListProvider((
                              projection: widget.projection,
                              categoryId: widget.categoryId,
                            )),
                          ),
                          child: Text(zh ? '重试' : 'Retry'),
                        ),
                      ],
                    ),
                  ),
                  data: (items) => items.isEmpty
                      ? (ref.watch(customerUiFiltersProvider).active ||
                                ref.watch(customerSearchProvider).isNotEmpty
                            ? _filteredEmpty()
                            : const _EmptyCustomerList())
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 24),
                          itemCount: items.length,
                          itemBuilder: (_, i) {
                            final customer = items[i];
                            final status = statuses
                                .where((s) => s.id == customer.statusId)
                                .firstOrNull;
                            return _phoneRow(
                              customer,
                              status,
                              orderCount: orderCounts[customer.id] ?? 0,
                              first: i == 0,
                              last: i == items.length - 1,
                            );
                          },
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _phoneRow(
    Customer customer,
    CustomerStatus? status, {
    required bool first,
    required bool last,
    required int orderCount,
  }) {
    final zh = context.l10n.isZh;
    final colors = context.flyColors;
    final deleted = widget.projection == CustomerProjection.deleted;
    final next = customer.nextFollowUpDate;
    final now = DateTime.now();
    final overdue =
        next != null && next.isBefore(DateTime(now.year, now.month, now.day));
    final subtitle = [
      customer.companyName.trim(),
      customer.country.trim(),
    ].where((item) => item.isNotEmpty).join(' · ');
    return Material(
      key: ValueKey('phone-customer-${customer.id}'),
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.vertical(
        top: first ? const Radius.circular(16) : Radius.zero,
        bottom: last ? const Radius.circular(16) : Radius.zero,
      ),
      child: Builder(
        builder: (rowContext) => InkWell(
          onTap: () => _openCustomer(customer),
          onLongPress: deleted
              ? null
              : () {
                  unawaited(HapticFeedback.selectionClick());
                  _showCustomerDeleteMenu(
                    customer,
                    orderCount,
                    flySuccessPosition(rowContext),
                  );
                },
          child: Column(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: subtitle.isEmpty ? 48 : 63.5,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 5,
                  ),
                  child: Row(
                    children: [
                      FlyRecordAvatar(
                        id: customer.id,
                        name: customer.name,
                        size: 40,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              customer.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w500,
                                color: colors.textPrimary,
                              ),
                            ),
                            if (subtitle.isNotEmpty)
                              Text(
                                subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: colors.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.textScalerOf(context)
                              .scale(110)
                              .clamp(110.0, 145.0),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            FlyStatusChip(
                              label: CustomerLifecycle.label(
                                customer.statusId,
                                zh: zh,
                                customName: status?.name,
                              ),
                              color: status == null
                                  ? null
                                  : Color(status.colorValue),
                            ),
                            Text(
                              overdue
                                  ? (zh ? '跟进逾期' : 'Follow-up overdue')
                                  : RelativeDateFormatter.lastFollowUp(
                                      customer.lastFollowUpAt,
                                      isZh: zh,
                                    ),
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 12,
                                color: overdue
                                    ? colors.warning
                                    : colors.textSecondary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (deleted)
                        IconButton(
                          tooltip: context.crmCopy('恢复客户'),
                          onPressed: () => ref
                              .read(customerRepositoryProvider)
                              .restoreCustomer(customer.id),
                          icon: const Icon(Icons.restore),
                        )
                      else if (widget.projection == CustomerProjection.today)
                        IconButton(
                          tooltip: zh ? '记录跟进' : 'Log follow-up',
                          onPressed: () => _toggleFollowUp(
                            customer,
                            flySuccessPosition(rowContext),
                          ),
                          icon: Icon(
                            customer.followedUpToday(now)
                                ? Icons.check_circle_outline
                                : Icons.add_task_outlined,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (!last)
                Divider(
                  height: .5,
                  thickness: .5,
                  indent: 68,
                  color: colors.divider,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CustomerRow extends ConsumerWidget {
  const _CustomerRow({
    required this.customer,
    required this.status,
    required this.selected,
    required this.deletedView,
    required this.onSelect,
    required this.onComplete,
    required this.onRestore,
    this.onSecondaryTapDown,
  });
  final Customer customer;
  final CustomerStatus? status;
  final bool selected;
  final bool deletedView;
  final VoidCallback onSelect;
  final ValueChanged<Offset> onComplete;
  final VoidCallback onRestore;
  final GestureTapDownCallback? onSecondaryTapDown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compactRows = ref.watch(workspacePreferencesProvider).compactRows;
    final followed = customer.followedUpToday(DateTime.now());
    final statusLabel = CustomerLifecycle.label(
      customer.statusId,
      zh: context.l10n.isZh,
      customName: status?.name,
    );
    return Material(
      color: selected
          ? context.flyColors.selected
          : Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(),
      child: InkWell(
        onTap: onSelect,
        onSecondaryTapDown: onSecondaryTapDown,
        borderRadius: BorderRadius.circular(4),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: compactRows ? 52 : 70),
          child: WorkspaceListColumns(
            key: ValueKey('customer-list-row-${customer.id}'),
            leadingWidth: 40,
            dateWidth: context.l10n.isZh ? 64 : 88,
            trailingWidth: 0,
            marker: AnimatedContainer(
              duration: FlyMotion.duration(context, FlyMotion.fast),
              width: 3,
              height: selected ? 26 : 0,
              decoration: BoxDecoration(
                color: selected ? context.flyColors.accent : Colors.transparent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            leading: deletedView
                ? IconButton(
                    tooltip: context.crmCopy('恢复客户'),
                    onPressed: onRestore,
                    icon: const Icon(Icons.restore, size: 19),
                  )
                : Builder(
                    builder: (anchorContext) => Checkbox(
                      value: followed,
                      onChanged: (_) =>
                          onComplete(flySuccessPosition(anchorContext)),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
            primary: FlyRecordIdentity(
              id: customer.id,
              name: customer.name,
              subtitle: customer.companyName,
            ),
            secondary: Text(
              customer.country.isEmpty ? '—' : customer.country,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            status: Align(
              alignment: Alignment.centerLeft,
              child: FlyStatusChip(
                label: statusLabel,
                color: status == null ? null : Color(status!.colorValue),
              ),
            ),
            date: Text(
              RelativeDateFormatter.lastFollowUp(
                customer.lastFollowUpAt,
                isZh: context.l10n.isZh,
              ),
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall,
            ),
            nextDate: Text(
              customer.nextFollowUpDate == null
                  ? '—'
                  : context.l10n.shortDate(customer.nextFollowUpDate!),
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ),
        ),
      ),
    );
  }
}

class _SortButton extends StatelessWidget {
  const _SortButton({required this.value, required this.onChanged});
  final CustomerSort value;
  final ValueChanged<CustomerSort> onChanged;

  @override
  Widget build(BuildContext context) => PopupMenuButton<CustomerSort>(
    tooltip: context.crmCopy('排序'),
    initialValue: value,
    onSelected: onChanged,
    itemBuilder: (context) => [
      PopupMenuItem(
        value: CustomerSort.todayDefault,
        child: Text(context.crmCopy('智能排序')),
      ),
      PopupMenuItem(
        value: CustomerSort.manual,
        child: Text(context.crmCopy('手动排序')),
      ),

      PopupMenuItem(
        value: CustomerSort.nextFollowUp,
        child: Text(context.crmCopy('下次跟进')),
      ),
      PopupMenuItem(
        value: CustomerSort.lastFollowUp,
        child: Text(context.crmCopy('上次跟进')),
      ),
      PopupMenuItem(
        value: CustomerSort.createdAt,
        child: Text(context.crmCopy('创建时间')),
      ),
      PopupMenuItem(
        value: CustomerSort.name,
        child: Text(context.crmCopy('客户名称')),
      ),
    ],
    child: Padding(
      padding: EdgeInsets.all(8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.swap_vert, size: 18),
          SizedBox(width: 4),
          Text(context.crmCopy('排序'), style: TextStyle(fontSize: 12)),
        ],
      ),
    ),
  );
}

class _EmptyCustomerList extends StatelessWidget {
  const _EmptyCustomerList();
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.people_outline,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 8),
        Text(context.crmCopy('这里还没有客户')),
      ],
    ),
  );
}
