import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import 'design_tokens.dart';
import 'fly_color_scheme.dart';

class FlyCapsuleNavigation extends StatelessWidget {
  const FlyCapsuleNavigation({
    required this.labels,
    required this.icons,
    required this.selectedIndex,
    required this.onSelected,
    super.key,
  });
  final List<String> labels;
  final List<IconData> icons;
  final int selectedIndex;
  final ValueChanged<int> onSelected;
  @override
  Widget build(BuildContext context) {
    if (MediaQuery.viewInsetsOf(context).bottom > 0) {
      return const SizedBox.shrink();
    }
    final colors = context.flyColors;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
        child: Material(
          color: colors.surface.withValues(alpha: .94),
          elevation: 2,
          shadowColor: colors.textPrimary.withValues(alpha: .05),
          borderRadius: BorderRadius.circular(22),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: LayoutBuilder(
                builder: (context, box) => SizedBox(
                  height: scale > 1.25 ? 76 : 64,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Stack(
                      children: [
                        AnimatedAlign(
                          duration: FlyMotion.duration(
                            context,
                            FlyMotion.selection,
                          ),
                          curve: FlyMotion.curve,
                          alignment: Alignment(
                            labels.length == 1
                                ? 0
                                : -1 + 2 * selectedIndex / (labels.length - 1),
                            0,
                          ),
                          child: FractionallySizedBox(
                            widthFactor: 1 / labels.length,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.selected,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < labels.length; i++)
                              Expanded(
                                child: Semantics(
                                  selected: i == selectedIndex,
                                  button: true,
                                  label: labels[i],
                                  child: Tooltip(
                                    message: labels[i],
                                    child: InkWell(
                                      key: ValueKey('capsule-destination-$i'),
                                      borderRadius: BorderRadius.circular(16),
                                      onTap: () {
                                        if (i != selectedIndex) {
                                          HapticFeedback.selectionClick();
                                        }
                                        onSelected(i);
                                      },
                                      child: ExcludeSemantics(
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 2,
                                          ),
                                          child: Column(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                icons[i],
                                                size: 22,
                                                color: i == selectedIndex
                                                    ? colors.primary
                                                    : colors.textSecondary,
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                labels[i],
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: i == selectedIndex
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
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
