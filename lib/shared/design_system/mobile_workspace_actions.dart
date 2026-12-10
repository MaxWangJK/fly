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
    super.key,
  });

  final Widget child;
  final String searchHint, query, actionId;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback? onAdd;
  final String? addLabel;
  final bool showSearchButton;
  final List<Widget> headerActions;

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
    final content = Stack(
      children: [
        Positioned.fill(child: widget.child),
        if (widget.onAdd != null &&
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
    if (mobile &&
        (widget.showSearchButton || widget.headerActions.isNotEmpty)) {
      return Column(
        children: [
          PhoneWorkspaceBar(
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
          Expanded(child: content),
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

/// Identical toolbar geometry for the five primary phone destinations.
class PhoneWorkspaceBar extends StatelessWidget {
  const PhoneWorkspaceBar({required this.actions, super.key});

  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 56,
    child: Padding(
      padding: const EdgeInsetsDirectional.only(start: 16, end: 8, bottom: 8),
      child: Row(
        children: [
          const ExcludeSemantics(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0xFF183B32),
                borderRadius: BorderRadius.all(Radius.circular(8)),
              ),
              child: SizedBox.square(
                dimension: 28,
                child: Center(
                  child: Text(
                    'F',
                    style: TextStyle(
                      color: Color(0xFFB9DBC3),
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const Spacer(),
          ...actions,
        ],
      ),
    ),
  );
}
