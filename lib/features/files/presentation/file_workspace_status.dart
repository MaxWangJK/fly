import 'dart:io';

import 'package:flutter/material.dart';

import '../../../core/database/app_database.dart';
import '../../../l10n/fly_localizations.dart';
import '../../../shared/design_system/fly_color_scheme.dart';

enum FileKindFilter {
  all,
  images,
  videos,
  documents,
  other;

  bool matches(AttachmentRecord file) {
    final image = file.mimeType.startsWith('image/');
    final video = file.mimeType.startsWith('video/');
    final document =
        file.mimeType.startsWith('text/') ||
        RegExp(
          r'\.(pdf|docx?|xlsx?|pptx?|txt|md|csv|html?)$',
          caseSensitive: false,
        ).hasMatch(file.originalName);
    return switch (this) {
      all => true,
      images => image,
      videos => video,
      documents => document,
      other => !image && !video && !document,
    };
  }
}

/// Only the selected file is checked, rather than scanning every indexed path.
class FileAvailabilityIndicator extends StatefulWidget {
  const FileAvailabilityIndicator({required this.check, super.key});
  final Future<bool> Function() check;
  @override
  State<FileAvailabilityIndicator> createState() =>
      _FileAvailabilityIndicatorState();
}

class _FileAvailabilityIndicatorState extends State<FileAvailabilityIndicator> {
  late final _availability = widget.check();
  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _availability,
    builder: (context, result) {
      final key = result.hasError
          ? 'fileAvailabilityError'
          : !result.hasData
          ? 'fileAvailabilityChecking'
          : result.data!
          ? 'fileAvailabilityLocal'
          : 'fileAvailabilityMissing';
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            result.data == true
                ? Icons.check_circle_outline
                : Icons.info_outline,
            size: 16,
            color: result.data == true
                ? context.flyColors.success
                : context.flyColors.textSecondary,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              context.l10n.t(key),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      );
    },
  );
}

/// Retains the existing cache request while selection/hover rebuilds a tile.
class FileCachedThumbnail extends StatefulWidget {
  const FileCachedThumbnail({
    required this.load,
    required this.fallback,
    super.key,
  });
  final Future<File?> Function() load;
  final Widget fallback;
  @override
  State<FileCachedThumbnail> createState() => _FileCachedThumbnailState();
}

class _FileCachedThumbnailState extends State<FileCachedThumbnail> {
  late final _image = widget.load();
  @override
  Widget build(BuildContext context) => FutureBuilder<File?>(
    future: _image,
    builder: (context, result) => result.data == null
        ? widget.fallback
        : Image.file(
            result.data!,
            cacheWidth: 240,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => widget.fallback,
          ),
  );
}
