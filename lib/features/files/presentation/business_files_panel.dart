import 'desktop_file_drag_area.dart';
import '../data/platform_file_transfer.dart';

import 'dart:async';
import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/fly_localizations.dart';
import '../../../l10n/service_error_copy.dart';
import '../../../shared/attachments/attachment_providers.dart';
import '../../../shared/design_system/fly_color_scheme.dart';
import '../../../shared/design_system/overlay_anchor.dart';
import '../../../shared/design_system/workspace_folder_tree.dart'
    show workspaceNameDialog;
import '../../tasks/presentation/task_providers.dart';
import '../data/business_file_index.dart';
import '../data/managed_file_repository.dart';
import '../data/managed_file_storage.dart';
import '../../../core/database/app_database.dart';
import 'file_grid_visuals.dart';
import 'file_name_label.dart';
import 'file_providers.dart';
import 'file_workspace_status.dart';
import 'local_file_visual.dart';
import 'business_import_target.dart';
import 'image_file_viewer.dart';
import 'video_file_viewer.dart';

final businessFileIndexProvider = Provider(
  (ref) => BusinessFileIndex(ref.watch(databaseProvider)),
);
final businessFilesProvider = StreamProvider(
  (ref) => ref.watch(businessFileIndexProvider).watch(),
);

class BusinessFilesPanel extends ConsumerStatefulWidget {
  const BusinessFilesPanel({
    this.customerId,
    this.orderId,
    this.search = '',
    super.key,
  });
  final String? customerId, orderId;
  final String search;
  @override
  ConsumerState<BusinessFilesPanel> createState() => _BusinessFilesPanelState();
}

class _BusinessFilesPanelState extends ConsumerState<BusinessFilesPanel> {
  String? location;
  bool busy = false, dragging = false;
  String? get scope => widget.orderId != null
      ? businessFolderId('order', widget.orderId!)
      : widget.customerId != null
      ? businessFolderId('customer', widget.customerId!)
      : null;
  @override
  void initState() {
    super.initState();
    location = scope;
  }

  @override
  void didUpdateWidget(covariant BusinessFilesPanel old) {
    super.didUpdateWidget(old);
    if (old.customerId != widget.customerId || old.orderId != widget.orderId) {
      location = scope;
    }
  }

