import 'fly_color_scheme.dart';
import '../../l10n/fly_localizations.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class FlyExtensionHeader extends StatelessWidget {
  const FlyExtensionHeader({
    required this.title,
    required this.onClose,
    this.closeKey,
    super.key,
  });

  final String title;
  final VoidCallback onClose;
  final Key? closeKey;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        IconButton(
          key: closeKey,
          tooltip: context.l10n.t('close'),
          onPressed: onClose,
          icon: const Icon(Icons.close, size: 19),
        ),
      ],
    ),
  );
}

class FlySubmitOnEnter extends StatelessWidget {
  const FlySubmitOnEnter({
    required this.onSubmit,
    required this.child,
    super.key,
  });

  final VoidCallback onSubmit;
  final Widget child;

  @override
  Widget build(BuildContext context) => Focus(
    onKeyEvent: (node, event) {
      if (event is KeyDownEvent &&
          event.logicalKey == LogicalKeyboardKey.enter &&
          !HardwareKeyboard.instance.isShiftPressed) {
        onSubmit();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: child,
  );
}

class FlyHistoryBlock extends StatelessWidget {
  const FlyHistoryBlock({
    required this.color,
    required this.meta,
    required this.content,
    this.footer,
    this.menu,
    super.key,
  });

  final Color color;
  final String meta;
  final String content;
  final String? footer;
  final Widget? menu;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 9),
    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
    decoration: BoxDecoration(
      color: context.flyColors.surface,
      border: Border(
        left: BorderSide(color: context.flyColors.divider, width: 2),
      ),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: context.flyColors.primary,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(meta, style: Theme.of(context).textTheme.labelSmall),
            ),
            if (menu != null) SizedBox(width: 30, height: 26, child: menu),
          ],
        ),
        if (content.trim().isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(content, style: const TextStyle(fontSize: 14, height: 1.5)),
        ],
        if (footer != null) ...[
          const SizedBox(height: 6),
          Text(footer!, style: Theme.of(context).textTheme.labelSmall),
        ],
      ],
    ),
  );
}
