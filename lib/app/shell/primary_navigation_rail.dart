import '../../shared/design_system/reorderable_navigation.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../l10n/fly_localizations.dart';
import '../../shared/design_system/design_tokens.dart';
import '../../shared/design_system/fly_color_scheme.dart';
import '../settings/navigation_settings.dart';
import '../settings/settings_center.dart';

enum PrimaryModule {
  dashboard,
  customers,
  orders,
  tasks,
  calendar,
  matrix,
  files,
  notes,
  tools,
}

PrimaryModule primaryModuleForPath(String path) {
  if (path.startsWith('/dashboard')) return PrimaryModule.dashboard;
  if (path.startsWith('/customers')) return PrimaryModule.customers;
  if (path.startsWith('/orders')) return PrimaryModule.orders;
  if (path.startsWith('/calendar')) return PrimaryModule.calendar;
  if (path.startsWith('/matrix')) return PrimaryModule.matrix;
  if (path.startsWith('/files')) return PrimaryModule.files;
  if (path.startsWith('/notes') || path.startsWith('/knowledge')) {
    return PrimaryModule.notes;
  }
  if (path.startsWith('/tools')) return PrimaryModule.tools;
  return PrimaryModule.tasks;
}

class PrimaryNavigationRail extends ConsumerWidget {
  const PrimaryNavigationRail({
    required this.selectedModule,
    required this.onSelected,
    super.key,
  });

  final PrimaryModule selectedModule;
  final ValueChanged<PrimaryModule> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(navigationSettingsProvider).value;
    final entries = <(String, Widget)>[
      for (final module in PrimaryModule.values)
        if ((module != PrimaryModule.dashboard || settings.dashboardVisible) &&
            (module != PrimaryModule.notes || settings.knowledgeVisible) &&
            module != PrimaryModule.tools &&
            ((module != PrimaryModule.customers &&
                    module != PrimaryModule.orders) ||
                settings.crmVisible))
          (
            module.name,
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: NavigationRailItem(
                module: module,
                icon: _icons[module]!,
                selectedIcon: _icons[module]!,
                tooltip: context.l10n.t(_labels[module]!),
                selected: selectedModule == module,
                onTap: () => onSelected(module),
              ),
            ),
          ),
    ];
    return Material(
      key: const ValueKey('primary-navigation-rail'),
      color: context.flyColors.navigationSurface,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: FlySpacing.sm),
          child: Column(
            children: [
              const FlyBrandMark(),
              const SizedBox(height: FlySpacing.sm),
              Expanded(
                child: SingleChildScrollView(
                  child: FlyNavigationGroup(group: 'primary', items: entries),
                ),
              ),
              const SizedBox(width: 28, child: Divider()),
              if (settings.toolsVisible)
                NavigationRailItem(
                  module: PrimaryModule.tools,
                  icon: _icons[PrimaryModule.tools]!,
                  selectedIcon: _icons[PrimaryModule.tools]!,
                  tooltip: context.l10n.t(_labels[PrimaryModule.tools]!),
                  selected: selectedModule == PrimaryModule.tools,
                  onTap: () => onSelected(PrimaryModule.tools),
                ),
              _SettingsMenu(ref: ref),
            ],
          ),
        ),
      ),
    );
  }

  static const _icons = {
    PrimaryModule.dashboard: Icons.home_outlined,
    PrimaryModule.customers: Icons.people_outline,
    PrimaryModule.orders: Icons.receipt_long_outlined,
    PrimaryModule.tasks: Icons.check_box_outlined,
    PrimaryModule.calendar: Icons.calendar_month_outlined,
    PrimaryModule.matrix: Icons.grid_view_outlined,
    PrimaryModule.files: Icons.folder_outlined,
    PrimaryModule.notes: Icons.menu_book_outlined,
    PrimaryModule.tools: Icons.handyman_outlined,
  };
  static const _labels = {
    PrimaryModule.dashboard: 'workspaceToday',
    PrimaryModule.customers: 'navCustomers',
    PrimaryModule.orders: 'navOrders',
    PrimaryModule.tasks: 'tasks',
    PrimaryModule.calendar: 'calendar',
    PrimaryModule.matrix: 'matrix',
    PrimaryModule.files: 'navFiles',
    PrimaryModule.notes: 'navNotes',
    PrimaryModule.tools: 'tools',
  };
}

class NavigationRailItem extends StatefulWidget {
  const NavigationRailItem({
    required this.module,
    required this.icon,
    required this.selectedIcon,
    required this.tooltip,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final PrimaryModule module;
  final IconData icon;
  final IconData selectedIcon;
  final String tooltip;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<NavigationRailItem> createState() => _NavigationRailItemState();
}

class _NavigationRailItemState extends State<NavigationRailItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final hover = Colors.white.withValues(alpha: .1);
    final selected = context.flyColors.jade;
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Semantics(
          button: true,
          selected: widget.selected,
          label: widget.tooltip,
          child: InkWell(
            key: ValueKey('primary-${widget.module.name}'),
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(FlyRadius.md),
            child: AnimatedContainer(
              duration: FlyMotion.duration(context, FlyMotion.fast),
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: widget.selected
                    ? selected
                    : (_hovered ? hover : Colors.transparent),
                borderRadius: BorderRadius.circular(FlyRadius.md),
              ),
              child: Icon(
                widget.selected ? widget.selectedIcon : widget.icon,
                size: FlyMetrics.iconLg,
                color: widget.selected
                    ? context.flyColors.onJade
                    : context.flyColors.navigationText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsMenu extends StatelessWidget {
  const _SettingsMenu({required this.ref});
  final WidgetRef ref;
  @override
  Widget build(BuildContext context) => IconButton(
    key: const ValueKey('primary-settings'),
    tooltip: context.l10n.t('settings'),
    onPressed: () => showDialog<void>(
      context: context,
      builder: (_) => const SettingsCenter(),
    ),
    icon: Icon(
      Icons.settings_outlined,
      size: FlyMetrics.iconLg,
      color: context.flyColors.navigationText,
    ),
  );
}

class FlyBrandMark extends StatelessWidget {
  const FlyBrandMark({super.key});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(9),
    child: ColoredBox(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Image.asset(
          'assets/fly_logo.png',
          width: 26,
          height: 26,
          semanticLabel: 'Fly',
        ),
      ),
    ),
  );
}
