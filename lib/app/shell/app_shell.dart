import '../../shared/design_system/retained_details.dart';
import '../../shared/design_system/record_identity.dart';
import '../../shared/design_system/capsule_navigation.dart';
import '../../features/customers/presentation/customer_view_state.dart';

import 'package:flutter/material.dart';

import '../../config/feature_flags.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/account/presentation/local_profile_avatar.dart';
import '../../features/sync/presentation/mobile_sync_button.dart';
import '../../features/customers/presentation/customer_detail_panel.dart';
import '../../features/customers/presentation/customer_extension_panel.dart';
import '../../features/customers/presentation/customer_providers.dart';
import '../../features/customers/presentation/customer_sidebar.dart';
import '../../features/orders/presentation/order_detail_panel.dart';
import '../../features/orders/presentation/order_providers.dart';
import '../../features/orders/presentation/order_sidebar.dart';
import '../../features/tasks/presentation/task_detail_panel.dart';
import '../../features/tasks/presentation/task_providers.dart';
import '../../features/notes/presentation/note_close_guard.dart';
import '../../features/tasks/presentation/task_sidebar.dart';
import '../../features/tools/presentation/tools_sidebar.dart';
import '../../l10n/fly_localizations.dart';
import '../../shared/design_system/design_tokens.dart';
import '../../shared/design_system/responsive_layout.dart';
import '../../shared/search/global_search_palette.dart';
import '../../shared/search/quick_capture.dart';
import '../../shared/notifications/reminder_coordinator.dart';
import 'primary_navigation_rail.dart';
import '../settings/navigation_settings.dart';
import '../settings/settings_center.dart';
import '../../shared/design_system/adaptive_workspace.dart';
import '../../shared/design_system/workspace_intents.dart';

final _workspacePageStorageProvider = Provider((ref) => PageStorageBucket());

final _moduleLocationsProvider = StateProvider<Map<PrimaryModule, String>>(
  (ref) => {},
);

