import 'package:flutter/material.dart';

/// Lazily mounts a bounded set of detail sections and preserves their drafts.
/// A different record discards the old view state, never shares its editors.
class FlyRetainedDetails extends StatefulWidget {
  const FlyRetainedDetails({
    required this.identity,
    required this.active,
    required this.overview,
    required this.panes,
    super.key,
  });
  final String? identity;
  final String active;
  final Widget overview;
  final Map<String, Widget> panes;
  @override
  State<FlyRetainedDetails> createState() => _FlyRetainedDetailsState();
}

class _FlyRetainedDetailsState extends State<FlyRetainedDetails> {
  final visited = <String>{};
  @override
  void didUpdateWidget(covariant FlyRetainedDetails old) {
    super.didUpdateWidget(old);
    if (old.identity != widget.identity) visited.clear();
    visited.removeWhere((key) => !widget.panes.containsKey(key));
  }

  Widget pane(String name, Widget child) => Positioned.fill(
    key: ValueKey('${widget.identity}-$name'),
    child: Offstage(
      offstage: widget.active != name,
      child: ExcludeFocus(
        excluding: widget.active != name,
        child: TickerMode(enabled: widget.active == name, child: child),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) {
    if (widget.panes.containsKey(widget.active)) visited.add(widget.active);
    return Stack(
      children: [
        pane('none', widget.overview),
        for (final key in visited) pane(key, widget.panes[key]!),
      ],
    );
  }
}
