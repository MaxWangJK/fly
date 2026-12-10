import 'package:flutter/material.dart';

import '../../../l10n/fly_localizations.dart';
import '../../../shared/design_system/fly_color_scheme.dart';
import '../domain/order_lifecycle.dart';
import '../../../shared/design_system/responsive_layout.dart';

/// Current lifecycle only; it does not infer a payment or transition history.
class OrderStageStrip extends StatelessWidget {
  const OrderStageStrip({required this.statusId, this.onChanged, super.key});
  final String? statusId;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) {
    final colors = context.flyColors;
    final zh = context.l10n.isZh;
    final stages = OrderLifecycle.stages.take(5).toList();
    final current = stages.indexWhere(
      (stage) => stage.$1 == OrderLifecycle.normalize(statusId),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var index = 0; index < stages.length; index++)
              Expanded(
                child: Semantics(
                  selected: index == current,
                  button: onChanged != null,
                  onTap: onChanged == null
                      ? null
                      : () => onChanged!(stages[index].$1),
                  child: InkWell(
                    onTap: onChanged == null || !isPhoneLayout(context)
                        ? null
                        : () => onChanged!(stages[index].$1),
                    onDoubleTap: onChanged == null || isPhoneLayout(context)
                        ? null
                        : () => onChanged!(stages[index].$1),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 2,
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 25,
                            height: 25,
                            decoration: BoxDecoration(
                              color: index == current
                                  ? colors.primary
                                  : colors.surfaceMuted,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: index < current
                                ? Icon(
                                    Icons.check,
                                    size: 15,
                                    color: colors.primary,
                                  )
                                : Text(
                                    '${index + 1}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: index == current
                                          ? Theme.of(context)
                                                .colorScheme
                                                .onPrimary
                                          : colors.textSecondary,
                                    ),
                                  ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            zh ? stages[index].$2 : stages[index].$3,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: index == current
                                  ? colors.primary
                                  : colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        if (current == -1)
          Text(
            OrderLifecycle.label(statusId, zh: zh),
            style: TextStyle(color: colors.textSecondary),
          ),
        if (current != -1 && onChanged != null)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: PopupMenuButton<String>(
              tooltip: zh ? '订单状态操作' : 'Order status actions',
              onSelected: onChanged,
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'order-cancelled',
                  child: Text(zh ? '已取消' : 'Cancelled'),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
