import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../l10n/fly_localizations.dart';

/// Only this local pane rebuilds while dragging; writes happen on release.
class FlyResizablePane extends StatefulWidget {
  const FlyResizablePane({
    required this.width,
    required this.maxWidth,
    required this.onChanged,
    required this.child,
    this.minWidth = 320,
    this.onReset,
    super.key,
  });
  final double width, maxWidth;
  final double minWidth;
  final VoidCallback? onReset;
  final ValueChanged<double> onChanged;
  final Widget child;
  @override
  State<FlyResizablePane> createState() => _FlyResizablePaneState();
}

class _FlyResizablePaneState extends State<FlyResizablePane> {
  double? _drag;
  double get _maximum => widget.maxWidth.clamp(0, double.infinity);
  double get _minimum => widget.minWidth.clamp(0, _maximum);
  double clamp(double value) => value.clamp(_minimum, _maximum);
  @override
  Widget build(BuildContext context) {
    final width = clamp(_drag ?? widget.width);
    final label = context.l10n.t('resizePane');
    return SizedBox(
      width: width + 8,
      child: Row(
        children: [
          Expanded(child: widget.child),
          Semantics(
            label: label,
            value: '${width.round()}',
            increasedValue: '${clamp(width + 16).round()}',
            decreasedValue: '${clamp(width - 16).round()}',
            onIncrease: () => widget.onChanged(clamp(width + 16)),
            onDecrease: () => widget.onChanged(clamp(width - 16)),
            child: Tooltip(
              message: label,
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                child: Focus(
                  onKeyEvent: (_, event) {
                    if (event is! KeyDownEvent) return KeyEventResult.ignored;
                    if (event.logicalKey == LogicalKeyboardKey.arrowLeft ||
                        event.logicalKey == LogicalKeyboardKey.arrowRight) {
                      widget.onChanged(
                        clamp(
                          width +
                              (event.logicalKey == LogicalKeyboardKey.arrowRight
                                  ? 16
                                  : -16),
                        ),
                      );
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: Builder(
                    builder: (context) => GestureDetector(
                      key: const ValueKey('resize-list-handle'),
                      behavior: HitTestBehavior.opaque,
                      onDoubleTap: widget.onReset,
                      onHorizontalDragUpdate: (details) => setState(
                        () => _drag = clamp(width + details.delta.dx),
                      ),
                      onHorizontalDragEnd: (_) {
                        widget.onChanged(clamp(_drag ?? width));
                        setState(() => _drag = null);
                      },
                      onHorizontalDragCancel: () =>
                          setState(() => _drag = null),
                      child: Container(
                        width: 8,
                        color: Focus.of(context).hasFocus
                            ? Theme.of(context).colorScheme.primary
                                  .withValues(alpha: .25)
                            : Colors.transparent,
                        child: Center(
                          child: Container(
                            width: 1,
                            color: Theme.of(context).dividerColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
