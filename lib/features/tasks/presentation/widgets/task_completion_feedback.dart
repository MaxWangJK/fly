import '../../../../shared/design_system/success_feedback.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/fly_localizations.dart';
import '../../../../l10n/service_error_copy.dart';
import '../task_providers.dart';

Future<void> completeTaskWithFeedback(
  BuildContext context,
  WidgetRef ref,
  String id,
  bool value,
) async {
  final repository = ref.read(taskRepositoryProvider);
  try {
    await repository.setCompleted(id, completed: value);
    if (!context.mounted || !value) return;
    showFlySuccess(context);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 4),
          persist: false,
          content: Row(
            children: [
              Icon(
                Icons.check_circle_outline,
                color: Theme.of(context).colorScheme.inversePrimary,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(context.l10n.t('taskCompletedFeedback'))),
            ],
          ),
          action: SnackBarAction(
            label: context.l10n.t('undo'),
            onPressed: () async {
              try {
                await repository.setCompleted(id, completed: false);
              } catch (error) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(context.flyError(error))),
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
