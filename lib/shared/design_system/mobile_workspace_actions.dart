import 'movable_create_button.dart';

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
    this.belowHeader,
    super.key,
  });

  final Widget child;
  final String searchHint, query, actionId;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback? onAdd;
  final String? addLabel;
  final bool showSearchButton;
  final List<Widget> headerActions;
  final Widget? belowHeader;

  @override
  State<MobileWorkspaceActions> createState() => _MobileWorkspaceActionsState();
}

class _MobileWorkspaceActionsState extends State<MobileWorkspaceActions> {
  late final controller = TextEditingController(text: widget.query);
  final focus = FocusNode();
  bool searching = false;

  @override
  void didUpdateWidget(covariant MobileWorkspaceActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.query != oldWidget.query && controller.text == oldWidget.query) {
      controller.syncTextFromModel(widget.query);
    }
  }

  @override
  void dispose() {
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
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    Widget withCreate(Widget child) => MovableCreateButton(
      actionKey: '${widget.actionId}-add-button',
      label:
          widget.addLabel ??
          MaterialLocalizations.of(context).moreButtonTooltip,
      onPressed: widget.onAdd,
      child: child,
    );
    if (mobile &&
        (widget.showSearchButton || widget.headerActions.isNotEmpty)) {
      return withCreate(
        Column(
          children: [
            PhoneWorkspaceBar(
              section: widget.actionId,
              key: ValueKey('${widget.actionId}-compact-header'),
              actions: [
                if (widget.showSearchButton)
                  IconButton(
                    key: ValueKey('${widget.actionId}-search-button'),
                    tooltip: widget.searchHint,
                    onPressed: openSearch,
                    icon: const Icon(Icons.search),
                  ),
                ...widget.headerActions,
              ],
            ),
            AnimatedSize(
              duration: FlyMotion.duration(context, FlyMotion.expand),
              curve: FlyMotion.curve,
              alignment: Alignment.topCenter,
              child: searching
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: searchField(zh),
                    )
                  : const SizedBox.shrink(),
            ),
            ?widget.belowHeader,
            Expanded(child: widget.child),
          ],
        ),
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
              Positioned.fill(child: withCreate(widget.child)),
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

/// Identical toolbar geometry for the five primary phone destinations.
class PhoneWorkspaceBar extends StatelessWidget {
  const PhoneWorkspaceBar({
    required this.actions,
    this.section = 'me',
    super.key,
  });
  final String section;

  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final title = switch (section) {
      'customer' => zh ? '客户' : 'Customers',
      'order' => zh ? '订单' : 'Orders',
      'task' => zh ? '任务' : 'Tasks',
      'file' => zh ? '文件' : 'Files',
      'me' => zh ? '我的' : 'Me',
      _ => '',
    };
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 16, end: 8),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontSize: 17, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }
}
