import 'package:flutter/material.dart';

import '../domain/priority.dart';
import '../../l10n/fly_localizations.dart';
import 'fly_color_scheme.dart';
import 'design_tokens.dart';

abstract final class PriorityColorTokens {
  static const highSoft = Color(0xFFFFF7F6);
  static const highSelected = Color(0xFFFFEFED);
  static const highAccent = Color(0xFFB65358);
  static const mediumSoft = Color(0xFFFFFBF3);
  static const mediumSelected = Color(0xFFFFF5E1);
  static const mediumAccent = Color(0xFFA87324);

  static Color accent(PriorityLevel priority) => switch (priority) {
    PriorityLevel.high => highAccent,
    PriorityLevel.medium => mediumAccent,
    PriorityLevel.low => FlyColors.inkMutedLight,
  };

  static Color optionBackground(PriorityLevel priority) => switch (priority) {
    PriorityLevel.high => highSelected,
    PriorityLevel.medium => mediumSelected,
    PriorityLevel.low => FlyColors.selectedLight,
  };

  static Color rowBackground(
    BuildContext context,
    PriorityLevel priority, {
    required bool selected,
  }) {
    // Priority is identified by the label/marker, not a full colored row.
    return selected ? context.flyColors.selected : Colors.transparent;
  }
}

class PrioritySelector extends StatelessWidget {
  const PrioritySelector({
    required this.value,
    required this.onChanged,
    this.compact = false,
    super.key,
  });

  final PriorityLevel value;
  final ValueChanged<PriorityLevel> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final minimum =
          (compact ? 88.0 : 104.0) * MediaQuery.textScalerOf(context).scale(1);
      final options = [
        for (final priority in const [
          PriorityLevel.high,
          PriorityLevel.medium,
          PriorityLevel.low,
        ])
          Padding(
            padding: const EdgeInsets.only(right: 5),
            child: _PriorityOption(
              priority: priority,
              selected: priority == value,
              compact: compact,
              onTap: () => onChanged(priority),
            ),
          ),
      ];
      if (box.maxWidth < minimum * 3) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final option in options)
                SizedBox(width: minimum, child: option),
            ],
          ),
        );
      }
      return Row(
        children: [for (final option in options) Expanded(child: option)],
      );
    },
  );
}

class _PriorityOption extends StatelessWidget {
  const _PriorityOption({
    required this.priority,
    required this.selected,
    required this.compact,
    required this.onTap,
  });

  final PriorityLevel priority;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.flyColors;
    final accent = switch (priority) {
      PriorityLevel.high => colors.warning,
      PriorityLevel.medium => colors.information,
      PriorityLevel.low => colors.accent,
    };
    return Material(
      color: selected ? colors.selected : Colors.transparent,
      borderRadius: BorderRadius.circular(FlyRadius.sm),
      child: InkWell(
        key: ValueKey('priority-${priority.name}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(FlyRadius.sm),
        child: Container(
          constraints: BoxConstraints(minHeight: compact ? 36 : 48),
          padding: const EdgeInsets.symmetric(vertical: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(FlyRadius.sm),
            border: Border.all(
              color: selected
                  ? accent.withValues(alpha: .45)
                  : Theme.of(context).dividerColor,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                selected
                    ? Icons.check_box_rounded
                    : Icons.check_box_outline_blank_rounded,
                size: compact ? 14 : 15,
                color: selected ? accent : null,
              ),
              const SizedBox(width: 4),
              Text(
                context.l10n.t(switch (priority) {
                  PriorityLevel.high => 'priorityHigh',
                  PriorityLevel.medium => 'priorityMedium',
                  PriorityLevel.low => 'priorityLow',
                }),
                style: TextStyle(
                  fontSize: compact ? 12 : 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? accent : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
