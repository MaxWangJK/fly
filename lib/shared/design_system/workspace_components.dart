import 'package:flutter/material.dart';

import '../../l10n/fly_localizations.dart';
import 'design_tokens.dart';
import 'fly_color_scheme.dart';

/// A heading can wrap without squeezing its actions out of narrow panes.
class FlyPageHeader extends StatelessWidget {
  const FlyPageHeader({
    required this.title,
    this.subtitle,
    this.actions = const [],
    super.key,
  });
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final heading = Semantics(
        header: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.headlineMedium),
            if (subtitle != null) ...[
              const SizedBox(height: FlySpacing.xxs),
              Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
            ],
          ],
        ),
      );
      if (box.maxWidth < 560) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            heading,
            if (actions.isNotEmpty)
              Wrap(spacing: 8, runSpacing: 4, children: actions),
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: heading),
          Wrap(spacing: 8, runSpacing: 4, children: actions),
        ],
      );
    },
  );
}

enum FlyStatusTone { neutral, positive, attention, negative, information }

class FlyStatusChip extends StatelessWidget {
  const FlyStatusChip({
    required this.label,
    this.tone = FlyStatusTone.neutral,
    this.icon,
    this.color,
    super.key,
  });
  final String label;
  final FlyStatusTone tone;
  final IconData? icon;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final colors = context.flyColors;
    final baseColor =
        color ??
        switch (tone) {
          FlyStatusTone.neutral => colors.textSecondary,
          FlyStatusTone.positive => colors.success,
          FlyStatusTone.attention => colors.warning,
          FlyStatusTone.negative => colors.danger,
          FlyStatusTone.information => colors.information,
        };
    final fill = Color.alphaBlend(
      baseColor.withValues(alpha: .12),
      colors.surface,
    );
    var foreground = baseColor;
    double contrast(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      return (la > lb ? la + .05 : lb + .05) / (la > lb ? lb + .05 : la + .05);
    }

    final dark = fill.computeLuminance() < .3;
    for (var i = 0; i < 16 && contrast(foreground, fill) < 4.5; i++) {
      final hsl = HSLColor.fromColor(foreground);
      foreground = hsl
          .withLightness(
            (hsl.lightness + (dark ? .045 : -.045)).clamp(0.0, 1.0),
          )
          .toColor();
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: foreground),
            const SizedBox(width: 4),
          ],
          if (icon == null) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: foreground,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Displays the existing domain's formatted amount without recalculating money.
class FlyMoneyText extends StatelessWidget {
  const FlyMoneyText(this.value, {this.style, this.color, super.key});
  final String value;
  final TextStyle? style;
  final Color? color;
  @override
  Widget build(BuildContext context) => Text(
    value,
    style: (style ?? Theme.of(context).textTheme.titleLarge)?.copyWith(
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
    softWrap: true,
  );
}

class FlyErrorState extends StatelessWidget {
  const FlyErrorState({required this.message, this.onRetry, super.key});
  final String message;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Semantics(
        liveRegion: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, color: context.flyColors.danger),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (onRetry != null)
              TextButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh),
                label: Text(context.l10n.t('retry')),
              ),
          ],
        ),
      ),
    ),
  );
}
