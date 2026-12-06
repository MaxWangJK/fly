import '../../customers/presentation/customer_note_drafts.dart';
import '../../../l10n/fly_localizations.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'note_providers.dart';
import '../../reviews/presentation/review_providers.dart';
import '../../../core/local_service/desktop_service_controller.dart';

Future<void> _flushDrafts(WidgetRef ref) async {
  for (final session in ref.read(customerNoteDraftsProvider).values.toSet()) {
    await session.flush();
  }
  for (final session in List.of(ref.read(reviewSessionsProvider).values)) {
    await session.flush();
  }
  for (final session in List.of(ref.read(noteSessionsProvider).values)) {
    await session.flush();
  }
}

/// Registers a quiescing hook at the same provider scope as the real editors.
class RuntimeMaintenanceHooks extends ConsumerStatefulWidget {
  const RuntimeMaintenanceHooks({
    required this.onHook,
    required this.child,
    super.key,
  });
  final void Function(Future<void> Function()? hook) onHook;
  final Widget child;
  @override
  ConsumerState<RuntimeMaintenanceHooks> createState() =>
      _RuntimeMaintenanceHooksState();
}

class _RuntimeMaintenanceHooksState
    extends ConsumerState<RuntimeMaintenanceHooks> {
  @override
  void initState() {
    super.initState();
    widget.onHook(() => _flushDrafts(ref));
  }

  @override
  void dispose() {
    widget.onHook(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class NoteCloseGuard extends ConsumerStatefulWidget {
  const NoteCloseGuard({required this.child, super.key});
  final Widget child;
  @override
  ConsumerState<NoteCloseGuard> createState() => _NoteCloseGuardState();
}

class _NoteCloseGuardState extends ConsumerState<NoteCloseGuard> {
  static const channel = MethodChannel('fly/window_lifecycle');
  @override
  void initState() {
    super.initState();
    channel.setMethodCallHandler((call) async {
      if (call.method != 'prepareClose') throw MissingPluginException();
      try {
        for (final session
            in ref.read(customerNoteDraftsProvider).values.toSet()) {
          await session.flush();
        }
      } catch (_) {
        return false;
      }
      for (final session in List.of(ref.read(reviewSessionsProvider).values)) {
        try {
          await session.flush();
        } catch (_) {
          return false;
        }
      }
      for (final session in List.of(ref.read(noteSessionsProvider).values)) {
        try {
          await session.flush();
        } catch (_) {
          if (!session.draftProtected) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    context.systemCopy('草稿写入失败，已取消关闭。请保留窗口并检查磁盘空间。'),
                  ),
                ),
              );
            }
            return false;
          }
        }
      }
      final service = ref.read(desktopServiceProvider);
      if (service != null &&
          !service.preferences.keepRunning &&
          service.connected) {
        await service.stop();
      }
      return true;
    });
  }

  @override
  void dispose() {
    channel.setMethodCallHandler(null);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
