import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'fly_color_scheme.dart';

final _feedback = Expando<_FeedbackTicket>();

class _FeedbackTicket {
  _FeedbackTicket(this.entry, this.overlay);
  final OverlayEntry entry;
  final OverlayState overlay;
  Timer? timer;
  bool disposed = false;
  void dispose() {
    if (disposed) return;
    disposed = true;
    timer?.cancel();
    if (overlay.mounted) {
      entry.remove();
      entry.dispose();
    }
  }
}

/// Called only after persistence succeeds. One bounded, nonblocking burst.
Offset flySuccessPosition(BuildContext context) {
  final box = context.findRenderObject()! as RenderBox;
  return box.localToGlobal(box.size.center(Offset.zero));
}

void showFlySuccess(BuildContext context, {Offset? globalPosition}) =>
    prepareFlySuccess(context, globalPosition: globalPosition)();

/// Capture before awaiting persistence: the clicked row may unmount on success.
VoidCallback prepareFlySuccess(BuildContext context, {Offset? globalPosition}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return () {};
  final reduced = MediaQuery.disableAnimationsOf(context);
  final color = context.flyColors.success;
  final surface = context.flyColors.surface;
  final position = globalPosition ?? flySuccessPosition(context);
  return () {
    if (!overlay.mounted) return;
    _showSuccess(overlay, position, reduced, color, surface);
  };
}

void _showSuccess(
  OverlayState overlay,
  Offset position,
  bool reduced,
  Color color,
  Color surface,
) {
  _feedback[overlay]?.dispose();
  final box = overlay.context.findRenderObject()! as RenderBox;
  final point = box.size.center(Offset.zero);
  final left = (point.dx - 40)
      .clamp(0.0, math.max(0.0, box.size.width - 80))
      .toDouble();
  final top = (point.dy - 40)
      .clamp(0.0, math.max(0.0, box.size.height - 80))
      .toDouble();
  final ticket = _FeedbackTicket(
    OverlayEntry(
      builder: (_) => Positioned(
        top: top,
        left: left,
        key: const ValueKey("fly-success-burst"),
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: RepaintBoundary(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: reduced ? 1 : 0, end: 1),
                duration: reduced
                    ? Duration.zero
                    : const Duration(milliseconds: 700),
                builder: (_, value, child) => CustomPaint(
                  painter: _SuccessRays(reduced ? 1 : value, color),
                  child: SizedBox(
                    width: 80,
                    height: 80,
                    child: Center(
                      child: Transform.scale(
                        scale: reduced
                            ? 1
                            : Curves.easeOutBack.transform(
                                (value * 2).clamp(0.0, 1.0),
                              ),
                        child: child,
                      ),
                    ),
                  ),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: color.withValues(alpha: .22)),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: .10),
                        blurRadius: 18,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Icon(Icons.check_rounded, color: color, size: 26),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
    overlay,
  );
  _feedback[overlay] = ticket;
  overlay.insert(ticket.entry);
  ticket.timer = Timer(const Duration(milliseconds: 950), () {
    if (_feedback[overlay] != ticket) return;
    _feedback[overlay] = null;
    ticket.dispose();
  });
}

class _SuccessRays extends CustomPainter {
  _SuccessRays(this.progress, this.color);
  final double progress;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    if (progress >= 1) return;
    final paint = Paint()
      ..color = color.withValues(alpha: (1 - progress) * .7)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final center = size.center(Offset.zero);
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4;
      final direction = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(
        center + direction * (23 + progress * 11),
        center + direction * (27 + progress * 11),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SuccessRays old) =>
      old.progress != progress || old.color != color;
}
