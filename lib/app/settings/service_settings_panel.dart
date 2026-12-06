import 'dart:io';

import '../../l10n/fly_localizations.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/local_service/desktop_service_controller.dart';
import '../../core/storage/data_paths.dart';
import '../../core/storage/data_root_providers.dart';
import 'browser_access_panel.dart';

class ServiceSettingsPanel extends ConsumerStatefulWidget {
  const ServiceSettingsPanel({super.key});
  @override
  ConsumerState<ServiceSettingsPanel> createState() =>
      _ServiceSettingsPanelState();
}

class _ServiceSettingsPanelState extends ConsumerState<ServiceSettingsPanel> {
  Future<Map<String, int>>? _usage;
  String? _error;
  @override
  Widget build(BuildContext context) {
    final controller = ref.watch(desktopServiceProvider);
    final root = ref.watch(dataRootPathProvider);
    if (controller == null) return Text(context.systemCopy('后台服务尚未接入当前运行环境。'));
    _usage ??= root == null ? Future.value({}) : DataPaths(root).usage();
    Future<void> run(Future<void> Function() action) async {
      try {
        await action();
        if (mounted) setState(() => _error = null);
      } catch (_) {
        if (mounted) setState(() => _error = '操作未完成，请检查数据目录、权限和服务状态后重试。');
      }
    }

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              controller.connected
                  ? Icons.check_circle_outline
                  : Icons.error_outline,
              color: controller.connected
                  ? Colors.green
                  : Theme.of(context).colorScheme.error,
            ),
            title: Text(controller.connected ? '后台服务运行中' : '后台服务已断开'),
            subtitle: Text(context.systemCopy('只允许经过认证的本机访问，不向局域网开放业务接口。')),
          ),
          if (controller.automaticBackupState != null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.backup_outlined),
              title: Text(context.l10n.isZh ? '自动备份' : 'Automatic backup'),
              subtitle: Text(switch (controller.automaticBackupState) {
                'queued' || 'snapshot' || 'files' =>
                  context.l10n.isZh
                      ? '后台分批备份中，可继续工作'
                      : 'Backing up in batches; you can keep working',
                'disabled' =>
                  context.l10n.isZh ? '自动备份已关闭' : 'Automatic backup is off',
                'succeeded' || 'not_due' =>
                  context.l10n.isZh ? '今日备份已完成' : 'Today’s backup is complete',
                'failed' =>
                  controller.automaticBackupError == 'backup_source_unavailable'
                      ? (context.l10n.isZh
                            ? '部分文件尚未在本机可用，保留原备份；请检查文件下载后重试'
                            : 'Some files are unavailable locally; the previous backup is kept. Check downloads and retry.')
                      : (context.l10n.isZh
                            ? '备份未完成，原备份已保留；请检查文件或存储空间'
                            : 'Backup incomplete; the previous backup is kept. Check files and disk space.'),
                _ => context.l10n.isZh ? '等待空闲时段' : 'Waiting for idle time',
              }),
            ),
          if (controller.error != null) Text(controller.error!),
          if (controller.startupError != null) Text(controller.startupError!),
          if (_error != null)
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          Wrap(
            spacing: 12,
            children: [
              OutlinedButton(
                onPressed: controller.busy
                    ? null
                    : () => run(controller.refresh),
                child: Text(context.systemCopy('检查状态')),
              ),
              FilledButton(
                onPressed: controller.busy
                    ? null
                    : () => run(controller.reconnect),
                child: Text(context.systemCopy('重新连接 / 启动')),
              ),
              TextButton(
                onPressed: controller.busy || !controller.connected
                    ? null
                    : () => run(() async {
                        final confirmed = await showDialog<bool>(
                          context: context,
                          builder: (context) => AlertDialog(
                            title: Text(context.systemCopy('停止后台服务？')),
                            content: Text(
                              context.systemCopy(
                                '停止后业务操作将暂停，重新连接即可继续。请先保存当前编辑。',
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(context, false),
                                child: Text(context.systemCopy('取消')),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.pop(context, true),
                                child: Text(context.systemCopy('停止')),
                              ),
                            ],
                          ),
                        );
                        if (confirmed == true) await controller.stop();
                      }),
                child: Text(context.systemCopy('停止服务')),
              ),
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.systemCopy('关闭窗口后继续运行')),
            subtitle: Text(context.systemCopy('关闭后保留本机后台服务；下次打开复用同一服务。')),
            value: controller.preferences.keepRunning,
            onChanged: (value) =>
                run(() => controller.setPreferences(keepRunning: value)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(context.systemCopy('登录系统后启动后台服务')),
            subtitle: Text(context.systemCopy('默认开启，仅当前用户登录后启动；可随时关闭。')),
            value: controller.preferences.loginStartup,
            onChanged: (value) =>
                run(() => controller.setPreferences(loginStartup: value)),
          ),
          TextButton(
            onPressed: controller.busy
                ? null
                : () => run(() async {
                    final result = await controller.client.request(
                      'GET',
                      '/internal/integrity',
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            result['ok'] == true
                                ? '数据库完整性检查通过'
                                : '数据库检查未通过，请先保留现有数据并恢复已验证的备份。',
                          ),
                        ),
                      );
                    }
                  }),
            child: Text(context.systemCopy('检查数据库完整性')),
          ),
          if (Platform.isWindows) BrowserAccessPanel(client: controller.client),
          const Divider(),
          Text(
            context.systemCopy('当前业务数据位置'),
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          SelectableText(root ?? '未配置'),
          TextButton(
            onPressed: () => run(() async {
              await ref.read(dataRootActionsProvider)?.open();
            }),
            child: Text(context.systemCopy('打开数据目录')),
          ),
          FutureBuilder<Map<String, int>>(
            future: _usage,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Text(context.systemCopy('无法统计占用空间，请检查目录权限。'));
              }
              if (!snapshot.hasData) {
                return Text(context.systemCopy('正在统计数据占用…'));
              }
              return Wrap(
                spacing: 18,
                runSpacing: 8,
                children: [
                  for (final entry in snapshot.data!.entries)
                    Text(
                      '${entry.key}  ${(entry.value / 1024 / 1024).toStringAsFixed(1)} MB',
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Text(
            context.systemCopy(
              '目录迁移请使用“文件与存储”；完整备份和恢复请使用“数据与备份”。数据库备份不包含图片和附件实体。',
            ),
          ),
          TextButton(
            onPressed: () => run(() async {
              await controller.backup(true);
            }),
            child: Text(context.systemCopy('仅备份数据库')),
          ),
        ],
      ),
    );
  }
}
