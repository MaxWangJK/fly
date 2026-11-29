import '../../../shared/design_system/adaptive_filter_panel.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/fly_localizations.dart';
import '../../../shared/domain/priority.dart';
import '../domain/customer_lifecycle.dart';
import 'customer_providers.dart';
import 'customer_view_state.dart';

class CustomerFilterBar extends ConsumerWidget {
  const CustomerFilterBar({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(customerUiFiltersProvider);
    if (!filter.active) return const SizedBox.shrink();
    final statuses =
        ref.watch(allCustomerStatusesProvider).valueOrNull ?? const [];
    final labels = <String, String>{
      if (filter.country != null) 'country': filter.country!,
      if (filter.status != null)
        'status': CustomerLifecycle.label(
          filter.status!,
          zh: context.l10n.isZh,
          customName: statuses
              .where((s) => s.id == filter.status)
              .firstOrNull
              ?.name,
        ),
      if (filter.priority != null)
        'priority': context.l10n.t(switch (filter.priority!) {
          PriorityLevel.high => 'priorityHigh',
          PriorityLevel.medium => 'priorityMedium',
          PriorityLevel.low => 'priorityLow',
        }),
      if (filter.dates != 'any')
        'dates': context.l10n.t('filterDate_${filter.dates}'),
    };
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        for (final entry in labels.entries)
          InputChip(
            label: Text(entry.value),
            onDeleted: () =>
                ref.read(customerUiFiltersProvider.notifier).state = filter
                    .without(entry.key),
          ),
      ],
    );
  }
}

Future<void> showCustomerFilters(BuildContext context, WidgetRef ref) async {
  final initial = ref.read(customerUiFiltersProvider);
  var country = initial.country,
      status = initial.status,
      priority = initial.priority?.name ?? '',
      dates = initial.dates;
  final result = await showFlyFilters<CustomerUiFilters>(
    context: context,
    builder: (context) => Consumer(
      builder: (context, dialogRef, _) {
        final customers =
            dialogRef.watch(allCustomersProvider).valueOrNull ?? const [];
        final countries = {
          if (country != null) country!,
          ...customers.map((c) => c.country.trim()).where((c) => c.isNotEmpty),
        }.toList()..sort();
        final statuses =
            dialogRef.watch(allCustomerStatusesProvider).valueOrNull ??
            const [];
        if (status != null && !statuses.any((s) => s.id == status)) {
          status = null;
        }
        return StatefulBuilder(
          builder: (context, setState) => FlyFilterPanel(
            title: Text(context.l10n.t('customerFilters')),
            content: SizedBox(
              width: 380,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      key: const ValueKey('filter-country'),
                      initialValue: country ?? '',
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: context.l10n.t('filterCountry'),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: '',
                          child: Text(context.l10n.t('all')),
                        ),
                        for (final c in countries)
                          DropdownMenuItem(value: c, child: Text(c)),
                      ],
                      onChanged: (v) =>
                          setState(() => country = v == '' ? null : v),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: const ValueKey('filter-status'),
                      initialValue: status ?? '',
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: context.l10n.t('filterStatus'),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: '',
                          child: Text(context.l10n.t('all')),
                        ),
                        for (final s in statuses)
                          DropdownMenuItem(
                            value: s.id,
                            child: Text(
                              CustomerLifecycle.label(
                                s.id,
                                zh: context.l10n.isZh,
                                customName: s.name,
                              ),
                            ),
                          ),
                      ],
                      onChanged: (v) =>
                          setState(() => status = v == '' ? null : v),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: const ValueKey('filter-priority'),
                      initialValue: priority,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: context.l10n.t('filterPriority'),
                      ),
                      items: [
                        DropdownMenuItem(
                          value: '',
                          child: Text(context.l10n.t('all')),
                        ),
                        for (final p in PriorityLevel.values)
                          DropdownMenuItem(
                            value: p.name,
                            child: Text(
                              context.l10n.t(switch (p) {
                                PriorityLevel.high => 'priorityHigh',
                                PriorityLevel.medium => 'priorityMedium',
                                PriorityLevel.low => 'priorityLow',
                              }),
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => priority = v ?? ''),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      key: const ValueKey('filter-dates'),
                      initialValue: dates,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: context.l10n.t('filterFollowUpDate'),
                      ),
                      items: [
                        for (final d in ['any', 'overdue', 'today', 'upcoming'])
                          DropdownMenuItem(
                            value: d,
                            child: Text(context.l10n.t('filterDate_$d')),
                          ),
                      ],
                      onChanged: (v) => setState(() => dates = v ?? 'any'),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.pop(context, const CustomerUiFilters()),
                child: Text(context.l10n.t('resetFilter')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(
                  context,
                  CustomerUiFilters(
                    country: country,
                    status: status,
                    priority: PriorityLevel.values
                        .where((p) => p.name == priority)
                        .firstOrNull,
                    dates: dates,
                  ),
                ),
                child: Text(context.l10n.t('applyFilters')),
              ),
            ],
          ),
        );
      },
    ),
  );
  if (context.mounted && result != null) {
    ref.read(customerUiFiltersProvider.notifier).state = result;
  }
}
