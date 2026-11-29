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
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
        child: Material(
          color: colors.primaryRail.computeLuminance() < .1
              ? colors.primaryRail
              : const Color(0xFF202824),
          elevation: 3,
          shadowColor: Colors.black.withValues(alpha: .18),
          borderRadius: BorderRadius.circular(FlyRadius.capsule),
          child: LayoutBuilder(
            builder: (context, box) => SizedBox(
              height: scale > 1.25 ? 76 : 68,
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
                        -1 + 2 * selectedIndex / (labels.length - 1),
                        0,
                      ),
                      child: FractionallySizedBox(
                        widthFactor: 1 / labels.length,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: colors.jade,
                            borderRadius: BorderRadius.circular(26),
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
                                  borderRadius: BorderRadius.circular(26),
                                  onTap: () => onSelected(i),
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
                                                ? colors.onJade
                                                : colors.navigationText,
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
                                                  ? colors.onJade
                                                  : colors.navigationText,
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
    );
  }
}
