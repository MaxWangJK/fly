import '../../../../l10n/fly_localizations.dart';
import '../../../../shared/design_system/responsive_layout.dart';
import '../../../../shared/design_system/success_feedback.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/service_error_copy.dart';
import '../task_providers.dart';

Future<void> completeTaskWithFeedback(
  BuildContext context,
  WidgetRef ref,
  String id,
  bool value, {
  Offset? globalPosition,
}) async {
  final success = prepareFlySuccess(context, globalPosition: globalPosition);
  final repository = ref.read(taskRepositoryProvider);
  final phone = isPhoneLayout(context);
  final messenger = ScaffoldMessenger.of(context);
  final zh = context.l10n.isZh;
  try {
    await repository.setCompleted(id, completed: value);
    if (!value) return;
    if (!phone) {
      success();
      return;
    }
    final completedTask = await repository.watchTask(id).first;
    if (!messenger.mounted || completedTask?.isCompleted != true) return;
    final completion = completedTask!.completedAt;
    messenger
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(zh ? '任务已完成' : 'Task completed'),
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: zh ? '撤销' : 'Undo',
            onPressed: () async {
              try {
                final current = await repository.watchTask(id).first;
                if (current == null ||
                    current.isDeleted ||
                    !current.isCompleted ||
                    current.completedAt != completion) {
                  return;
                }
                await repository.setCompleted(id, completed: false);
              } catch (error) {
                if (messenger.mounted) {
                  messenger.showSnackBar(
                    SnackBar(content: Text(messenger.context.flyError(error))),
                  );
                }
              }
            },
          ),
        ),
      );
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.flyError(error))));
    }
  }
}
