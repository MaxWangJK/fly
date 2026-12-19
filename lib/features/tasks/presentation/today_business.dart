import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/shell/mobile_details.dart';
import '../../../l10n/fly_localizations.dart';
import '../../customers/presentation/customer_providers.dart';
import 'task_providers.dart';

typedef PendingOrder = ({String id, String number, int missing, bool urgent});

final pendingOrdersProvider = StreamProvider.autoDispose<List<PendingOrder>>((
  ref,
) {
  final db = ref.watch(databaseProvider);
  return db
      .customSelect(
        '''
    SELECT o.id, o.order_number, o.urgency, COUNT(i.id) AS missing
    FROM orders o LEFT JOIN order_production_items i
      ON i.order_id = o.id AND i.deleted_at IS NULL AND i.factory_order_status = 'notPlaced'
    WHERE o.deleted_at IS NULL AND COALESCE(o.status_id,'') NOT IN ('order-completed','order-cancelled')
    GROUP BY o.id HAVING o.urgency = 1 OR COUNT(i.id) > 0
    ORDER BY o.urgency DESC, missing DESC, o.order_number, o.id
  ''',
        readsFrom: {db.orders, db.orderProductionItems},
      )
      .watch()
      .map(
        (rows) => [
          for (final row in rows)
            (
              id: row.read<String>('id'),
              number: row.read<String>('order_number'),
              urgent: row.read<int>('urgency') == 1,
              missing: row.read<int>('missing'),
            ),
        ],
      );
});

class TodayBusiness extends ConsumerWidget {
  const TodayBusiness({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final zh = context.l10n.isZh;
    final day = ref.watch(localTodayProvider);
    final tomorrow = DateTime(day.year, day.month, day.day + 1);
    final contacts = ref.watch(allCustomersProvider);
    final orders = ref.watch(pendingOrdersProvider);
    final due =
        contacts.valueOrNull
            ?.where(
              (c) =>
                  c.deletedAt == null &&
                  !c.followedUpToday(day) &&
                  (c.nextFollowUpDate?.isBefore(tomorrow) ?? false),
            )
            .toList()
          ?..sort((a, b) => a.nextFollowUpDate!.compareTo(b.nextFollowUpDate!));
    Widget group(
      String label,
      int count,
      PopupMenuEntry<VoidCallback> Function(BuildContext, int) builder,
    ) => Flexible(
      child: PopupMenuButton<VoidCallback>(
        tooltip: label,
        position: PopupMenuPosition.under,
        constraints: const BoxConstraints(
          maxWidth: 320,
          maxHeight: 300,
          minWidth: 240,
        ),
        onSelected: (open) {
          if (context.mounted) open();
        },
        itemBuilder: (ctx) => List.generate(count, (i) => builder(ctx, i)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.expand_more,
                size: 17,
                color: Theme.of(context).colorScheme.primary,
              ),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              Text(
                '  $count',
                style: Theme.of(context).textTheme.labelLarge
                    ?.copyWith(color: Theme.of(context).colorScheme.primary),
              ),
            ],
          ),
        ),
      ),
    );
    PopupMenuEntry<VoidCallback> item(
      String name,
      String detail,
      VoidCallback open,
    ) => PopupMenuItem<VoidCallback>(
      value: open,
      child: Row(
        children: [
          Expanded(
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
    if (!contacts.hasError &&
        !orders.hasError &&
        (due?.isEmpty ?? true) &&
        (orders.valueOrNull?.isEmpty ?? true)) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      height: 40,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (contacts.hasError || orders.hasError)
            Tooltip(
              message: zh ? '部分提醒加载失败' : 'Some reminders could not load',
              child: const Icon(Icons.info_outline, size: 18),
            ),
          if (due != null && due.isNotEmpty)
            group(zh ? '待跟进客户' : 'Follow up', due.length, (_, i) {
              final c = due[i];
              final overdue = c.nextFollowUpDate!.isBefore(
                DateTime(day.year, day.month, day.day),
              );
              return item(
                c.name,
                overdue ? (zh ? '逾期' : 'Overdue') : (zh ? '今天联系' : 'Due today'),
                () => showCustomerDetailSheet(context, c.id),
              );
            }),
          if (orders.valueOrNull case final list? when list.isNotEmpty)
            group(zh ? '订单待处理' : 'Orders to check', list.length, (_, i) {
              final o = list[i];
              return item(
                o.number,
                [
                  if (o.urgent) zh ? '紧急' : 'Urgent',
                  if (o.missing > 0)
                    zh ? '${o.missing} 项未下单' : '${o.missing} not placed',
                ].join(' · '),
                () => showOrderDetailSheet(context, o.id),
              );
            }),
        ],
      ),
    );
  }
}
