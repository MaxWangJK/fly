import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings/workspace_preferences.dart';
import 'fly_color_scheme.dart';
import 'responsive_layout.dart';

import 'package:flutter/material.dart';

/// Keeps the create action inside its current workspace when resized.
class MovableCreateButton extends ConsumerStatefulWidget {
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
  ConsumerState<MovableCreateButton> createState() =>
      _MovableCreateButtonState();
}

class _MovableCreateButtonState extends ConsumerState<MovableCreateButton> {
  Offset _position = const Offset(1, 1);
  Offset _dragOrigin = Offset.zero;
  bool _moving = false;
  Offset? _phoneDragPosition;

  @override
  Widget build(BuildContext context) {
    if (widget.onPressed == null ||
        MediaQuery.viewInsetsOf(context).bottom > 0) {
      return widget.child;
    }
    final phone = isPhoneLayout(context);
    final colors = context.flyColors;
    final preferences = phone ? ref.watch(workspacePreferencesProvider) : null;
    final saved = preferences?.phoneCreatePosition;
    final position = phone
        ? (_phoneDragPosition ?? saved ?? const Offset(1, 1))
        : _position;
    return LayoutBuilder(
      builder: (context, bounds) {
        final size = phone ? 50.0 : 56.0;
        final minimumTop = phone ? 112.0 : 20.0;
        if (bounds.maxWidth < size || bounds.maxHeight < size) {
          return widget.child;
        }
        final insetX = ((bounds.maxWidth - size) / 2).clamp(
          0.0,
          phone ? 30.0 : 16.0,
        );
        final top = minimumTop.clamp(0.0, (bounds.maxHeight - size) / 2);
        final bottom = ((bounds.maxHeight - size) / 2).clamp(
          0.0,
          phone ? 48.0 : 20.0,
        );
        final travel = Offset(
          bounds.maxWidth - size - insetX * 2,
          bounds.maxHeight - size - top - bottom,
        );
        final origin = Offset(position.dx * travel.dx, position.dy * travel.dy);
        return Stack(
          fit: StackFit.expand,
          children: [
            widget.child,
            Positioned(
              left: insetX + origin.dx,
              top: top + origin.dy,
              child: GestureDetector(
                onLongPressStart: (_) {
                  _dragOrigin = origin;
                  if (phone) unawaited(HapticFeedback.selectionClick());
                  setState(() => _moving = true);
                },
                onLongPressMoveUpdate: (details) {
                  final next = _dragOrigin + details.offsetFromOrigin;
                  final moved = Offset(
                    travel.dx == 0 ? 0 : (next.dx / travel.dx).clamp(0.0, 1.0),
                    travel.dy == 0 ? 0 : (next.dy / travel.dy).clamp(0.0, 1.0),
                  );
                  setState(() {
                    if (phone) {
                      _phoneDragPosition = moved;
                    } else {
                      _position = moved;
                    }
                  });
                },
                onLongPressEnd: (_) async {
                  setState(() => _moving = false);
                  final moved = _phoneDragPosition;
                  if (moved == null || preferences == null) return;
                  await preferences.update(createPosition: moved);
                  if (mounted && !_moving && _phoneDragPosition == moved) {
                    setState(() => _phoneDragPosition = null);
                  }
                },
                onLongPressCancel: () {
                  if (_moving)
                    setState(() {
                      _moving = false;
                      _phoneDragPosition = null;
                    });
                },
                child: TooltipTheme(
                  data: TooltipTheme.of(context)
                      .copyWith(triggerMode: TooltipTriggerMode.manual),
                  child: SizedBox.square(
                    dimension: size,
                    child: FloatingActionButton(
                      key: ValueKey(widget.actionKey),
                      heroTag: null,
                      tooltip: widget.label,
                      backgroundColor: phone ? colors.surface : null,
                      foregroundColor: phone ? colors.primary : null,
                      elevation: _moving ? 8 : (phone ? 3 : 2),
                      shape: CircleBorder(
                        side: phone
                            ? BorderSide(color: colors.divider)
                            : BorderSide.none,
                      ),
                      onPressed: widget.onPressed,
                      child: Icon(
                        phone ? Icons.add_rounded : Icons.add,
                        size: phone ? 24 : null,
                      ),
                    ),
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