class AppShell extends ConsumerWidget {
  const AppShell({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final width = MediaQuery.sizeOf(context).width;
    final path = GoRouterState.of(context).uri.path;
    final module = primaryModuleForPath(path);
    final compact = useCompactLayout(context);
    final isMe = path == '/me';
    final location = GoRouterState.of(context).uri.toString();
    if (!isMe && ref.read(_moduleLocationsProvider)[module] != location) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted ||
            GoRouter.of(context).routeInformationProvider.value.uri
                    .toString() !=
                location) {
          return;
        }
        ref.read(_moduleLocationsProvider.notifier).state = {
          ...ref.read(_moduleLocationsProvider),
          module: location,
        };
      });
    }

    final visibility = ref.watch(navigationSettingsProvider).value;
    final visibleModules = PrimaryModule.values
        .where(
          (m) =>
              (m != PrimaryModule.dashboard || visibility.dashboardVisible) &&
              (m != PrimaryModule.tools || visibility.toolsVisible) &&
              (m != PrimaryModule.notes || visibility.knowledgeVisible) &&
              ((m != PrimaryModule.customers && m != PrimaryModule.orders) ||
                  visibility.crmVisible),
        )
        .toList();

    if (!compact && !isMe && width >= FlyBreakpoints.splitPane) {
      return _withGlobalSearch(
        context,
        Scaffold(
          body: Row(
            children: [
              _PrimaryRail(
                module: module,
                onSelected: (value) => _navigateModule(context, ref, value),
              ),
              const VerticalDivider(width: 1),
              ..._expandedWorkspace(
                module,
                child,
                ref,
                width,
                isTaskWide:
                    path == '/tasks/review' ||
                    path == '/tasks/focus' ||
                    path == '/tasks/finance',
              ),
            ],
          ),
        ),
      );
    }

    if (!compact && !isMe && width >= FlyBreakpoints.medium) {
      return _withGlobalSearch(
        context,
        Scaffold(
          body: Row(
            children: [
              _PrimaryRail(
                module: module,
                onSelected: (value) => _navigateModule(context, ref, value),
              ),
              const VerticalDivider(width: 1),
              if (module == PrimaryModule.tasks) ...[
                _secondary(ref, const TaskSidebar()),
                const VerticalDivider(width: 1),
              ] else if (module == PrimaryModule.customers) ...[
                _secondary(ref, const CustomerSidebar()),
                const VerticalDivider(width: 1),
              ] else if (module == PrimaryModule.orders) ...[
                _secondary(ref, const OrderSidebar()),
                const VerticalDivider(width: 1),
              ] else if (module == PrimaryModule.tools) ...[
                _secondary(ref, const ToolsSidebar()),
                const VerticalDivider(width: 1),
              ],
              Expanded(child: child),
            ],
          ),
        ),
      );
    }

    return _withGlobalSearch(
      context,
      Scaffold(
        appBar: isPhoneLayout(context)
            ? null
            : AppBar(
                leading: const Center(child: LocalProfileAvatar()),
                title: const Text('Fly'),
                actions: [
                  IconButton(
                    key: const ValueKey('primary-settings'),
                    icon: const Icon(Icons.settings_outlined),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => const SettingsCenter(),
                    ),
                  ),
                ],
              ),
        body: isPhoneLayout(context)
            ? SafeArea(
                child: Column(
                  children: [
                    const Row(
                      children: [
                        Padding(
                          padding: EdgeInsets.only(left: 12),
                          child: LocalProfileAvatar(hideWhenEmpty: true),
                        ),
                        Spacer(),
                        Flexible(child: MobileSyncButton()),
                      ],
                    ),
                    Expanded(child: child),
                  ],
                ),
              )
            : child,
        bottomNavigationBar: _compactNavigation(
          context,
          ref,
          module,
          visibleModules,
          isMe: isMe,
        ),
      ),
    );
  }

  Widget _compactNavigation(
    BuildContext context,
    WidgetRef ref,
    PrimaryModule selected,
    List<PrimaryModule> visible, {
    bool isMe = false,
  }) {
    final main = [
      PrimaryModule.customers,
      PrimaryModule.orders,
      PrimaryModule.tasks,
      PrimaryModule.files,
    ].where(visible.contains).toList();
    final current =
        selected == PrimaryModule.calendar || selected == PrimaryModule.matrix
        ? PrimaryModule.tasks
        : selected;
    return FlyCapsuleNavigation(
      key: const ValueKey('compact-navigation'),
      selectedIndex: !isMe && main.contains(current)
          ? main.indexOf(current)
          : main.length,
      onSelected: (index) {
        if (index < main.length) {
          _navigateModule(context, ref, main[index]);
        } else {
          context.go('/me');
        }
      },
      icons: [for (final m in main) _moduleIcon(m), Icons.person_outline],
      labels: [
        for (final m in main) _moduleLabel(context, m),
        context.l10n.isZh ? '我的' : 'Me',
      ],
    );
  }

  IconData _moduleIcon(PrimaryModule module) => switch (module) {
    PrimaryModule.dashboard => Icons.home_outlined,
    PrimaryModule.customers => Icons.people_outline,
    PrimaryModule.orders => Icons.receipt_long_outlined,
    PrimaryModule.tasks => Icons.check_box_outlined,
    PrimaryModule.files => Icons.folder_outlined,
    PrimaryModule.notes => Icons.menu_book_outlined,
    PrimaryModule.tools => Icons.handyman_outlined,
    PrimaryModule.calendar => Icons.calendar_month_outlined,
    PrimaryModule.matrix => Icons.grid_view_outlined,
  };
  String _moduleLabel(BuildContext context, PrimaryModule module) =>
      context.l10n.t(switch (module) {
        PrimaryModule.dashboard => 'navHome',
        PrimaryModule.customers => 'navCustomers',
        PrimaryModule.orders => 'navOrders',
        PrimaryModule.tasks => 'tasks',
        PrimaryModule.files => 'navFiles',
        PrimaryModule.notes => 'navNotes',
        PrimaryModule.tools => 'tools',
        PrimaryModule.calendar => 'calendar',
        PrimaryModule.matrix => 'matrix',
      });

  void refSearch(BuildContext context) {
    final container = ProviderScope.containerOf(context, listen: false);
    container.read(workspaceSearchRequestProvider.notifier).state++;
  }

  Widget _withGlobalSearch(BuildContext context, Widget child) =>
      CallbackShortcuts(
        bindings: {
          if (!isPhoneLayout(context))
            const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
                showGlobalSearchPalette(context),
          if (!isPhoneLayout(context)) ...{
            const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
                showGlobalSearchPalette(context),
            const SingleActivator(LogicalKeyboardKey.keyN, control: true): () =>
                showQuickCapture(context),
            const SingleActivator(LogicalKeyboardKey.keyN, meta: true): () =>
                showQuickCapture(context),
            const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
                refSearch(context),
            const SingleActivator(LogicalKeyboardKey.keyF, meta: true): () =>
                refSearch(context),
          },
        },
        child: NoteCloseGuard(
          child: Focus(
            autofocus: true,
            child: ReminderCoordinator(
              child: PageStorage(
                bucket: ProviderScope.containerOf(
                  context,
                  listen: false,
                ).read(_workspacePageStorageProvider),
                child: child,
              ),
            ),
          ),
        ),
      );

  List<Widget> _expandedWorkspace(
    PrimaryModule module,
    Widget child,
    WidgetRef ref,
    double width, {
    required bool isTaskWide,
  }) => switch (module) {
    PrimaryModule.dashboard => [Expanded(child: child)],
    PrimaryModule.tasks => [
      _secondary(ref, const TaskSidebar()),
      const VerticalDivider(width: 1),
      if (isTaskWide)
        Expanded(child: child)
      else
        Expanded(
          child: FlyAdaptiveWorkspace(
            module: 'tasks',
            recordId: ref.watch(selectedTaskIdProvider),
            minListWidth: 400,
            list: child,
            detail: _taskDetail(ref),
          ),
        ),
    ],
    PrimaryModule.customers => _customerWorkspace(child, ref, width),
    PrimaryModule.orders => _orderWorkspace(child, ref, width),
    PrimaryModule.tools => [
      _secondary(ref, const ToolsSidebar()),
      const VerticalDivider(width: 1),
      Expanded(child: child),
    ],
    PrimaryModule.calendar ||
    PrimaryModule.matrix ||
    PrimaryModule.files ||
    PrimaryModule.notes => [Expanded(child: child)],
  };

  List<Widget> _customerWorkspace(
    Widget child,
    WidgetRef ref,
    double windowWidth,
  ) {
    if (ref.watch(customerBoardViewProvider)) {
      return [_secondary(ref, const CustomerSidebar()), Expanded(child: child)];
    }
    final id = ref.watch(selectedCustomerIdProvider);
    final extension = ref.watch(customerDetailExtensionProvider);
    return [
      _secondary(ref, const CustomerSidebar()),
      Expanded(
        child: FlyAdaptiveWorkspace(
          module: 'customers',
          recordId: id,
          list: child,
          detail: FlyDetailNavigation(
            visible: id != null,
            labels: [
              ref.context.l10n.isZh ? '概览' : 'Overview',
              ref.context.l10n.t('notes'),
              ref.context.l10n.isZh ? '跟进记录' : 'Follow-ups',
            ],
            selected: [
              DetailExtensionType.none,
              DetailExtensionType.notes,
              DetailExtensionType.followUps,
            ].indexOf(extension).clamp(0, 3),
            onSelected: (index) =>
                ref.read(customerDetailExtensionProvider.notifier).state = [
                  DetailExtensionType.none,
                  DetailExtensionType.notes,
                  DetailExtensionType.followUps,
                ][index],
            child: FlyRetainedDetails(
              identity: id,
              active: extension.name,
              overview: _customerDetail(ref),
              panes: {
                if (id != null)
                  for (final type in [
                    DetailExtensionType.notes,
                    DetailExtensionType.followUps,
                  ])
                    type.name: Material(
                      child: CustomerExtensionPanel(
                        customerId: id,
                        type: type,
                        onClose: () =>
                            ref
                                .read(customerDetailExtensionProvider.notifier)
                                .state = DetailExtensionType
                                .none,
                      ),
                    ),
              },
            ),
          ),
        ),
      ),
    ];
  }

  List<Widget> _orderWorkspace(
    Widget child,
    WidgetRef ref,
    double windowWidth,
  ) {
    final id = ref.watch(selectedOrderIdProvider);
    final extension = ref.watch(orderExtensionProvider);
    return [
      _secondary(ref, const OrderSidebar()),
      Expanded(
        child: FlyAdaptiveWorkspace(
          module: 'orders',
          wideDetail: extension == OrderExtensionType.financial,
          recordId: id,
          list: child,
          detail: FlyDetailNavigation(
            visible: id != null,
            labels: [
              ref.context.l10n.isZh ? '概览' : 'Overview',
              ref.context.l10n.isZh ? '财务' : 'Finance',
              ref.context.l10n.isZh ? '明细' : 'Items',
              ref.context.l10n.t('notes'),
            ],
            selected: [
              OrderExtensionType.none,
              OrderExtensionType.financial,
              OrderExtensionType.orderDetails,
              OrderExtensionType.notes,
            ].indexOf(extension).clamp(0, 3),
            onSelected: (index) =>
                ref.read(orderExtensionProvider.notifier).state = [
                  OrderExtensionType.none,
                  OrderExtensionType.financial,
                  OrderExtensionType.orderDetails,
                  OrderExtensionType.notes,
                ][index],
            child: FlyRetainedDetails(
              identity: id,
              active: extension.name,
              overview: _orderDetail(ref),
              panes: {
                if (id != null)
                  for (final type in [
                    OrderExtensionType.financial,
                    OrderExtensionType.orderDetails,
                    OrderExtensionType.notes,
                  ])
                    type.name: Material(
                      child: OrderExtensionPanel(
                        orderId: id,
                        type: type,
                        onClose: () =>
                            ref.read(orderExtensionProvider.notifier).state =
                                OrderExtensionType.none,
                      ),
                    ),
              },
            ),
          ),
        ),
      ),
    ];
  }

  Widget _secondary(WidgetRef ref, Widget child) {
    final width = MediaQuery.sizeOf(ref.context).width;
    final sidebar = width >= 1440
        ? 196.0
        : width >= 1200
        ? 184.0
        : 164.0;
    return SizedBox(
      width: sidebar,
      child: Offstage(
        offstage: false,
        child: SizedBox(width: sidebar, child: child),
      ),
    );
  }

  Widget _taskDetail(WidgetRef ref) {
    final id = ref.watch(selectedTaskIdProvider);
    return id == null
        ? const _DetailPlaceholder()
        : TaskDetailPanel(taskId: id);
  }

  Widget _customerDetail(WidgetRef ref) {
    final id = ref.watch(selectedCustomerIdProvider);
    return id == null
        ? const _DetailPlaceholder(
            title: 'selectCustomer',
            hint: 'selectCustomerHint',
          )
        : CustomerDetailPanel(customerId: id);
  }

  Widget _orderDetail(WidgetRef ref) {
    final id = ref.watch(selectedOrderIdProvider);
    return id == null
        ? const _DetailPlaceholder(
            title: 'selectOrder',
            hint: 'selectOrderHint',
          )
        : OrderDetailPanel(orderId: id);
  }

  static void _navigateModule(
    BuildContext context,
    WidgetRef ref,
    PrimaryModule module,
  ) {
    final current = GoRouterState.of(context).uri.toString();
    final locations = ref.read(_moduleLocationsProvider);
    final currentModule = primaryModuleForPath(Uri.parse(current).path);
    if (Uri.parse(current).path != '/me') {
      ref.read(_moduleLocationsProvider.notifier).state = {
        ...locations,
        currentModule: current,
      };
    }
    final remembered = locations[module];
    if (remembered != null) {
      context.go(remembered);
      return;
    }
    context.go(switch (module) {
      PrimaryModule.customers =>
        useCompactLayout(context) ? '/customers/all' : '/customers/today',
      PrimaryModule.dashboard => '/dashboard',
      PrimaryModule.orders => '/orders/all',
      PrimaryModule.tasks => '/tasks/today',
      PrimaryModule.calendar => '/calendar',
      PrimaryModule.matrix => '/matrix',
      PrimaryModule.files => '/files',
      PrimaryModule.notes => enableKnowledgeHub ? '/knowledge' : '/notes',
      PrimaryModule.tools => '/tools/container-loading',
    });
  }
}

class _PrimaryRail extends StatelessWidget {
  const _PrimaryRail({required this.module, required this.onSelected});
  final PrimaryModule module;
  final ValueChanged<PrimaryModule> onSelected;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: FlyMetrics.primaryRailWidth,
    child: PrimaryNavigationRail(
      selectedModule: module,
      onSelected: onSelected,
    ),
  );
}

class _DetailPlaceholder extends StatelessWidget {
  const _DetailPlaceholder({this.title, this.hint});
  final String? title;
  final String? hint;
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: Theme.of(context).colorScheme.surface,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 260),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.arrow_back_rounded, size: 26),
            const SizedBox(height: FlySpacing.sm),
            Text(
              context.l10n.t(title ?? 'noTask'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: FlySpacing.xs),
            Text(
              context.l10n.t(hint ?? 'noTaskHint'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    ),
  );
}
