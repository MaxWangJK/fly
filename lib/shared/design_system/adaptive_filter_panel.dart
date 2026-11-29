import 'design_tokens.dart';
import 'detent_sheet.dart';

import 'package:flutter/material.dart';

import '../../l10n/fly_localizations.dart';
import 'responsive_layout.dart';

Future<T?> showFlyFilters<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) => useCompactLayout(context)
    ? showModalBottomSheet<T>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        useRootNavigator: true,
        sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : AnimationStyle(
                duration: FlyMotion.drawer,
                reverseDuration: FlyMotion.expand,
              ),
        builder: (context) => FlyDetentSheet(
          builder: (context, controller, grip) => Column(
            children: [
              grip,
              Expanded(
                child: PrimaryScrollController(
                  controller: controller,
                  child: builder(context),
                ),
              ),
            ],
          ),
        ),
      )
    : showDialog<T>(context: context, builder: builder);

class FlyFilterPanel extends StatelessWidget {
  const FlyFilterPanel({
    required this.title,
    required this.content,
    required this.actions,
    super.key,
  });
  final Widget title, content;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    if (!useCompactLayout(context)) {
      return AlertDialog(title: title, content: content, actions: actions);
    }
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          10,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DefaultTextStyle(
                    style: Theme.of(context).textTheme.titleLarge!,
                    child: title,
                  ),
                ),
                IconButton(
                  key: const ValueKey('filter-panel-close'),
                  tooltip: context.l10n.isZh ? '关闭筛选' : 'Close filters',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(child: content),
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 8, children: actions),
          ],
        ),
      ),
    );
  }
}
