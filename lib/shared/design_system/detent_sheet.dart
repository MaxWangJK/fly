import 'package:flutter/material.dart';

import '../../l10n/fly_localizations.dart';
import 'design_tokens.dart';

/// Real draggable grip and scroll body share one sheet controller. No timers,
/// background work or business actions are coupled to the transition.
class FlyDetentSheet extends StatefulWidget {
  const FlyDetentSheet({required this.builder, super.key});
  final Widget Function(BuildContext, ScrollController, Widget) builder;
  @override
  State<FlyDetentSheet> createState() => _FlyDetentSheetState();
}

class _FlyDetentSheetState extends State<FlyDetentSheet> {
  final controller = DraggableScrollableController();
  double? beforeKeyboard;
  bool keyboard = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = MediaQuery.viewInsetsOf(context).bottom > 0;
    if (next == keyboard) return;
    if (next) {
      beforeKeyboard = controller.isAttached ? controller.size : .72;
    }
    keyboard = next;
    if (!next) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !controller.isAttached || keyboard) return;
        controller.jumpTo((beforeKeyboard ?? .72).clamp(.45, .95));
        beforeKeyboard = null;
      });
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Very short landscape windows cannot fit a usable header at 45%.
      final minimum = keyboard ? .95 : (260 / box.maxHeight).clamp(.45, .72);
      final stops = keyboard
          ? <double>[.95]
          : (<double>{minimum, .72, .95}.toList()..sort());
      void moveTo(double value) {
        if (!controller.isAttached) return;
        final target = value.clamp(minimum, .95);
        final duration = FlyMotion.duration(context, FlyMotion.expand);
        if (duration == Duration.zero) {
          controller.jumpTo(target);
        } else {
          controller.animateTo(
            target,
            duration: duration,
            curve: FlyMotion.curve,
          );
        }
      }

      final grip = Semantics(
        label: context.l10n.isZh ? '调整面板高度' : 'Adjust panel height',
        onIncrease: () =>
            moveTo(controller.isAttached ? controller.size + .23 : .95),
        onDecrease: () =>
            moveTo(controller.isAttached ? controller.size - .23 : minimum),
        child: GestureDetector(
          key: const ValueKey('detent-sheet-grip'),
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: (d) {
            if (controller.isAttached) {
              controller.jumpTo(
                (controller.size - d.delta.dy / box.maxHeight).clamp(
                  minimum,
                  .95,
                ),
              );
            }
          },
          onVerticalDragEnd: (_) {
            if (!controller.isAttached) return;
            final nearest = stops.reduce(
              (a, b) =>
                  (a - controller.size).abs() < (b - controller.size).abs()
                  ? a
                  : b,
            );
            moveTo(nearest);
          },
          child: SizedBox(
            height: 48,
            width: double.infinity,
            child: Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ),
      );
      return DraggableScrollableSheet(
        controller: controller,
        expand: false,
        minChildSize: minimum,
        initialChildSize: keyboard ? .95 : .72,
        maxChildSize: .95,
        snap: !keyboard && !MediaQuery.disableAnimationsOf(context),
        snapSizes: stops,
        builder: (context, scroll) => widget.builder(context, scroll, grip),
      );
    },
  );
}
