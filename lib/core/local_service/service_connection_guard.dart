import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'desktop_service_controller.dart';

class ServiceConnectionGuard extends ConsumerWidget {
  const ServiceConnectionGuard({required this.child, super.key});
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(desktopServiceProvider);
    if (controller == null) return child;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Stack(
        children: [
          AbsorbPointer(absorbing: !controller.connected, child: child),
          if (!controller.connected)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Material(
                elevation: 8,
                color: Theme.of(context).colorScheme.errorContainer,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        const Expanded(
                          child: Text('后台服务已断开。当前编辑保留，请重新连接后重试保存。'),
                        ),
                        FilledButton(
                          onPressed: controller.busy
                              ? null
                              : () async {
                                  try {
                                    await controller.reconnect();
                                  } catch (_) {
                                    controller.disconnected();
                                  }
                                },
                          child: const Text('重新连接'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
