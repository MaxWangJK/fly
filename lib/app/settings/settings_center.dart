import 'workspace_preferences.dart';
import '../../features/account/presentation/my_settings_panel.dart';
import 'service_settings_panel.dart';
import '../../features/ai/presentation/ai_settings.dart';
import '../../l10n/service_error_copy.dart';

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/database/app_database.dart';
import '../../config/feature_flags.dart';
import '../../config/app_version.dart';
import '../../core/updates/update_widgets.dart';
import '../../l10n/fly_localizations.dart';
import '../../l10n/settings_copy.dart';
import '../../core/storage/data_root_providers.dart';
import '../../features/tasks/presentation/task_providers.dart';
import '../../features/customers/import/customer_import_dialog.dart';
import '../../features/knowledge/presentation/fly_book_providers.dart';
import '../../shared/design_system/fly_color_scheme.dart';
import '../../shared/design_system/responsive_layout.dart';
import '../../shared/backup/backup_settings_dialog.dart';
import '../../shared/notifications/reminder_settings_dialog.dart';
import '../../shared/export/fly_excel_export_service.dart';
import 'navigation_settings.dart';
import '../../features/sync/presentation/sync_settings_panel.dart';

class SettingsCenter extends ConsumerStatefulWidget {
  const SettingsCenter({this.initialCategory, super.key});
  final String? initialCategory;
  @override
  ConsumerState<SettingsCenter> createState() => _SettingsCenterState();
}

