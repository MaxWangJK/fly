import 'package:flutter/material.dart';

import '../../../l10n/fly_localizations.dart';
import '../../../shared/design_system/fly_color_scheme.dart';
import '../domain/order_lifecycle.dart';

/// Current lifecycle only; it does not infer a payment or transition history.
class OrderStageStrip extends StatelessWidget {
  const OrderStageStrip({required this.statusId, this.onChanged, super.key});
  final String? statusId;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Wrap(
      spacing: 6,
      runSpacing: 8,
      children: [
        for (final stage in OrderLifecycle.stages)
          Semantics(
            selected: stage.$1 == statusId,
            button: onChanged != null,
            onTap: onChanged == null ? null : () => onChanged!(stage.$1),
            child: Tooltip(
              message: context.l10n.isZh
                  ? '双击修改订单状态'
                  : 'Double-click to change status',
              child: InkWell(
                onDoubleTap: onChanged == null
                    ? null
                    : () => onChanged!(stage.$1),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: stage.$1 == statusId
                        ? context.flyColors.primary
                        : context.flyColors.surfaceSubtle,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    context.l10n.isZh ? stage.$2 : stage.$3,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: stage.$1 == statusId
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: stage.$1 == statusId
                          ? Theme.of(context).colorScheme.onPrimary
                          : context.flyColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
