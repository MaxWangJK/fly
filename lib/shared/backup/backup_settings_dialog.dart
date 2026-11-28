import '../../l10n/service_error_copy.dart';

import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/data_root_providers.dart';
import '../../core/storage/data_root_service.dart';
import '../design_system/design_tokens.dart';
import '../design_system/responsive_layout.dart';
import 'backup_providers.dart';
import 'backup_service.dart';
import '../../l10n/fly_localizations.dart';
import '../../l10n/settings_copy.dart';

class BackupSettingsDialog extends ConsumerStatefulWidget {
  const BackupSettingsDialog({this.embedded = false, super.key});
  final bool embedded;

  @override
  ConsumerState<BackupSettingsDialog> createState() =>
      _BackupSettingsDialogState();
}

class _BackupSettingsDialogState extends ConsumerState<BackupSettingsDialog> {
  String tr(String value) =>
      context.l10n.isZh ? value : settingsEnglish[value] ?? value;
  BackupSettings? _settings;
  bool _busy = false;
  String? _message;
  List<File> _files = [];
  Map<String, int> _sizes = {};

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final value = await ref.read(backupServiceProvider).loadSettings();
    final files = await ref.read(backupServiceProvider).listBackups();
    final sizes = <String, int>{};
    for (final file in files) {
      try {
        sizes[file.path] = await file.length();
      } catch (_) {
        /* Another window may delete a recovery point. */
      }
    }
    if (mounted) {
      setState(() {
        _settings = value;
        _files = files.where((file) => sizes.containsKey(file.path)).toList();
        _sizes = sizes;
      });
    }
  }

  Future<void> _save(BackupSettings value) async {
    setState(() => _settings = value);
    await ref.read(backupServiceProvider).saveSettings(value);
  }

  Future<void> _chooseDirectory() async {
    final root = ref.read(dataRootPathProvider);
    final selected = await getDirectoryPath(
      initialDirectory: _settings?.directory ?? root,
      confirmButtonText: tr('使用此位置'),
    );
    if (selected != null) await _save(_settings!.copyWith(directory: selected));
  }

  Future<void> _backupNow() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final coordinated = ref.read(backupRuntimeActionsProvider)?.createBackup;
      final path = coordinated != null
          ? await coordinated(databaseOnly: false)
          : (await ref
                    .read(backupServiceProvider)
                    .createBackup(directory: _settings?.directory))
                .path;
      if (mounted) setState(() => _message = '${tr('备份成功')}: $path');
    } on Object catch (error) {
      if (mounted) {
        setState(() => _message = '${tr('备份失败')}: ${context.flyError(error)}');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openBackupFolder() async {
    final root = ref.read(dataRootPathProvider);
    if (root == null) return;
    await FlyDataRootService().openInFileManager(
      _settings?.directory ?? p.join(root, 'backups'),
    );
  }

  Future<void> _deleteBackup(File file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.systemCopy('永久删除这份备份？')),
        content: Text(p.basename(file.path)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.systemCopy('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.systemCopy('删除备份')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(backupServiceProvider).deleteBackup(file.path);
      await _load();
    } catch (_) {
      if (mounted) setState(() => _message = '删除未完成，请刷新备份列表后重试。');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore() async {
    const group = XTypeGroup(label: 'Fly backup', extensions: ['zip', 'db']);
    final file = await openFile(acceptedTypeGroups: const [group]);
    if (file == null) return;
    await _restorePath(file.path);
  }

  Future<void> _restorePath(String path) async {
    if (!mounted) return;
    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(tr('恢复 Fly 备份？')),
            content: Text(
              tr(
                '恢复备份将替换当前 Fly 数据。当前数据会先自动创建一份 PreRestore 安全备份；验证或恢复失败时不会覆盖当前数据。',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(tr('取消')),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(tr('继续恢复')),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    setState(() {
      _busy = true;
      _message = tr('正在验证并安全恢复…');
    });
    final error = await ref
        .read(backupRuntimeActionsProvider)
        ?.restoreFrom(path);
    if (mounted) {
      setState(() {
        _busy = false;
        _message = error == null
            ? tr('恢复完成')
            : '${tr('恢复失败')}: ${context.flyError(error)}';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    final dialog = AlertDialog(
      scrollable: true,
      title: Text(tr('数据备份')),
      content: SizedBox(
        width: 480,
        child: settings == null
            ? const Center(child: CircularProgressIndicator.adaptive())
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!isMobilePlatform)
                    SwitchListTile.adaptive(
                      key: const ValueKey('automatic-backup-toggle'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr('每日自动备份')),
                      subtitle: Text(
                        context.l10n.isZh ? '启动至少 5 分钟且连续空闲 90 秒后，后台备份一次' : 'Back up after at least 5 minutes and 90 seconds of inactivity',
                      ),
                      value: settings.enabled,
                      onChanged: _busy
                          ? null
                          : (value) => _save(settings.copyWith(enabled: value)),
                    ),
                  if (isMobilePlatform)
                    Text(
                      context.l10n.isZh ? '手机不执行自动备份，可通过本地同步将数据保存到电脑。' : 'Automatic backup is disabled on phones. Use local sync to keep a copy on your computer.',
                    ),
                  const SizedBox(height: FlySpacing.xs),
                  Row(
                    children: [
                      Expanded(child: Text(tr('保留时间'))),
                      SegmentedButton<int>(
                        key: const ValueKey('backup-retention'),
                        segments: [
                          ButtonSegment(value: 7, label: Text(tr('7天'))),
                          ButtonSegment(value: 30, label: Text(tr('30天'))),
                        ],
                        selected: {settings.retentionDays},
                        showSelectedIcon: false,
                        onSelectionChanged: _busy
                            ? null
                            : (values) => _save(
                                settings.copyWith(retentionDays: values.first),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: FlySpacing.md),
                  Row(
                    children: [
                      Expanded(child: Text(context.systemCopy('最多保留份数'))),
                      DropdownButton<int>(
                        value: settings.maximumCount,
                        items:
                            ({7, 30, 90, settings.maximumCount}.toList()
                                  ..sort())
                                .map(
                                  (n) => DropdownMenuItem(
                                    value: n,
                                    child: Text(
                                      context.l10n.systemFormat('{count} 份', {
                                        'count': n,
                                      }),
                                    ),
                                  ),
                                )
                                .toList(),
                        onChanged: _busy
                            ? null
                            : (n) => _save(settings.copyWith(maximumCount: n)),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(child: Text(context.systemCopy('备份空间上限'))),
                      DropdownButton<int>(
                        value: settings.maximumBytes,
                        items:
                            ({
                                    1,
                                    5,
                                    20,
                                  }.map((n) => n * 1024 * 1024 * 1024).toSet()
                                  ..add(settings.maximumBytes))
                                .map(
                                  (n) => DropdownMenuItem(
                                    value: n,
                                    child: Text(
                                      '${(n / 1024 / 1024 / 1024).toStringAsFixed(0)} GB',
                                    ),
                                  ),
                                )
                                .toList(),
                        onChanged: _busy
                            ? null
                            : (n) => _save(settings.copyWith(maximumBytes: n)),
                      ),
                    ],
                  ),
                  Text(
                    context.systemCopy(
                      '空间统计包含共享媒体对象；最新备份和升级/恢复前的安全备份不会为了限额而被自动删除。',
                    ),
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: FlySpacing.md),
                  Text(
                    tr(
                      '库文件采用增量备份。迁移或复制备份时，请同时保留 ZIP 和同目录的 .fly-file-objects 文件夹。',
                    ),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: FlySpacing.md),
                  Text(
                    tr('备份位置'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          settings.directory ?? 'FlyData\\backups',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      TextButton(
                        onPressed: _busy ? null : _chooseDirectory,
                        child: Text(tr('修改')),
                      ),
                    ],
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: FlySpacing.sm),
                    Text(
                      _message!,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(
                      context.l10n.systemFormat('备份文件（{count}）', {
                        'count': _files.length,
                      }),
                    ),
                    children: [
                      if (_files.isEmpty) Text(context.systemCopy('暂无备份。')),
                      for (final file in _files)
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            p.basename(file.path),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${((_sizes[file.path] ?? 0) / 1024 / 1024).toStringAsFixed(1)} MB',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: context.systemCopy('恢复此备份'),
                                onPressed: _busy
                                    ? null
                                    : () => _restorePath(file.path),
                                icon: const Icon(Icons.restore, size: 20),
                              ),
                              IconButton(
                                tooltip: context.systemCopy('删除此备份'),
                                onPressed: _busy
                                    ? null
                                    : () => _deleteBackup(file),
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : _openBackupFolder,
          child: Text(tr('打开文件夹')),
        ),
        TextButton(onPressed: _busy ? null : _restore, child: Text(tr('恢复备份'))),
        FilledButton.icon(
          key: const ValueKey('backup-now'),
          onPressed: _busy ? null : _backupNow,
          icon: const Icon(Icons.backup_outlined, size: 16),
          label: Text(tr('立即备份')),
        ),
        if (!widget.embedded)
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: Text(tr('关闭')),
          ),
      ],
    );
    return widget.embedded
        ? Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              dialog.content!,
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, children: dialog.actions!),
            ],
          )
        : dialog;
  }
}
