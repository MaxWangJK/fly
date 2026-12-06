import 'package:flutter/material.dart';

import 'design_tokens.dart';
import 'fly_color_scheme.dart';

class FlySidebarDestination extends StatelessWidget {
  const FlySidebarDestination({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    super.key,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Semantics(
      selected: selected,
      child: Material(
        color: selected ? context.flyColors.selected : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(6, 10, 10, 10),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: FlyMotion.duration(context, FlyMotion.fast),
                    width: 3,
                    height: 16,
                    decoration: BoxDecoration(
                      color: selected
                          ? context.flyColors.primary
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Icon(
                    icon,
                    size: 18,
                    color: selected
                        ? context.flyColors.primary
                        : context.flyColors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
