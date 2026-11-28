import '../../app/shell/mobile_details.dart';
import '../../app/settings/navigation_settings.dart';
import '../../features/customers/presentation/customer_extension_panel.dart';
import '../design_system/workspace_intents.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/customers/domain/customer.dart';
import '../../features/customers/presentation/customer_create_dialog.dart';
import '../../features/customers/presentation/customer_providers.dart';
import '../../features/orders/domain/order.dart';
import '../../features/orders/presentation/order_create_dialog.dart';
import '../../features/orders/presentation/order_providers.dart';
import '../../features/tasks/presentation/task_providers.dart';
import '../../l10n/fly_localizations.dart';
import '../../l10n/service_error_copy.dart';

enum CaptureKind { customer, order, task, followUp, importFiles }

Future<void> showQuickCapture(BuildContext context) async {
  final crm = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(navigationSettingsProvider).value.crmVisible;
  final kind = await showDialog<CaptureKind>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(context.l10n.t('quickCapture')),
      children: [
        for (final kind in CaptureKind.values.where(
          (kind) =>
              crm ||
              !{
                CaptureKind.customer,
                CaptureKind.order,
                CaptureKind.followUp,
              }.contains(kind),
        ))
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, kind),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Text(context.l10n.t('capture_${kind.name}')),
            ),
          ),
      ],
    ),
  );
  if (!context.mounted || kind == null) return;
  await executeQuickCapture(context, kind);
}

Future<void> executeQuickCapture(BuildContext context, CaptureKind kind) async {
  final container = ProviderScope.containerOf(context, listen: false);
  final path = GoRouter.of(context).routeInformationProvider.value.uri.path;
  switch (kind) {
    case CaptureKind.customer:
      final category = path.startsWith('/customers/category/')
          ? path.split('/').last
          : null;
      final customer = await showDialog<Customer>(
        context: context,
        builder: (_) => CustomerCreateDialog(categoryId: category),
      );
      if (!context.mounted || customer == null) return;
      container.read(selectedCustomerIdProvider.notifier).state = customer.id;
      context.go(path.startsWith('/customers/') ? path : '/customers/all');
    case CaptureKind.order:
      final customer = await showDialog<Customer>(
        context: context,
        builder: (_) => const _CustomerChoice(),
      );
      if (!context.mounted || customer == null) return;
      final order = await showDialog<SalesOrder>(
        context: context,
        builder: (_) => OrderCreateDialog(
          customerId: customer.id,
          customerName: customer.name,
        ),
      );
      if (!context.mounted || order == null) return;
      container.read(selectedOrderIdProvider.notifier).state = order.id;
      context.go('/orders/all');
    case CaptureKind.importFiles:
      container.read(workspaceImportRequestProvider.notifier).state = true;
      context.go('/files');
    case CaptureKind.followUp:
      final customer = await showDialog<Customer>(
        context: context,
        builder: (_) => const _CustomerChoice(),
      );
      if (!context.mounted || customer == null) return;
      await showWorkspaceSheet(
        context,
        Builder(
          builder: (sheet) => CustomerExtensionPanel(
            customerId: customer.id,
            type: DetailExtensionType.followUps,
            onClose: () => Navigator.pop(sheet),
          ),
        ),
      );
    case CaptureKind.task:
      final listId = path.startsWith('/tasks/list/')
          ? path.split('/').last
          : 'inbox';
      final id = await showDialog<String>(
        context: context,
        builder: (_) => _TaskCapture(
          listId: listId,
          today: path == '/tasks/today' || path == '/tasks/next7days',
        ),
      );
      if (!context.mounted || id == null) return;
      container.read(selectedTaskIdProvider.notifier).state = id;
      context.go(
        path.startsWith('/tasks/') &&
                ![
                  '/tasks/review',
                  '/tasks/focus',
                  '/tasks/finance',
                  '/tasks/completed',
                  '/tasks/trash',
                ].contains(path)
            ? path
            : '/tasks/inbox',
      );
  }
}

class _CustomerChoice extends ConsumerWidget {
  const _CustomerChoice();
  @override
  Widget build(BuildContext context, WidgetRef ref) => SimpleDialog(
    title: Text(context.l10n.t('selectCustomer')),
    children: [
      SizedBox(
        width: 380,
        height: 340,
        child: ref
            .watch(allCustomersProvider)
            .when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(
                child: TextButton(
                  onPressed: () => ref.invalidate(allCustomersProvider),
                  child: Text(context.l10n.t('retry')),
                ),
              ),
              data: (items) => items.isEmpty
                  ? Center(child: Text(context.l10n.t('captureNeedsCustomer')))
                  : ListView.builder(
                      itemCount: items.length,
                      itemBuilder: (_, i) => ListTile(
                        title: Text(items[i].name),
                        subtitle: Text(items[i].country),
                        onTap: () => Navigator.pop(context, items[i]),
                      ),
                    ),
            ),
      ),
    ],
  );
}

class _TaskCapture extends ConsumerStatefulWidget {
  const _TaskCapture({required this.listId, required this.today});
  final String listId;
  final bool today;
  @override
  ConsumerState<_TaskCapture> createState() => _TaskCaptureState();
}

class _TaskCaptureState extends ConsumerState<_TaskCapture> {
  final controller = TextEditingController();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (busy || controller.text.trim().isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final now = DateTime.now();
      final task = await ref
          .read(taskRepositoryProvider)
          .createTask(
            title: controller.text.trim(),
            listId: widget.listId,
            dueDate: widget.today
                ? DateTime(now.year, now.month, now.day)
                : null,
          );
      if (mounted) Navigator.pop(context, task.id);
    } catch (failure) {
      if (mounted) {
        setState(() {
          error = context.flyError(failure);
          busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.l10n.t('capture_task')),
    content: SizedBox(
      width: 380,
      child: TextField(
        key: const ValueKey('quick-capture-task-title'),
        controller: controller,
        autofocus: true,
        enabled: !busy,
        onSubmitted: (_) => save(),
        decoration: InputDecoration(
          labelText: context.l10n.t('taskTitle'),
          errorText: error,
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: Text(context.l10n.t('cancel')),
      ),
      FilledButton(
        onPressed: busy ? null : save,
        child: Text(context.l10n.t('create')),
      ),
    ],
  );
}
