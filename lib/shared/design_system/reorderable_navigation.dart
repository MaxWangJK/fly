import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/settings/navigation_order.dart';
import '../../l10n/fly_localizations.dart';
import 'responsive_layout.dart';

/// Uses a private, group-scoped payload; file drags and other groups are rejected.
class _NavigationDrag {
  const _NavigationDrag(this.group, this.id);
  final String group, id;
}

class FlyNavigationGroup extends ConsumerWidget {
  const FlyNavigationGroup({
    required this.group,
    required this.items,
    this.horizontal = false,
    this.wrap = false,
    this.spacing = 8,
    this.trailing = const [],
    super.key,
  });
  final String group;
  final List<(String, Widget)> items;
  final bool horizontal;
  final bool wrap;
  final double spacing;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = ref.watch(navigationOrderProvider);
    final sorted = order.sorted(group, items, (e) => e.$1);
    final ids = sorted.map((e) => e.$1).toList();
    final children = [
      for (final item in sorted)
        DragTarget<_NavigationDrag>(
          key: ValueKey('reorder-$group-${item.$1}'),
          onWillAcceptWithDetails: (d) =>
              d.data.group == group && d.data.id != item.$1,
          onAcceptWithDetails: (d) async {
            await order.move(group, ids, d.data.id, item.$1);
            if (context.mounted && order.error != null) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                SnackBar(
                  content: Text(
                    context.l10n.isZh
                        ? '顺序保存失败，请重试'
                        : 'Order could not be saved. Try again.',
                  ),
                ),
              );
            }
          },
          builder: (context, candidates, rejected) {
            final child = DecoratedBox(
              decoration: BoxDecoration(
                border: Border.all(
                  color: candidates.isEmpty
                      ? Colors.transparent
                      : Theme.of(context).colorScheme.primary,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: item.$2,
            );
            final feedback = Material(
              elevation: 6,
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: horizontal || wrap
                    ? null
                    : (group == 'primary' ? 64 : 180),
                child: item.$2,
              ),
            );
            final data = _NavigationDrag(group, item.$1);
            return Semantics(
              hint: context.l10n.isZh
                  ? '拖动调整顺序；手机长按拖动'
                  : 'Drag to reorder; touch and hold on mobile',
              child: isMobilePlatform
                  ? LongPressDraggable<_NavigationDrag>(
                      data: data,
                      feedback: feedback,
                      childWhenDragging: Opacity(opacity: .35, child: child),
                      child: child,
                    )
                  : Draggable<_NavigationDrag>(
                      data: data,
                      feedback: feedback,
                      childWhenDragging: Opacity(opacity: .35, child: child),
                      child: child,
                    ),
            );
          },
        ),
    ];
    if (wrap) {
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [...children, ...trailing],
      );
    }
    return horizontal
        ? Row(mainAxisSize: MainAxisSize.min, children: children)
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          );
  }
}
