import 'package:flutter/material.dart';

/// Pointer events are global; popup routes lay out in their Navigator's overlay.
RelativeRect flyMenuAnchor(BuildContext context, Offset globalPoint) {
  final box =
      Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
  return RelativeRect.fromRect(
    box.globalToLocal(globalPoint) & Size.zero,
    Offset.zero & box.size,
  );
}
