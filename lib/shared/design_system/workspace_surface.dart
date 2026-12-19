import 'dart:ui';

import 'package:flutter/material.dart';

import 'fly_color_scheme.dart';

/// One quiet surface language for lists and their live detail panes.
/// It decorates the existing subtree without remounting draft controllers.
class FlyWorkspaceSurface extends StatelessWidget {
  const FlyWorkspaceSurface({
    required this.child,
    this.fullHeight = false,
    super.key,
  });
  final Widget child;
  final bool fullHeight;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(
      horizontal: 10,
      vertical: fullHeight ? 0 : 14,
    ),
    child: Material(
      color: context.flyColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: context.flyColors.divider.withValues(alpha: .72),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    ),
  );
}

/// Blur is confined to a transient overlay, never every scrolling record.
class FlyGlassSurface extends StatelessWidget {
  const FlyGlassSurface({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(22),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: context.flyColors.surface.withValues(alpha: .92),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: context.flyColors.divider.withValues(alpha: .65),
          ),
        ),
        child: child,
      ),
    ),
  );
}
