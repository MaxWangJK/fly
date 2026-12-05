import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../shared/design_system/fly_color_scheme.dart';

/// The native frame is removed only after the Flutter controls are available.
/// Older runners retain their system title bar when this channel is absent.
class DesktopWindowFrame extends StatefulWidget {
  const DesktopWindowFrame({required this.child, super.key});
  final Widget child;
  static const channel = MethodChannel('fly/window_frame');
  @override
  State<DesktopWindowFrame> createState() => _DesktopWindowFrameState();
}

class _DesktopWindowFrameState extends State<DesktopWindowFrame> {
  bool ready = false;
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  @override
  void initState() {
    super.initState();
    if (supported) _enable();
  }

  Future<void> _enable() async {
    try {
      final enabled = await DesktopWindowFrame.channel.invokeMethod<bool>(
        'enable',
      );
      if (mounted && enabled == true) setState(() => ready = true);
    } on MissingPluginException {
      // Old helper/native runner keeps its fully functional standard frame.
    } on PlatformException {
      // Preserve the native frame on a failed negotiation.
    }
  }

  Future<void> _command(String name) async {
    try {
      await DesktopWindowFrame.channel.invokeMethod<void>(name);
    } on PlatformException {
      // The window may already be closing.
    } on MissingPluginException {
      // No arbitrary executable, path or command is accepted by this channel.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!supported) return widget.child;
    final colors = context.flyColors;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    return Column(
      children: [
        Offstage(
          offstage: !ready,
          child: ExcludeFocus(
            excluding: !ready,
            child: Material(
              key: const ValueKey('desktop-integrated-titlebar'),
              color: colors.canvas,
              child: SizedBox(
                height: 34,
                child: Row(
                  children: [
                    SizedBox(
                      width: 64,
                      child: ColoredBox(
                        color: colors.navigationSurface,
                        child: const SizedBox.expand(),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (_) => _command('drag'),
                        onDoubleTap: () => _command('maximize'),
                        onSecondaryTap: () => _command('systemMenu'),
                        child: Padding(
                          padding: const EdgeInsets.only(left: 18),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Fly',
                              style: TextStyle(
                                color: colors.textSecondary,
                                fontSize: 12,
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    _button('minimize', Icons.remove, zh ? '最小化' : 'Minimize'),
                    _button(
                      'maximize',
                      Icons.crop_square,
                      zh ? '最大化 / 还原' : 'Maximize / restore',
                    ),
                    _button('close', Icons.close, zh ? '关闭' : 'Close'),
                  ],
                ),
              ),
            ),
          ),
        ),
        Expanded(child: widget.child),
      ],
    );
  }

  Widget _button(String command, IconData icon, String label) => SizedBox(
    width: 46,
    height: 34,
    child: IconButton(
      key: ValueKey('window-$command'),
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
        overlayColor: WidgetStateProperty.resolveWith(
          (states) => command == 'close' && states.contains(WidgetState.hovered)
              ? context.flyColors.danger.withValues(alpha: .16)
              : context.flyColors.accent.withValues(alpha: .08),
        ),
      ),
      icon: Icon(icon, size: 15, semanticLabel: label),
      onPressed: () => _command(command),
    ),
  );
}
