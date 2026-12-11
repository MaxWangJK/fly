import 'package:flutter/material.dart';

/// Keeps the create action inside its current workspace when resized.
class MovableCreateButton extends StatefulWidget {
  const MovableCreateButton({
    required this.child,
    required this.actionKey,
    required this.onPressed,
    required this.label,
    super.key,
  });

  final Widget child;
  final String actionKey;
  final VoidCallback? onPressed;
  final String label;

  @override
  State<MovableCreateButton> createState() => _MovableCreateButtonState();
}

class _MovableCreateButtonState extends State<MovableCreateButton> {
  Offset _position = const Offset(1, 1);
  Offset _dragOrigin = Offset.zero;
  bool _moving = false;

  @override
  Widget build(BuildContext context) {
    if (widget.onPressed == null ||
        MediaQuery.viewInsetsOf(context).bottom > 0) {
      return widget.child;
    }
    return LayoutBuilder(
      builder: (context, bounds) {
        const size = 56.0;
        if (bounds.maxWidth < size || bounds.maxHeight < size) {
          return widget.child;
        }
        final insetX = ((bounds.maxWidth - size) / 2).clamp(0.0, 16.0);
        final insetY = ((bounds.maxHeight - size) / 2).clamp(0.0, 20.0);
        final travel = Offset(
          bounds.maxWidth - size - insetX * 2,
          bounds.maxHeight - size - insetY * 2,
        );
        final origin = Offset(
          _position.dx * travel.dx,
          _position.dy * travel.dy,
        );
        return Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            Positioned(
              left: insetX + origin.dx,
              top: insetY + origin.dy,
              child: GestureDetector(
                onLongPressStart: (_) {
                  _dragOrigin = origin;
                  setState(() => _moving = true);
                },
                onLongPressMoveUpdate: (details) {
                  final next = _dragOrigin + details.offsetFromOrigin;
                  setState(
                    () => _position = Offset(
                      travel.dx == 0
                          ? 0
                          : (next.dx / travel.dx).clamp(0.0, 1.0),
                      travel.dy == 0
                          ? 0
                          : (next.dy / travel.dy).clamp(0.0, 1.0),
                    ),
                  );
                },
                onLongPressEnd: (_) => setState(() => _moving = false),
                onLongPressCancel: () {
                  if (_moving) setState(() => _moving = false);
                },
                child: TooltipTheme(
                  data: TooltipTheme.of(context)
                      .copyWith(triggerMode: TooltipTriggerMode.manual),
                  child: FloatingActionButton(
                    key: ValueKey(widget.actionKey),
                    heroTag: null,
                    tooltip: widget.label,
                    elevation: _moving ? 8 : 2,
                    shape: const CircleBorder(),
                    onPressed: widget.onPressed,
                    child: const Icon(Icons.add),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
