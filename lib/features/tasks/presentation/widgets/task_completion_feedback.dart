import 'dart:async';

import 'package:flutter/services.dart';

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
  final phone = isPhoneLayout(context);
  final success = prepareFlySuccess(context, globalPosition: globalPosition);
  final repository = ref.read(taskRepositoryProvider);
  try {
    await repository.setCompleted(id, completed: value);
    if (value) {
      if (phone) unawaited(HapticFeedback.lightImpact());
      success();
    }
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(context.flyError(error))));
    }
  }
}
