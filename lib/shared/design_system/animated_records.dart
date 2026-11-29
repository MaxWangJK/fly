import 'package:flutter/material.dart';

import 'design_tokens.dart';

/// Retains only removing rows for the bounded transition; business state and
/// counts already reflect the saved result. Lazy even for large collections.
class FlyAnimatedRecords<T> extends StatefulWidget {
  const FlyAnimatedRecords({
    required this.items,
    required this.identity,
    required this.itemBuilder,
    this.controller,
    this.padding,
    super.key,
  });
  final List<T> items;
  final String Function(T) identity;
  final Widget Function(BuildContext, T) itemBuilder;
  final ScrollController? controller;
  final EdgeInsetsGeometry? padding;
  @override
  State<FlyAnimatedRecords<T>> createState() => _FlyAnimatedRecordsState<T>();
}

class _FlyAnimatedRecordsState<T> extends State<FlyAnimatedRecords<T>> {
  final listKey = GlobalKey<AnimatedListState>();
  late final List<T> displayed = List.of(widget.items);
  @override
  void didUpdateWidget(covariant FlyAnimatedRecords<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final state = listKey.currentState;
    if (state == null) {
      displayed
        ..clear()
        ..addAll(widget.items);
      return;
    }
    final duration = TickerMode.valuesOf(context).enabled
        ? FlyMotion.duration(context, FlyMotion.selection)
        : Duration.zero;
    final wanted = {for (final item in widget.items) widget.identity(item)};
    void remove(int i) {
      final removed = displayed.removeAt(i);
      state.removeItem(
        i,
        (context, animation) => IgnorePointer(
          child: SizeTransition(
            sizeFactor: CurvedAnimation(
              parent: animation,
              curve: FlyMotion.curve,
            ),
            alignment: Alignment.topCenter,
            child: FadeTransition(
              opacity: animation,
              child: widget.itemBuilder(context, removed),
            ),
          ),
        ),
        duration: duration,
      );
    }

    for (var i = displayed.length - 1; i >= 0; i--) {
      if (!wanted.contains(widget.identity(displayed[i]))) remove(i);
    }
    for (var i = 0; i < widget.items.length; i++) {
      final item = widget.items[i];
      if (i < displayed.length &&
          widget.identity(displayed[i]) == widget.identity(item)) {
        displayed[i] = item;
        continue;
      }
      final existing = displayed.indexWhere(
        (value) => widget.identity(value) == widget.identity(item),
        i,
      );
      if (existing >= 0) remove(existing);
      displayed.insert(i, item);
      state.insertItem(i, duration: duration);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedList(
    key: listKey,
    controller: widget.controller,
    padding: widget.padding,
    initialItemCount: displayed.length,
    itemBuilder: (context, i, animation) => SizeTransition(
      sizeFactor: animation,
      alignment: Alignment.topCenter,
      child: KeyedSubtree(
        key: ValueKey(widget.identity(displayed[i])),
        child: widget.itemBuilder(context, displayed[i]),
      ),
    ),
  );
}
