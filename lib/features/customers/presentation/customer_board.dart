import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/shell/mobile_details.dart';
import '../../../l10n/fly_localizations.dart';
import '../../../l10n/service_error_copy.dart';
import '../../../shared/design_system/fly_color_scheme.dart';
import '../../../shared/design_system/workspace_components.dart';
import '../domain/customer.dart';
import '../domain/customer_lifecycle.dart';
import 'customer_providers.dart';

/// Columns project existing CRM statuses. Saves use the original repository;
/// there is deliberately no optimistic second copy of the customer state.
class CustomerBoard extends ConsumerStatefulWidget {
  const CustomerBoard({
    required this.customers,
    required this.statuses,
    super.key,
  });
  final List<Customer> customers;
  final List<CustomerStatus> statuses;
  @override
  ConsumerState<CustomerBoard> createState() => _CustomerBoardState();
}

class _CustomerBoardState extends ConsumerState<CustomerBoard> {
  final _saving = <String>{};
  Future<void> _move(Customer customer, String status) async {
    if (_saving.contains(customer.id) || customer.statusId == status) return;
    setState(() => _saving.add(customer.id));
    try {
      // Reload the current object before invoking its version-aware save.
      final current = await ref
          .read(customerRepositoryProvider)
          .watchCustomer(customer.id)
          .first;
      if (current == null || current.deletedAt != null) return;
      await ref
          .read(customerRepositoryProvider)
          .saveCustomer(current.copyWith(statusId: status));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.flyError(error))));
      }
    } finally {
      if (mounted) setState(() => _saving.remove(customer.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final statuses = widget.statuses
        .where((s) => s.isActive && !CustomerLifecycle.legacyIds.contains(s.id))
        .toList();
    final known = statuses.map((s) => s.id).toSet();
    final columns = <(String?, String)>[
      for (final status in statuses)
        (
          status.id,
          CustomerLifecycle.label(
            status.id,
            zh: context.l10n.isZh,
            customName: status.name,
          ),
        ),
      if (widget.customers.any((c) => !known.contains(c.statusId)))
        (null, context.l10n.t('unassignedStatus')),
    ];
    return ListView.separated(
      key: const PageStorageKey('customer-board'),
      scrollDirection: Axis.horizontal,
      itemCount: columns.length,
      separatorBuilder: (_, _) => const SizedBox(width: 12),
      itemBuilder: (context, index) {
        final column = columns[index];
        final customers = widget.customers
            .where(
              (c) => column.$1 == null
                  ? !known.contains(c.statusId)
                  : c.statusId == column.$1,
            )
            .toList();
        return DragTarget<Customer>(
          key: ValueKey('customer-column-${column.$1}'),
          onWillAcceptWithDetails: (d) =>
              column.$1 != null &&
              d.data.statusId != column.$1 &&
              !_saving.contains(d.data.id),
          onAcceptWithDetails: (d) => _move(d.data, column.$1!),
          builder: (context, hovering, _) => Container(
            width: 260,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: hovering.isNotEmpty
                  ? context.flyColors.selected
                  : context.flyColors.surfaceSubtle,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text(
                    '${column.$2} · ${customers.length}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    key: PageStorageKey('customer-column-scroll-${column.$1}'),
                    itemCount: customers.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, i) {
                      final customer = customers[i];
                      Widget card = Material(
                        color: context.flyColors.surface,
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          onTap: () =>
                              showCustomerDetailSheet(context, customer.id),
                          borderRadius: BorderRadius.circular(8),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  customer.name,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                if (customer.country.isNotEmpty)
                                  Text(
                                    customer.country,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                if (customer.nextFollowUpDate != null)
                                  Text(
                                    context.l10n.shortDate(
                                      customer.nextFollowUpDate!,
                                    ),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: FlyStatusChip(
                                        label: context.l10n.t(
                                          'priority${customer.priority.name[0].toUpperCase()}${customer.priority.name.substring(1)}',
                                        ),
                                      ),
                                    ),
                                    if (_saving.contains(customer.id))
                                      const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    else
                                      PopupMenuButton<String>(
                                        tooltip: context.l10n.t(
                                          'updateCustomerStatus',
                                        ),
                                        onSelected: (status) =>
                                            _move(customer, status),
                                        itemBuilder: (_) => [
                                          for (final s in statuses)
                                            PopupMenuItem(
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
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                      if (!_saving.contains(customer.id)) {
                        card = Draggable<Customer>(
                          data: customer,
                          feedback: Material(
                            elevation: 4,
                            borderRadius: BorderRadius.circular(8),
                            child: SizedBox(
                              width: 240,
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(customer.name),
                              ),
                            ),
                          ),
                          childWhenDragging: Opacity(opacity: .4, child: card),
                          child: card,
                        );
                      }
                      return KeyedSubtree(
                        key: ValueKey('customer-board-${customer.id}'),
                        child: card,
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
