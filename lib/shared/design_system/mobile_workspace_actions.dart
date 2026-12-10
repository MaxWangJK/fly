import 'package:flutter/material.dart';

import 'model_text_field.dart';
import 'responsive_layout.dart';
import 'design_tokens.dart';

/// Shared phone search and creation controls, above the primary navigation.
class MobileWorkspaceActions extends StatefulWidget {
  const MobileWorkspaceActions({
    required this.child,
    required this.searchHint,
    required this.query,
    required this.onSearchChanged,
    required this.actionId,
    this.onAdd,
    this.addLabel,
    this.showSearchButton = true,
    this.headerActions = const [],
    this.addInHeader = false,
    this.showTitle = true,
    super.key,
  });

  final Widget child;
  final String searchHint, query, actionId;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback? onAdd;
  final String? addLabel;
  final bool showSearchButton, addInHeader, showTitle;
  final List<Widget> headerActions;

  @override
  State<MobileWorkspaceActions> createState() => _MobileWorkspaceActionsState();
}

class _MobileWorkspaceActionsState extends State<MobileWorkspaceActions> {
  late final controller = TextEditingController(text: widget.query);
  final focus = FocusNode();
  bool searching = false;
  final scrollOffset = ValueNotifier<double>(0);

  @override
  void didUpdateWidget(covariant MobileWorkspaceActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.query != oldWidget.query && controller.text == oldWidget.query) {
      controller.syncTextFromModel(widget.query);
    }
  }

  @override
  void dispose() {
    scrollOffset.dispose();
    controller.dispose();
    focus.dispose();
    super.dispose();
  }

  void openSearch() {
    setState(() => searching = true);
    focus.requestFocus();
  }

  Widget searchField(bool zh) => TextField(
    key: ValueKey('${widget.actionId}-search-input'),
    controller: controller,
    focusNode: focus,
    textInputAction: TextInputAction.search,
    onChanged: widget.onSearchChanged,
    onSubmitted: (_) => focus.unfocus(),
    decoration: InputDecoration(
      hintText: widget.searchHint,
      prefixIcon: const Icon(Icons.search),
      suffixIcon: IconButton(
        tooltip: zh ? '关闭搜索' : 'Close search',
        icon: const Icon(Icons.close),
        onPressed: () {
          controller.clear();
          widget.onSearchChanged('');
          focus.unfocus();
          setState(() => searching = false);
        },
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final mobile = useCompactLayout(context);
    final landscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final title = switch (widget.actionId) {
      'customer' => zh ? '客户' : 'Customers',
      'order' => zh ? '订单' : 'Orders',
      'task' => zh ? '任务' : 'Tasks',
      'file' || 'files' => zh ? '文件' : 'Files',
      _ => zh ? '工作空间' : 'Workspace',
    };
    final content = Stack(
      children: [
        Positioned.fill(child: widget.child),
        if (widget.onAdd != null &&
            !widget.addInHeader &&
            MediaQuery.viewInsetsOf(context).bottom == 0)
          Positioned(
            right: 16,
            bottom: 20,
            child: FloatingActionButton(
              key: ValueKey('${widget.actionId}-add-button'),
              heroTag: '${widget.actionId}-add',
              tooltip: widget.addLabel,
              elevation: 2,
              shape: const CircleBorder(),
              onPressed: widget.onAdd,
              child: const Icon(Icons.add),
            ),
          ),
      ],
    );
    if (mobile && widget.showSearchButton) {
      return Column(
        children: [
          ValueListenableBuilder<double>(
            valueListenable: scrollOffset,
            builder: (context, offset, _) {
              final progress = (offset / 40).clamp(0.0, 1.0);
              return SizedBox(
                key: ValueKey('${widget.actionId}-compact-header'),
                height: !widget.showTitle
                    ? 48
                    : widget.addInHeader
                    ? 54 + 8 * (1 - progress)
                    : landscape
                    ? 52
                    : 92 - 40 * progress,
                child: Row(
                  crossAxisAlignment: !widget.showTitle || widget.addInHeader
                      ? CrossAxisAlignment.center
                      : CrossAxisAlignment.end,
                  children: [
                    if (!widget.showTitle)
                      const Spacer()
                    else
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            0,
                            8,
                            widget.addInHeader
                                ? 4
                                : landscape
                                ? 12
                                : 16 - 4 * progress,
                          ),
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: widget.addInHeader
                                  ? 34 - 17 * progress
                                  : landscape
                                  ? 20
                                  : 28 - 8 * progress,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    Padding(
                      padding: EdgeInsets.only(
                        bottom: widget.showTitle ? 4 : 0,
                      ),
                      child: IconButton(
                        key: ValueKey('${widget.actionId}-search-button'),
                        tooltip: widget.searchHint,
                        onPressed: openSearch,
                        icon: const Icon(Icons.search),
                      ),
                    ),
                    ...widget.headerActions,
                    if (widget.addInHeader && widget.onAdd != null)
                      IconButton(
                        key: ValueKey('${widget.actionId}-add-button'),
                        tooltip: widget.addLabel,
                        icon: const Icon(Icons.add),
                        onPressed: widget.onAdd,
                      ),
                    if (widget.addInHeader) const SizedBox(width: 8),
                  ],
                ),
              );
            },
          ),
          AnimatedSize(
            duration: FlyMotion.duration(context, FlyMotion.expand),
            curve: FlyMotion.curve,
            alignment: Alignment.topCenter,
            child: searching
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: searchField(zh),
                  )
                : const SizedBox.shrink(),
          ),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if (notification.depth == 0 &&
                    notification.metrics.axis == Axis.vertical) {
                  final next = notification.metrics.pixels.clamp(0.0, 40.0);
                  if (scrollOffset.value != next) scrollOffset.value = next;
                }
                return false;
              },
              child: content,
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        if (searching)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
            child: TextField(
              key: ValueKey('${widget.actionId}-search-input'),
              controller: controller,
              focusNode: focus,
              textInputAction: TextInputAction.search,
              onChanged: widget.onSearchChanged,
              onSubmitted: (_) => focus.unfocus(),
              decoration: InputDecoration(
                hintText: widget.searchHint,
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: Localizations.localeOf(context).languageCode == 'zh'
                      ? '关闭搜索'
                      : 'Close search',
                  icon: const Icon(Icons.close),
                  onPressed: () {
                    controller.clear();
                    widget.onSearchChanged('');
                    focus.unfocus();
                    setState(() => searching = false);
                  },
                ),
              ),
            ),
          ),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(child: widget.child),
              if (MediaQuery.viewInsetsOf(context).bottom == 0)
                Positioned(
                  right: 16,
                  bottom:
                      MediaQuery.orientationOf(context) == Orientation.portrait
                      ? 36
                      : 16,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.showSearchButton && !mobile)
                        FloatingActionButton(
                          key: ValueKey('${widget.actionId}-search-button'),
                          heroTag: '${widget.actionId}-search',
                          tooltip: widget.searchHint,
                          elevation: 0,
                          shape: const CircleBorder(),
                          onPressed: openSearch,
                          child: const Icon(Icons.search),
                        ),
                      if (widget.onAdd != null) ...[
                        if (widget.showSearchButton && !mobile)
                          const SizedBox(height: 12),
                        FloatingActionButton(
                          key: ValueKey('${widget.actionId}-add-button'),
                          heroTag: '${widget.actionId}-add',
                          tooltip: widget.addLabel,
                          elevation: 0,
                          shape: const CircleBorder(),
                          onPressed: widget.onAdd,
                          child: const Icon(Icons.add),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
