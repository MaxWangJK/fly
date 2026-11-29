import 'package:flutter/material.dart';

import 'fly_color_scheme.dart';
import 'workspace_components.dart';

/// Touch presentation: no table column widths or per-field desktop headings.
class FlyMobileRecordRow extends StatelessWidget {
  const FlyMobileRecordRow({
    required this.title,
    required this.status,
    required this.onTap,
    this.subtitle = '',
    this.metadata = '',
    this.avatar = true,
    this.trailing,
    this.onLongPress,
    super.key,
  });
  final String title, subtitle, status, metadata;
  final bool avatar;
  final Widget? trailing;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        constraints: const BoxConstraints(minHeight: 76),
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: context.flyColors.border.withValues(alpha: .6),
            ),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (avatar) ...[
              CircleAvatar(
                radius: 19,
                backgroundColor: context.flyColors.primarySoft,
                foregroundColor: context.flyColors.textPrimary,
                child: Text(
                  title.characters.take(1).toString().toUpperCase(),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              flex: 6,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                  if (subtitle.trim().isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              flex: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  FlyStatusChip(label: status),
                  if (metadata.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      metadata,
                      textAlign: TextAlign.right,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  ?trailing,
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
