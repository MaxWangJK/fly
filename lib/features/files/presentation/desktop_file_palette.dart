import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/settings/navigation_settings.dart';
import '../../../l10n/fly_localizations.dart';
import 'files_workspace.dart';

/// Uses the existing local workspace and OS file drag. No browser file copy.
class DesktopFilePaletteHost extends ConsumerStatefulWidget {
  const DesktopFilePaletteHost({
    required this.navigatorKey,
    required this.child,
    super.key,
  });
  final GlobalKey<NavigatorState> navigatorKey;
  final Widget child;
  @override
  ConsumerState<DesktopFilePaletteHost> createState() =>
      _DesktopFilePaletteHostState();
}

class _DesktopFilePaletteHostState
    extends ConsumerState<DesktopFilePaletteHost> {
  static const channel = MethodChannel('fly/file_palette');
  bool _opening = false;
  BuildContext? _paletteContext;
  @override
  void initState() {
    super.initState();
    if (!Platform.isWindows) return;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'open') {
        await channel.invokeMethod<bool>('consumeOpen');
        unawaited(_open());
      }
      if (call.method == 'close') {
        final context = _paletteContext;
        if (context != null && context.mounted) Navigator.of(context).pop();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        if (await channel.invokeMethod<bool>('consumeOpen') == true) {
          await _open();
        }
      } on MissingPluginException {
        /* Widget tests and other native runners. */
      }
    });
  }

  Future<void> _open() async {
    if (_opening || !mounted) return;
    _opening = true;
    try {
      await ref.read(navigationSettingsProvider).ready;
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      final context = widget.navigatorKey.currentState?.overlay?.context;
      if (context == null || !context.mounted) return;
      await channel.invokeMethod<void>('show');
      if (!context.mounted) return;
      await showGeneralDialog<void>(
        context: context,
        barrierDismissible: false,
        pageBuilder: (dialog, _, _) {
          _paletteContext = dialog;
          final zh = dialog.l10n.isZh;
          return Scaffold(
            appBar: AppBar(
              automaticallyImplyLeading: false,
              title: Text(zh ? 'Fly 文件库' : 'Fly files'),
              actions: [
                TextButton.icon(
                  onPressed: () => Navigator.of(dialog).pop(),
                  icon: const Icon(Icons.close),
                  label: Text(zh ? '返回 Fly' : 'Back to Fly'),
                ),
              ],
            ),
            body: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Text(
                    zh ? '拖动文件到聊天输入框，核对附件后发送。此窗口可移动。' : 'Drag files into the chat, review attachments, then send. You can move this window.',
                  ),
                ),
                const Expanded(child: FilesWorkspace(compact: true)),
              ],
            ),
          );
        },
      );
    } finally {
      _paletteContext = null;
      _opening = false;
      if (mounted) await channel.invokeMethod<void>('restore');
    }
  }

  @override
  void dispose() {
    if (Platform.isWindows) channel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
