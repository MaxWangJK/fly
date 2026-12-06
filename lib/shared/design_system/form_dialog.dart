import 'package:flutter/material.dart';

import 'fly_color_scheme.dart';
import '../../l10n/fly_localizations.dart';

Future<bool> confirmFlyDiscardForm(
  BuildContext context, {
  required bool dirty,
}) async {
  if (!dirty) return true;
  final zh = context.l10n.isZh;
  return await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (dialog) => AlertDialog(
          title: Text(zh ? '放弃未保存的内容？' : 'Discard unsaved changes?'),
          content: Text(
            zh
                ? '关闭后，这次填写的内容不会保存。'
                : 'The information entered in this form will not be saved.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(zh ? '继续填写' : 'Keep editing'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialog, true),
              style: TextButton.styleFrom(
                foregroundColor: dialog.flyColors.danger,
              ),
              child: Text(zh ? '放弃内容' : 'Discard'),
            ),
          ],
        ),
      ) ??
      false;
}

/// Existing form and action subtrees retain their controllers and validation.
class FlyFormDialog extends StatelessWidget {
  const FlyFormDialog({
    required this.title,
    required this.content,
    required this.actions,
    this.icon = Icons.edit_note_outlined,
    this.actionsPadding = const EdgeInsets.fromLTRB(24, 8, 24, 20),
    super.key,
  });
  final Widget title, content;
  final List<Widget> actions;
  final IconData icon;
  final EdgeInsetsGeometry actionsPadding;
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: context.flyColors.selected,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: context.flyColors.primary, size: 21),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            child: title,
          ),
        ),
      ],
    ),
    content: content,
    actions: actions,
    actionsPadding: actionsPadding,
  );
}
