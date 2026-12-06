import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/fly_localizations.dart';
import '../../../l10n/service_error_copy.dart';
import '../../../shared/design_system/form_dialog.dart';
import '../domain/customer.dart';
import 'customer_providers.dart';

class CustomerFollowUpDialog extends ConsumerStatefulWidget {
  const CustomerFollowUpDialog({required this.customer, super.key});
  final Customer customer;
  @override
  ConsumerState<CustomerFollowUpDialog> createState() =>
      _CustomerFollowUpDialogState();
}

class _CustomerFollowUpDialogState
    extends ConsumerState<CustomerFollowUpDialog> {
  final text = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy) return;
    if (text.text.trim().isEmpty) {
      setState(
        () => error = context.l10n.isZh
            ? '请填写跟进内容'
            : 'Enter the follow-up details',
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final latest = await ref
          .read(customerRepositoryProvider)
          .watchCustomer(widget.customer.id)
          .first;
      if (latest == null || latest.deletedAt != null) {
        throw StateError('customer_not_found');
      }
      await ref
          .read(customerRepositoryProvider)
          .addFollowUp(
            latest.id,
            channel: 'Follow-up',
            content: text.text.trim(),
            nextFollowUpDate: nextCustomerFollowUpDate(
              recurrence: latest.followUpRecurrence,
              now: DateTime.now(),
            ),
            replaceNextFollowUpDate: true,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => error = context.flyError(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: FlyFormDialog(
      title: Text(
        context.l10n.isZh
            ? '记录跟进 · ${widget.customer.name}'
            : 'Follow-up · ${widget.customer.name}',
      ),
      icon: Icons.forum_outlined,
      content: SizedBox(
        width: 460,
        child: TextField(
          key: const ValueKey('customer-followup-input'),
          controller: text,
          autofocus: true,
          enabled: !busy,
          minLines: 4,
          maxLines: 8,
          decoration: InputDecoration(
            hintText: context.l10n.isZh
                ? '这次沟通了什么？记录客户的反馈与下一步…'
                : 'What did you discuss? Capture feedback and next steps…',
            errorText: error,
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.pop(context, false),
          child: Text(context.l10n.isZh ? '取消' : 'Cancel'),
        ),
        FilledButton(
          onPressed: busy ? null : save,
          child: Text(context.l10n.isZh ? '保存跟进' : 'Save follow-up'),
        ),
      ],
    ),
  );
}
