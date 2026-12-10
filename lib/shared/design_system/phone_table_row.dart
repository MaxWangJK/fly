import 'package:flutter/material.dart';

import 'fly_color_scheme.dart';

/// Header and data rows share column proportions on narrow screens.
class PhoneTableRow extends StatelessWidget {
  const PhoneTableRow({
    required this.values,
    this.header = false,
    this.statusColor,
    this.lastColor,
    this.action,
    this.hasAction = false,
    super.key,
  });

  final List<String> values;
  final bool header;
  final Color? statusColor, lastColor;
  final Widget? action;
  final bool hasAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.flyColors;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: header ? 36 : 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          children: [
            for (var index = 0; index < values.length; index++)
              Expanded(
                flex: index == 0 ? 3 : (index == 1 ? 2 : 3),
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(end: 4),
                  child: Text(
                    values[index],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: header
                          ? colors.textSecondary
                          : index == 2
                          ? statusColor ?? colors.textSecondary
                          : index == 3
                          ? lastColor ?? colors.textSecondary
                          : colors.textPrimary,
                      fontSize: header ? 12 : 13,
                      fontWeight: header || index == 0
                          ? FontWeight.w600
                          : FontWeight.w400,
                    ),
                  ),
                ),
              ),
            if (hasAction) SizedBox(width: 48, child: action),
          ],
        ),
      ),
    );
  }
}
