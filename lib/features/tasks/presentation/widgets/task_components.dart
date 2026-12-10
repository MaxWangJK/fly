import '../../../../shared/design_system/success_feedback.dart';
import '../../../../shared/design_system/fly_color_scheme.dart';
import '../../../../shared/design_system/responsive_layout.dart';
import '../../domain/task_date_range.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../shared/design_system/design_tokens.dart';
import '../../domain/task.dart';

class FlyTaskCheckbox extends StatelessWidget {
  const FlyTaskCheckbox({
    required this.value,
    this.onChanged,
    this.compact = false,
    super.key,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: isPhoneLayout(context) ? 48 : (compact ? 28 : 32),
    child: Transform.scale(
      scale: isPhoneLayout(context) ? 1 : (compact ? 0.78 : 0.88),
      child: Checkbox(
        shape: const CircleBorder(),
        value: value,
        onChanged: onChanged == null
            ? null
            : (next) {
                if (isPhoneLayout(context)) HapticFeedback.selectionClick();
                onChanged!(next ?? false);
              },
      ),
    ),
  );
}

class FlyTaskTitle extends StatelessWidget {
  const FlyTaskTitle({
    required this.task,
    this.compact = false,
    this.maxLines = 1,
    this.disabled = false,
    super.key,
  });

  final FlyTask task;
  final bool compact;
  final int maxLines;
  final bool disabled;

  @override
  Widget build(BuildContext context) => Text(
    task.title,
    maxLines: maxLines,
    overflow: TextOverflow.ellipsis,
    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: FlyType.task,
      height: compact ? 1.1 : 1.25,
      color: disabled || task.isCompleted
          ? Theme.of(context).colorScheme.onSurfaceVariant
          : Theme.of(context).colorScheme.onSurface,
      decoration: task.isCompleted ? TextDecoration.lineThrough : null,
      decorationColor: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );
}

class FlyTaskRowSurface extends StatefulWidget {
  const FlyTaskRowSurface({
    required this.task,
    required this.onTap,
    this.onCompleted,
    this.onCompletedAt,
    this.selected = false,
    this.compact = false,
    this.dateLabel,
    this.metadata,
    this.accent,
    this.trailing,
    this.onSecondaryTapDown,
    this.disabled = false,
    super.key,
  });

  final FlyTask task;
  final VoidCallback onTap;
  final ValueChanged<bool>? onCompleted;
  final void Function(bool, Offset)? onCompletedAt;
  final bool selected;
  final bool compact;
  final String? dateLabel;
  final String? metadata;
  final Color? accent;
  final Widget? trailing;
  final GestureTapDownCallback? onSecondaryTapDown;
  final bool disabled;

  @override
  State<FlyTaskRowSurface> createState() => _FlyTaskRowSurfaceState();
}

class _FlyTaskRowSurfaceState extends State<FlyTaskRowSurface> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.flyColors;
    final selected = widget.selected && !isPhoneLayout(context);
    final background = selected
        ? colors.selected
        : _hovered
        ? colors.hover
        : Colors.transparent;
    final accent = widget.accent ?? colors.primary;

    return MouseRegion(
      cursor: widget.disabled
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onSecondaryTapDown: widget.onSecondaryTapDown,
        child: InkWell(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: FlyMotion.duration(context, FlyMotion.fast),
            constraints: BoxConstraints(
              minHeight: isPhoneLayout(context)
                  ? 56
                  : widget.compact
                  ? 38
                  : 48,
            ),
            decoration: BoxDecoration(
              color: background,
              border: Border(
                left: BorderSide(
                  color: selected ? accent : Colors.transparent,
                  width: 2,
                ),
                bottom: BorderSide(
                  color: Theme.of(context).dividerColor,
                  width: widget.compact ? 0.5 : 1,
                ),
              ),
            ),
            padding: EdgeInsets.only(
              left: widget.compact ? 2 : FlySpacing.xs,
              right: widget.compact ? 4 : FlySpacing.xs,
            ),
            child: Row(
              children: [
                Builder(
                  builder: (anchorContext) => FlyTaskCheckbox(
                    value: widget.task.isCompleted,
                    compact: widget.compact,
                    onChanged: widget.onCompletedAt == null
                        ? widget.onCompleted
                        : (value) => widget.onCompletedAt!(
                            value,
                            flySuccessPosition(anchorContext),
                          ),
                  ),
                ),
                SizedBox(width: widget.compact ? 2 : FlySpacing.xs),
                Expanded(
                  child: widget.metadata == null
                      ? FlyTaskTitle(
                          task: widget.task,
                          maxLines: isPhoneLayout(context) ? 2 : 1,
                          compact: widget.compact,
                          disabled: widget.disabled,
                        )
                      : isPhoneLayout(context)
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FlyTaskTitle(
                              task: widget.task,
                              maxLines: 2,
                              compact: false,
                              disabled: widget.disabled,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              widget.metadata!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: FlyTaskTitle(
                                task: widget.task,
                                compact: false,
                                disabled: widget.disabled,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              widget.metadata!,
                              textAlign: TextAlign.right,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                ),
                if (widget.task.priority != TaskPriority.none) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.flag_rounded,
                    size: widget.compact ? 12 : 15,
                    color: switch (widget.task.priority) {
                      TaskPriority.high => colors.warning,
                      TaskPriority.medium => colors.information,
                      TaskPriority.low => colors.primary,
                      TaskPriority.none => Colors.transparent,
                    },
                  ),
                ],
                if (widget.dateLabel != null) ...[
                  const SizedBox(width: FlySpacing.xs),
                  Text(
                    widget.dateLabel!,
                    maxLines: 2,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color:
                          TaskDateRange.isOverdue(widget.task, DateTime.now())
                          ? colors.warning
                          : null,
                    ),
                  ),
                ],
                if (widget.trailing != null) widget.trailing!,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class FlyTaskDragFeedback extends StatelessWidget {
  const FlyTaskDragFeedback({required this.task, super.key});

  final FlyTask task;

  @override
  Widget build(BuildContext context) => Material(
    elevation: FlyElevation.popup,
    color: Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(FlyRadius.sm),
    child: SizedBox(
      width: 260,
      height: FlyMetrics.taskRowHeight,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: FlySpacing.sm),
        child: Row(
          children: [
            const Icon(Icons.drag_indicator, size: 16),
            const SizedBox(width: FlySpacing.xs),
            Expanded(child: FlyTaskTitle(task: task)),
          ],
        ),
      ),
    ),
  );
}