  String t(String zh, String en) => context.l10n.isZh ? zh : en;
  Future<void> act(Future<void> Function() run) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await run();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.flyError(e))));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> create(BusinessFileSnapshot snapshot) async {
    final current = snapshot.locations[location];
    if (current?.customerId == null) return;
    final name = await workspaceNameDialog(
      context,
      title: t('新建文件夹', 'New folder'),
    );
    if (name == null || !mounted) return;
    await act(() async {
      await ref.read(businessFileIndexProvider).createFolder(name, current!);
    });
  }

  Future<void> pickInto(
    BusinessFileSnapshot snapshot,
    String? destination, {
    bool photos = false,
  }) async {
    try {
      if (photos) {
        final media = await ref.read(mediaImportServiceProvider).pick();
        try {
          if (mounted && location == destination) {
            await import(media.files, snapshot);
          }
        } finally {
          await media.dispose();
        }
      } else {
        final picked = await openFiles();
        if (mounted && location == destination) await import(picked, snapshot);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(context.flyError(e))));
      }
    }
  }

  Future<void> import(List<XFile> files, BusinessFileSnapshot snapshot) async {
    final current = snapshot.locations[location];
    if (current?.customerId == null) return;
    await act(() async {
      final index = ref.read(businessFileIndexProvider);
      final storage = ref.read(managedFileStorageProvider);
      final repo = ref.read(managedFileRepositoryProvider);
      if (files.isEmpty) return;
      final destination = await index.ensureDestination(current!);
      var saved = 0;
      for (final source in files) {
        if (!mounted) return;
        if (storage.isManagedSourcePath(source.path)) {
          continue; // A click/native drag isn't a second import.
        }
        final prepared = await ref
            .read(mediaImportServiceProvider)
            .prepare(source);
        ImportedFile? copied;
        var committed = false;
        try {
          final input = prepared.files.single;
          copied = await storage.import(
            input.path,
            pickedFile: input,
            folderId: destination,
          );
          try {
            committed =
                await repo.commit(copied, folderId: destination) != null;
          } on DuplicateManagedFile {
            if (!mounted) return;
            final keep = await showDialog<bool>(
              context: context,
              builder: (dialog) => AlertDialog(
                title: Text(t('同名文件已存在', 'File already exists')),
                content: Text(copied!.name),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialog, false),
                    child: Text(t('跳过', 'Skip')),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(dialog, true),
                    child: Text(t('保留副本', 'Keep copy')),
                  ),
                ],
              ),
            );
            if (keep == true) {
              committed =
                  await repo.commit(
                    copied,
                    folderId: destination,
                    duplicateAction: DuplicateFileAction.keepCopy,
                  ) !=
                  null;
            }
          }
          if (committed) saved++;
        } finally {
          if (!committed && copied != null) await storage.discard(copied);
          await prepared.dispose();
        }
      }
      if (mounted && saved > 0) {
        final path = businessPath(snapshot, current);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(t('已导入 $saved 项 · $path', 'Imported $saved · $path')),
          ),
        );
      }
    });
  }

  Future<void> openFile(
    AttachmentRecord file,
    BusinessFileSnapshot snapshot,
  ) async {
    await act(() async {
      final storage = ref.read(managedFileStorageProvider);
      final path = storage.absolute(file.relativePath);
      if (!await localCopy(path, file.fileSize)) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(context.l10n.t('fileAvailabilityMissing'))),
          );
        }
        return;
      }
      final opener = ref.read(attachmentOpenerProvider);
      if (!mounted) return;
      if ((file.mimeType).startsWith('image/')) {
        final images = snapshot
            .contents(location)
            .where((f) => f.mimeType.startsWith('image/'))
            .map(
              (f) => ImageViewerItem(
                id: f.id,
                path: storage.absolute(f.relativePath),
                name: f.originalName,
              ),
            )
            .toList();
        await showDialog<void>(
          context: context,
          builder: (_) => ImageFileViewer(
            path: path,
            name: file.originalName,
            items: images,
            initialIndex: images
                .indexWhere((f) => f.id == file.id)
                .clamp(0, images.length - 1),
            onExternal: (item) => opener.open(item.path),
          ),
        );
      } else if ((file.mimeType).startsWith('video/')) {
        await showDialog<void>(
          context: context,
          builder: (_) => VideoFileViewer(
            path: path,
            name: file.originalName,
            onExternal: () => opener.open(path),
          ),
        );
      } else {
        await opener.open(path);
      }
      await ref.read(managedFileRepositoryProvider).opened(file.id);
    });
  }

  @override
  Widget build(BuildContext context) => ref
      .watch(businessFilesProvider)
      .when(
        loading: () =>
            const Center(child: CircularProgressIndicator.adaptive()),
        error: (e, _) => Center(child: Text(context.flyError(e))),
        data: (snapshot) {
          final current = snapshot.locations[location];
          final canWrite = current?.customerId != null;
          final path = <BusinessFileLocation>[];
          var cursor = location;
          final visited = <String>{};
          while (cursor != null && visited.add(cursor)) {
            final node = snapshot.locations[cursor];
            if (node == null) break;
            path.insert(0, node);
            if (cursor == scope && current?.orderId == null) break;
            cursor = node.parentId;
          }
          final term = widget.search.trim().toLowerCase();
          final folders = snapshot
              .folders(location)
              .where((f) => term.isEmpty || f.name.toLowerCase().contains(term))
              .toList();
          final files = snapshot
              .contents(location)
              .where(
                (f) =>
                    term.isEmpty || f.originalName.toLowerCase().contains(term),
              )
              .toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    TextButton.icon(
                      onPressed: () => setState(() => location = scope),
                      icon: const Icon(Icons.home_outlined, size: 17),
                      label: Text(t('主页', 'Home')),
                    ),
                    for (final node in path) ...[
                      const Text('/'),
                      TextButton(
                        onPressed:
                            (scope != null &&
                                node.id != scope &&
                                widget.orderId != null &&
                                node.orderId == null)
                            ? null
                            : () => setState(() => location = node.id),
                        child: Text(node.name),
                      ),
                    ],
                  ],
                ),
              ),
              if (!canWrite && scope == null)
                TextButton.icon(
                  icon: const Icon(Icons.drive_file_move_outlined),
                  label: Text(t('导入到客户或订单', 'Import to customer or order')),
                  onPressed: busy
                      ? null
                      : () async {
                          final target = await pickBusinessTarget(
                            context,
                            snapshot,
                          );
                          if (!mounted || target == null) return;
                          setState(() => location = target.id);
                          await pickInto(snapshot, target.id);
                        },
                ),
              if (canWrite)
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton.icon(
                      key: const ValueKey('business-new-folder'),
                      onPressed: busy ? null : () => create(snapshot),
                      icon: const Icon(
                        Icons.create_new_folder_outlined,
                        size: 18,
                      ),
                      label: Text(t('新建文件夹', 'New folder')),
                    ),
                    TextButton.icon(
                      key: const ValueKey('business-import-files'),
                      onPressed: busy
                          ? null
                          : () => pickInto(snapshot, current?.id),
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      label: Text(t('添加文件', 'Add files')),
                    ),
                    if (Platform.isIOS)
                      IconButton(
                        tooltip: t('导入照片与视频', 'Import photos and videos'),
                        icon: const Icon(
                          Icons.photo_library_outlined,
                          size: 19,
                        ),
                        onPressed: busy
                            ? null
                            : () =>
                                  pickInto(snapshot, current?.id, photos: true),
                      ),
                  ],
                ),
              if (busy) const LinearProgressIndicator(),
              Expanded(
                child: DropTarget(
                  enable: canWrite && !busy,
                  onDragEntered: (_) => setState(() => dragging = true),
                  onDragExited: (_) => setState(() => dragging = false),
                  onDragDone: (details) {
                    setState(() => dragging = false);
                    unawaited(import(details.files, snapshot));
                  },
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onSecondaryTapDown: canWrite && !busy
                        ? (event) async {
                            final value = await showMenu<String>(
                              context: context,
                              position: flyMenuAnchor(
                                context,
                                event.globalPosition,
                              ),
                              items: [
                                PopupMenuItem(
                                  value: 'new',
                                  child: Text(t('新建文件夹', 'New folder')),
                                ),
                              ],
                            );
                            if (value == 'new' && mounted) {
                              await create(snapshot);
                            }
                          }
                        : null,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: dragging
                            ? context.flyColors.selected
                            : Colors.transparent,
                      ),
                      child: folders.isEmpty && files.isEmpty
                          ? Center(
                              child: Text(
                                canWrite
                                    ? t(
                                        '拖入文件，或新建文件夹',
                                        'Drop files here or create a folder',
                                      )
                                    : t('暂无客户文件', 'No customer files yet'),
                              ),
                            )
                          : GridView.builder(
                              padding: const EdgeInsets.all(12),
                              gridDelegate:
                                  const SliverGridDelegateWithMaxCrossAxisExtent(
                                    maxCrossAxisExtent: 132,
                                    mainAxisExtent: 142,
                                    crossAxisSpacing: 12,
                                    mainAxisSpacing: 12,
                                  ),
                              itemCount: folders.length + files.length,
                              itemBuilder: (context, i) {
                                if (i < folders.length) {
                                  final folder = folders[i];
                                  return InkWell(
                                    key: ValueKey(
                                      'business-folder-${folder.id}',
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () =>
                                        setState(() => location = folder.id),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        FileFolderVisual(seed: folder.id),
                                        const SizedBox(height: 8),
                                        Text(
                                          folder.name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                        ),
                                      ],
                                    ),
                                  );
                                }
                                final file = files[i - folders.length];
                                final tile = InkWell(
                                  key: ValueKey('business-file-${file.id}'),
                                  onTap: busy
                                      ? null
                                      : () => openFile(file, snapshot),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: LocalFileVisual(
                                          file: file,
                                          child: FileThumbnailFrame(
                                            child:
                                                file.mimeType.startsWith(
                                                  'image/',
                                                )
                                                ? FileCachedThumbnail(
                                                    key: ValueKey(
                                                      '${file.id}-${file.updatedAt}-${file.relativePath}',
                                                    ),
                                                    load: () => ref
                                                        .read(
                                                          thumbnailCacheProvider,
                                                        )
                                                        .get(file),
                                                    fallback: const Icon(
                                                      Icons.image_outlined,
                                                    ),
                                                  )
                                                : FileDocumentVisual(
                                                    extension: file.originalName
                                                        .split('.')
                                                        .last
                                                        .toUpperCase(),
                                                  ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      FileNameLabel(
                                        name: file.displayName.isEmpty
                                            ? file.originalName
                                            : file.displayName,
                                      ),
                                    ],
                                  ),
                                );
                                return Platform.isWindows
                                    ? DesktopFileDragArea(
                                        onDragStart: () => unawaited(
                                          act(() async {
                                            final path = ref
                                                .read(
                                                  managedFileStorageProvider,
                                                )
                                                .absolute(file.relativePath);
                                            if (!await File(path).exists()) {
                                              throw const FileSystemException(
                                                'file_not_available_locally',
                                              );
                                            }
                                            await PlatformFileTransfer().drag(
                                              path,
                                            );
                                          }),
                                        ),
                                        child: tile,
                                      )
                                    : tile;
                              },
                            ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
}
