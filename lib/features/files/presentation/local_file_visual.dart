import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../l10n/fly_localizations.dart';
import '../../sync/presentation/sync_controller.dart';
import 'file_providers.dart';

/// A cached preview or a partial download does not establish local availability.
Future<bool> localCopy(String path, int bytes) async {
  final stat = await File(path).stat();
  return stat.type == FileSystemEntityType.file && stat.size == bytes;
}

class LocalFileVisual extends ConsumerStatefulWidget {
  const LocalFileVisual({required this.file, required this.child, super.key});
  final AttachmentRecord file;
  final Widget child;
  @override
  ConsumerState<LocalFileVisual> createState() => _LocalFileVisualState();
}

class _LocalFileVisualState extends ConsumerState<LocalFileVisual>
    with WidgetsBindingObserver {
  Future<bool>? check;
  Object? previous;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) setState(() => previous = null);
  }

  @override
  Widget build(BuildContext context) {
    final file = widget.file;
    final storage = ref.watch(managedFileStorageProvider);
    final sync = ref.watch(
      syncControllerProvider.select((s) => s.engine?.lastSuccess),
    );
    final identity = (
      storage,
      file.id,
      file.updatedAt,
      file.relativePath,
      file.fileSize,
      sync,
    );
    if (identity != previous) {
      previous = identity;
      check = Future.sync(
        () => localCopy(storage.absolute(file.relativePath), file.fileSize),
      );
    }
    final zh = context.l10n.isZh;
    return LayoutBuilder(
      builder: (_, bounds) => Stack(
        alignment: Alignment.center,
        children: [
          widget.child,
          Positioned(
            right: 0,
            bottom: 0,
            child: FutureBuilder<bool>(
              future: check,
              builder: (context, result) {
                if (result.connectionState != ConnectionState.done) {
                  return const SizedBox.shrink();
                }
                final local = result.data == true;
                final label = result.hasError
                    ? context.l10n.t('fileAvailabilityError')
                    : local
                    ? (zh ? '本机可用' : 'On device')
                    : (zh
                          ? '本机无完整文件，请连接电脑同步或检查原位置'
                          : 'No complete local copy. Sync or check the original.');
                final scheme = Theme.of(context).colorScheme;
                final icon = Icon(
                  result.hasError
                      ? Icons.error_outline
                      : local
                      ? Icons.check_circle
                      : Icons.download_for_offline_outlined,
                  size: 16,
                  color: local ? scheme.primary : scheme.onSurfaceVariant,
                );
                return Tooltip(
                  message: label,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: scheme.surface,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: !local && !result.hasError && bounds.maxWidth >= 84
                          ? Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                icon,
                                const SizedBox(width: 2),
                                Text(
                                  zh ? '待同步' : 'Sync',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                                const SizedBox(width: 3),
                              ],
                            )
                          : icon,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
