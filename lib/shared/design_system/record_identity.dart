import 'package:flutter/material.dart';

import 'fly_color_scheme.dart';

/// Stable visual identity, independent of provider refreshes and row order.
class FlyRecordAvatar extends StatelessWidget {
  const FlyRecordAvatar({
    required this.id,
    required this.name,
    this.size = 36,
    this.icon,
    super.key,
  });
  final String id, name;
  final double size;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.flyColors;
    final tones = [
      colors.primary,
      colors.information,
      colors.warning,
      colors.success,
      colors.danger,
    ];
    final hash = id.codeUnits.fold(0, (a, b) => (a * 31 + b) & 0x7fffffff);
    final tone = tones[hash % tones.length];
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Color.alphaBlend(tone.withValues(alpha: .10), colors.surface),
          borderRadius: BorderRadius.circular(size * .32),
          border: Border.all(color: tone.withValues(alpha: .08)),
        ),
        child: icon != null
            ? Icon(icon, size: size * .48, color: tone)
            : Text(
                name.trim().isEmpty
                    ? '?'
                    : name.trim().characters.first.toUpperCase(),
                style: TextStyle(
                  fontSize: size * .4,
                  fontWeight: FontWeight.w700,
                  color: tone,
                ),
              ),
      ),
    );
  }
}

class FlyRecordIdentity extends StatelessWidget {
  const FlyRecordIdentity({
    required this.id,
    required this.name,
    this.subtitle = '',
    this.icon,
    super.key,
  });
  final String id, name, subtitle;
  final IconData? icon;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Row(
      children: [
        if (box.maxWidth >= 132) ...[
          FlyRecordAvatar(id: id, name: name, icon: icon),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (subtitle.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class FlySummarySurface extends StatelessWidget {
  const FlySummarySurface({required this.child, this.tone, super.key});
  final Widget child;
  final Color? tone;
  @override
  Widget build(BuildContext context) {
    final colors = context.flyColors;
    final color = tone ?? colors.primary;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withValues(alpha: .06), colors.surface),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: .10)),
      ),
      child: child,
    );
  }
}

/// The body is never swapped by this shell, so live editors stay mounted.
class FlyDetailNavigation extends StatelessWidget {
  const FlyDetailNavigation({
    required this.child,
    required this.labels,
    required this.selected,
    required this.onSelected,
    this.visible = true,
    super.key,
  });
  final Widget child;
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;
  final bool visible;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (visible)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: context.flyColors.divider),
            ),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < labels.length; i++)
                  Semantics(
                    selected: i == selected,
                    child: TextButton(
                      onPressed: () => onSelected(i),
                      style: TextButton.styleFrom(
                        foregroundColor: i == selected
                            ? context.flyColors.primary
                            : context.flyColors.textSecondary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        shape: const RoundedRectangleBorder(),
                      ),
                      child: AnimatedContainer(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 160),
                        padding: const EdgeInsets.only(bottom: 7, top: 3),
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              width: 2,
                              color: i == selected
                                  ? context.flyColors.primary
                                  : Colors.transparent,
                            ),
                          ),
                        ),
                        child: Text(labels[i]),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      Expanded(child: child),
    ],
  );
}