class _SettingsCenterState extends ConsumerState<SettingsCenter> {
  String tr(String value) =>
      context.l10n.isZh ? value : settingsEnglish[value] ?? value;
  static const appVersion = flyAppVersion;
  static const categories = [
    '我的',
    '常规',
    '外观',
    '导航',
    '提醒',
    '数据与备份',
    '文件与存储',
    '导入与导出',
    if (enableKnowledgeHub) '资料库',
    '同步',
    '关于',
    '后台服务',
    'AI',
  ];
  int selected = 0;
  bool mobileCategoryOpen = false;
  bool busy = false;
  String? error;
  String? knowledgeImportSummary;
  @override
  void initState() {
    super.initState();
    final initial = categories.indexOf(widget.initialCategory ?? '');
    if (initial >= 0 &&
        !(isMobilePlatform && categories[initial] == '导入与导出') &&
        !(categories[initial] == '资料库' &&
            (isMobilePlatform ||
                !ref
                    .read(navigationSettingsProvider)
                    .value
                    .knowledgeVisible))) {
      selected = initial;
      mobileCategoryOpen = true;
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) {
        setState(() => error = '${tr('操作失败')}: ${context.flyError(e)}');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _save(String key, String value, VoidCallback apply) =>
      _run(() async {
        await ref
            .read(databaseProvider)
            .into(ref.read(databaseProvider).appSettings)
            .insertOnConflictUpdate(
              AppSettingsCompanion.insert(
                key: key,
                value: value,
                updatedAt: DateTime.now(),
              ),
            );
        apply();
      });
  Widget _heading(String title) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Text(
      tr(title),
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    ),
  );
  Widget _row(String title, String subtitle, {Widget? control}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(title)),
              if (subtitle.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    tr(subtitle),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        ),
        if (control != null) ...[const SizedBox(width: 12), control],
      ],
    ),
  );
  @override
  Widget build(BuildContext context) {
    final compact = useCompactLayout(context);
    Widget bodyFor(bool stacked) => Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Row(
            children: [
              if (stacked && mobileCategoryOpen)
                IconButton(
                  key: const ValueKey('settings-back'),
                  tooltip: tr('设置'),
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          mobileCategoryOpen = false;
                          error = null;
                        }),
                  icon: const Icon(Icons.arrow_back),
                ),
              Expanded(
                child: Text(
                  stacked && mobileCategoryOpen
                      ? tr(categories[selected])
                      : tr('设置'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: tr('关闭设置'),
                onPressed: busy ? null : () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: LayoutBuilder(
            builder: (context, bounds) {
              final content = SingleChildScrollView(
                key: ValueKey('settings-content-$selected'),
                padding: EdgeInsets.all(compact ? 16 : 24),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 740),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (!stacked)
                          Text(
                            tr(categories[selected]),
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        if (error != null)
                          Text(
                            error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ..._content(),
                      ],
                    ),
                  ),
                ),
              );
              Widget categoriesList() => ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  for (var i = 0; i < categories.length; i++)
                    if ((categories[i] != '资料库' ||
                            (!isMobilePlatform &&
                                ref
                                    .watch(navigationSettingsProvider)
                                    .value
                                    .knowledgeVisible)) &&
                        (categories[i] != '导入与导出' || !isMobilePlatform) &&
                        (!{'后台服务', 'AI'}.contains(categories[i]) ||
                            !isMobilePlatform))
                      ListTile(
                        key: ValueKey('settings-category-$i'),
                        leading: Icon(_categoryIcon(categories[i])),
                        title: Text(tr(categories[i])),
                        selected: !stacked && selected == i,
                        trailing: stacked
                            ? const Icon(Icons.chevron_right)
                            : null,
                        selectedTileColor: Theme.of(context).colorScheme.primary
                            .withValues(alpha: .09),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        onTap: busy
                            ? null
                            : () => setState(() {
                                selected = i;
                                mobileCategoryOpen = true;
                                error = null;
                              }),
                      ),
                ],
              );
              if (stacked) {
                return mobileCategoryOpen ? content : categoriesList();
              }
              return Row(
                children: [
                  SizedBox(width: 210, child: categoriesList()),
                  const VerticalDivider(width: 1),
                  Expanded(child: content),
                ],
              );
            },
          ),
        ),
      ],
    );
    final body = LayoutBuilder(
      builder: (context, bounds) => bodyFor(compact || bounds.maxWidth < 680),
    );
    if (compact) {
      return Dialog.fullscreen(
        key: const ValueKey('settings-center'),
        child: SafeArea(child: body),
      );
    }
    return Dialog(
      key: const ValueKey('settings-center'),
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: Theme.of(context).colorScheme.surface,
      child: SizedBox(width: 1050, height: 740, child: body),
    );
  }

  IconData _categoryIcon(String category) => switch (category) {
    '我的' => Icons.person_outline,
    '常规' => Icons.tune,
    '外观' => Icons.palette_outlined,
    '导航' => Icons.explore_outlined,
    '提醒' => Icons.notifications_outlined,
    '数据与备份' => Icons.backup_outlined,
    '文件与存储' => Icons.folder_outlined,
    '导入与导出' => Icons.import_export,
    '资料库' => Icons.menu_book_outlined,
    '同步' => Icons.sync,
    _ => Icons.info_outline,
  };

  List<Widget> _content() {
    if (categories[selected] == 'AI') return [const AiSettings()];
    if (categories[selected] == '后台服务') return [const ServiceSettingsPanel()];
    if (categories[selected] == '我的') return [const MySettingsPanel()];
    if (categories[selected] == '同步') {
      return [const SyncSettingsPanel()];
    }
    final nav = ref.watch(navigationSettingsProvider);
    final root = ref.watch(dataRootPathProvider);
    final contentIndex = selected - 1;
    switch (!enableKnowledgeHub && contentIndex >= 7
        ? contentIndex + 1
        : contentIndex) {
      case 0:
        return [
          _heading('语言'),
          _row(
            '界面语言',
            '',
            control: DropdownButton<String>(
              value: ref.watch(localeProvider).languageCode,
              items: [
                DropdownMenuItem(
                  value: 'zh',
                  child: Text(context.systemCopy('简体中文')),
                ),
                DropdownMenuItem(value: 'en', child: Text('English')),
              ],
              onChanged: busy
                  ? null
                  : (v) => _save(
                      'locale',
                      v!,
                      () => ref.read(localeProvider.notifier).state = Locale(v),
                    ),
            ),
          ),
          const Divider(),
          _heading('启动行为'),
          _row('默认启动页面', _startupLabel(nav.value)),
          Text(
            tr('按导航显隐设置选择：Dashboard → 客户今天 → 任务今天。'),
            style: const TextStyle(fontSize: 12),
          ),
        ];
      case 1:
        return [
          _heading('显示模式'),
          _row(
            '主题',
            '保留当前配色方案',
            control: DropdownButton<ThemeMode>(
              value: ref.watch(themeModeProvider),
              items: [
                DropdownMenuItem(
                  value: ThemeMode.system,
                  child: Text(tr('跟随系统')),
                ),
                DropdownMenuItem(value: ThemeMode.light, child: Text(tr('浅色'))),
                DropdownMenuItem(value: ThemeMode.dark, child: Text(tr('深色'))),
              ],
              onChanged: busy
                  ? null
                  : (v) => _save(
                      'themeMode',
                      v!.name,
                      () => ref.read(themeModeProvider.notifier).state = v,
                    ),
            ),
          ),
          const Divider(),
          _heading('配色方案'),
          _paletteChooser(),
        ];
      case 2:
        return [
          _heading('一级模块'),
          if (!isMobilePlatform)
            SwitchListTile(
              key: const ValueKey('dashboard-visible'),
              contentPadding: EdgeInsets.zero,
              title: Text(tr('显示 Dashboard')),
              value: nav.value.dashboardVisible,
              onChanged: nav.saving || !nav.loaded
                  ? null
                  : (v) => nav.update(nav.value.copyWith(dashboardVisible: v)),
            ),
          const Divider(),
          SwitchListTile(
            key: const ValueKey('crm-visible'),
            contentPadding: EdgeInsets.zero,
            title: Text(tr('显示客户与订单')),
            subtitle: Text(tr('客户和订单联动；隐藏不会删除任何业务数据')),
            value: nav.value.crmVisible,
            onChanged: nav.saving || !nav.loaded
                ? null
                : (v) => nav.update(nav.value.copyWith(crmVisible: v)),
          ),
          if (!isMobilePlatform)
            SwitchListTile(
              key: const ValueKey('tools-visible'),
              contentPadding: EdgeInsets.zero,
              title: Text(context.l10n.isZh ? '显示工具' : 'Show tools'),
              value: nav.value.toolsVisible,
              onChanged: nav.saving || !nav.loaded
                  ? null
                  : (v) => nav.update(nav.value.copyWith(toolsVisible: v)),
            ),
          if (!isMobilePlatform)
            SwitchListTile(
              key: const ValueKey('knowledge-visible'),
              contentPadding: EdgeInsets.zero,
              title: Text(context.l10n.isZh ? '显示资料库' : 'Show library'),
              subtitle: Text(
                context.l10n.isZh ? '默认隐藏，开启后显示已有书籍和阅读记录' : 'Hidden by default; enable to access your books and reading history',
              ),
              value: nav.value.knowledgeVisible,
              onChanged: nav.saving || !nav.loaded
                  ? null
                  : (v) => nav.update(nav.value.copyWith(knowledgeVisible: v)),
            ),
          if (!isMobilePlatform) ...[
            const Divider(),
            _heading('任务附加功能'),
            SwitchListTile(
              key: const ValueKey('family-finance-visible'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                context.l10n.isZh ? '显示家庭财务' : 'Show family finances',
              ),
              subtitle: Text(
                context.l10n.isZh ? '仅电脑端；本机账本纳入电脑备份，不参与设备同步' : 'Desktop only; local ledger included in backups, never device sync',
              ),
              value: nav.value.familyFinanceVisible,
              onChanged: nav.saving || !nav.loaded
                  ? null
                  : (v) =>
                        nav.update(nav.value.copyWith(familyFinanceVisible: v)),
            ),
            SwitchListTile(
              key: const ValueKey('task-focus-visible'),
              contentPadding: EdgeInsets.zero,
              title: Text(context.l10n.isZh ? '显示我的聚焦' : 'Show My Focus'),
              subtitle: Text(
                context.l10n.isZh
                    ? '默认隐藏，原有聚焦、座右铭及历史记录保留'
                    : 'Hidden by default; existing focus and history retained',
              ),
              value: nav.value.focusVisible,
              onChanged: nav.saving || !nav.loaded
                  ? null
                  : (v) => nav.update(nav.value.copyWith(focusVisible: v)),
            ),
          ],
          if (nav.error != null)
            Text(
              nav.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          const Divider(),
          _row(
            '始终显示',
            context.l10n.isZh
                ? '任务、日历、四象限、文件与设置'
                : 'Tasks, Calendar, Matrix, Files and Settings',
          ),
          _heading('启动页面'),
          _row('当前默认', _startupLabel(nav.value)),
        ];
      case 3:
        return [
          const SizedBox(height: 12),
          const ReminderSettingsDialog(embedded: true),
        ];
      case 4:
        return [
          const SizedBox(height: 12),
          if (isMobilePlatform)
            Text(
              context.l10n.isZh ? '手机不执行备份。可通过本地同步将数据和文件传到电脑，由电脑进行备份。' : 'Backups run on your computer. Use local sync to transfer phone data and files to it.',
            )
          else if (root != null)
            const BackupSettingsDialog(embedded: true)
          else
            Text(tr('数据目录尚未初始化，请在正式桌面环境中配置后使用备份。')),
        ];
      case 5:
        return [
          _heading('本地数据'),
          _row('FlyData', root ?? '未配置'),
          _row(
            '附件位置',
            root == null
                ? '未配置'
                : '${p.join(root, 'attachments')}\n${p.join(root, 'customers')}\n${p.join(root, 'orders')}',
          ),
          const Divider(),
          Wrap(
            spacing: 12,
            children: [
              TextButton(
                onPressed: root == null || busy
                    ? null
                    : () => _run(() async {
                        await ref.read(dataRootActionsProvider)?.open();
                      }),
                child: Text(tr('打开数据目录')),
              ),
              TextButton(
                onPressed: root == null || busy
                    ? null
                    : () => _run(_changeData),
                child: Text(tr('更改并迁移数据目录')),
              ),
            ],
          ),
          Text(
            tr('迁移会复制并校验数据库和附件，成功后再切换；不会仅更改路径。'),
            style: const TextStyle(fontSize: 12),
          ),
        ];
      case 6:
        return [
          _heading('Excel 导出'),
          _row(
            '全部客户与订单',
            '导出工作簿；附件实体文件不包含在 Excel 中',
            control: TextButton(
              onPressed: busy ? null : () => _run(_export),
              child: Text(tr('导出 Excel')),
            ),
          ),
          const Divider(),
          _heading('Excel 导入'),
          _row(
            '客户导入',
            '选择工作簿、预览与处理重复客户',
            control: TextButton(
              onPressed: () => showDialog<Object?>(
                context: context,
                builder: (_) => const CustomerImportDialog(),
              ),
              child: Text(tr('导入客户')),
            ),
          ),
        ];
      case 7:
        final books = ref.watch(flyBooksProvider);
        return [
          _heading(context.l10n.t('knowledgeHub')),
          _row(
            context.l10n.isZh ? '已导入书籍' : 'Imported books',
            books.when(
              data: (value) => '${value.length}',
              loading: () => '…',
              error: (_, _) => '—',
            ),
          ),
          _row(
            context.l10n.isZh ? '书籍阅读' : 'Book reading',
            context.l10n.isZh ? '在资料库页面导入 .fly 书籍，查看阅读进度和历史。私人笔记数据保留，入口暂时隐藏。' : 'Import .fly books from the library. Progress and history are saved locally. Personal notes are retained with their entry hidden.',
          ),
        ];
      default:
        return [
          _heading('Fly'),
          _row('版本', appVersion),
          const UpdateSettingsPanel(),
          _row('数据版本', '${ref.read(databaseProvider).schemaVersion}'),
          const Divider(),
          _row(
            '授权信息',
            enableLocalLicense ? '本地授权已启用；有效期以激活界面为准' : '内部开发版：本地授权未启用',
          ),
          TextButton(
            onPressed: () => showLicensePage(
              context: context,
              applicationName: 'Fly',
              applicationVersion: appVersion,
            ),
            child: Text(tr('第三方组件许可')),
          ),
        ];
    }
  }

  Widget _paletteChooser() {
    final selectedPalette = ref.watch(flyPaletteProvider);
    return LayoutBuilder(
      builder: (context, bounds) {
        final columns = bounds.maxWidth >= 680
            ? 3
            : bounds.maxWidth >= 420
            ? 2
            : 1;
        const gap = 12.0;
        final width = (bounds.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            SizedBox(
              width: bounds.maxWidth,
              child: SwitchListTile(
                title: Text(context.l10n.t('compactLists')),
                subtitle: Text(context.l10n.t('compactListsHint')),
                value: ref.watch(workspacePreferencesProvider).compactRows,
                onChanged: (value) => ref
                    .read(workspacePreferencesProvider)
                    .update(compact: value),
              ),
            ),
            for (final palette in FlyPaletteId.values)
              SizedBox(
                width: width,
                child: Semantics(
                  button: true,
                  selected: selectedPalette == palette,
                  child: Material(
                    color: selectedPalette == palette
                        ? context.flyColors.selected
                        : context.flyColors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: selectedPalette == palette
                            ? context.flyColors.accent
                            : context.flyColors.divider,
                        width: selectedPalette == palette ? 1.5 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      key: ValueKey('palette-${palette.name}'),
                      onTap: busy
                          ? null
                          : () => _save(
                              'colorPalette',
                              palette.name,
                              () =>
                                  ref.read(flyPaletteProvider.notifier).state =
                                      palette,
                            ),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _PalettePreview(
                              FlyColorScheme.resolve(palette, Brightness.light),
                            ),
                            const SizedBox(height: 9),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    tr(palette.label),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelLarge,
                                  ),
                                ),
                                if (selectedPalette == palette)
                                  Icon(
                                    Icons.check_circle_rounded,
                                    size: 17,
                                    color: context.flyColors.accent,
                                  ),
                              ],
                            ),
                            Text(
                              tr(switch (palette) {
                                FlyPaletteId.flyDefault => context.l10n.t(
                                  'calmPaletteDescription',
                                ),
                                FlyPaletteId.sageMist => '青绿灰与雾蓝',
                                FlyPaletteId.warmSand => '暖调沙色',
                                FlyPaletteId.ocean => '清透海蓝',
                                FlyPaletteId.forest => '自然森林',
                                FlyPaletteId.clarity => '灰白与深紫',
                                FlyPaletteId.mintCloud => '冷白与薄荷',
                              }),
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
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

  String _startupLabel(NavigationSettings value) => value.dashboardVisible
      ? 'Dashboard'
      : value.crmVisible
      ? tr('客户 → 今天')
      : tr('任务 → 今天');
  Future<void> _changeData() async {
    final root = ref.read(dataRootPathProvider);
    final actions = ref.read(dataRootActionsProvider);
    if (root == null || actions == null) return;
    final path = await getDirectoryPath(
      initialDirectory: root,
      confirmButtonText: tr('迁移到这里'),
    );
    if (path == null || path == root || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('迁移 Fly 数据目录？')),
        content: Text(
          '${tr('复制并校验全部数据到：')}\n$path\n${tr('新目录必须为空，失败时仍使用当前目录。')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(tr('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('迁移')),
          ),
        ],
      ),
    );
    if (confirmed == true) await actions.changeTo(path);
  }

  Future<void> _export() async {
    final location = await getSaveLocation(
      suggestedName: 'Fly-${tr('全部客户与订单')}.xlsx',
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Excel', extensions: ['xlsx']),
      ],
    );
    if (location == null) return;
    final bytes = await FlyExcelExportService(ref.read(databaseProvider))
        .buildWorkbook();
    await File(location.path).writeAsBytes(bytes, flush: true);
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(tr('Excel 已导出'))));
    }
  }
}

class _PalettePreview extends StatelessWidget {
  const _PalettePreview(this.colors);

  final FlyColorScheme colors;

  @override
  Widget build(BuildContext context) => Container(
    height: 68,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: colors.divider),
    ),
    clipBehavior: Clip.antiAlias,
    child: Row(
      children: [
        SizedBox(width: 17, child: ColoredBox(color: colors.primaryRail)),
        SizedBox(width: 42, child: ColoredBox(color: colors.secondarySidebar)),
        Expanded(
          child: ColoredBox(
            color: colors.canvas,
            child: Padding(
              padding: const EdgeInsets.all(7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 50,
                    height: 7,
                    decoration: BoxDecoration(
                      color: colors.accent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(height: 7),
                  Expanded(
                    child: Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: ColoredBox(color: colors.surface),
                        ),
                        const SizedBox(width: 5),
                        Expanded(
                          flex: 2,
                          child: ColoredBox(color: colors.selected),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
