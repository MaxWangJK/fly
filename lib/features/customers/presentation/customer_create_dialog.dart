import '../../../shared/design_system/reorderable_navigation.dart';
import '../../../shared/design_system/form_dialog.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/fly_localizations.dart';
import '../../../l10n/service_error_copy.dart';
import '../domain/customer.dart';
import 'customer_status_choices.dart';
import 'customer_providers.dart';
import '../import/customer_import_dialog.dart';
import '../import/customer_import_providers.dart';
import '../import/customer_import_service.dart';
import '../import/customer_template_export.dart';
import '../../../l10n/crm_copy.dart';
import '../../../shared/design_system/responsive_layout.dart';

class CustomerCreateDialog extends ConsumerStatefulWidget {
  const CustomerCreateDialog({this.categoryId, super.key});
  final String? categoryId;
  @override
  ConsumerState<CustomerCreateDialog> createState() =>
      _CustomerCreateDialogState();
}

class _CustomerCreateDialogState extends ConsumerState<CustomerCreateDialog> {
  final form = GlobalKey<FormState>();
  final formScroll = ScrollController();
  final name = TextEditingController(),
      country = TextEditingController(),
      source = TextEditingController();
  String? category, status, error;
  bool busy = false, attempted = false;
  String t(String zh, String en) => context.l10n.isZh ? zh : en;
  @override
  void initState() {
    super.initState();
    category = widget.categoryId;
  }

  bool _confirmingDiscard = false;
  bool get _dirty =>
      name.text.trim().isNotEmpty ||
      country.text.trim().isNotEmpty ||
      source.text.trim().isNotEmpty ||
      category != widget.categoryId ||
      status != null;
  Future<void> _dismiss() async {
    if (busy || _confirmingDiscard) return;
    _confirmingDiscard = true;
    final discard = await confirmFlyDiscardForm(context, dirty: _dirty);
    _confirmingDiscard = false;
    if (mounted && discard && !busy) Navigator.pop(context);
  }

  @override
  void dispose() {
    formScroll.dispose();
    name.dispose();
    country.dispose();
    source.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    setState(() {
      attempted = true;
      error = null;
      if (!(ref
              .read(customerStatusesProvider)
              .valueOrNull
              ?.any((s) => s.id == status) ??
          false)) {
        status = null;
      }
    });
    if (!form.currentState!.validate() ||
        category == null ||
        status == null ||
        busy) {
      return;
    }
    setState(() => busy = true);
    try {
      final customer = await ref
          .read(customerRepositoryProvider)
          .createCustomer(
            name: name.text,
            country: country.text,
            categoryId: category,
            statusId: status,
            source: source.text,
          );
      if (mounted) Navigator.pop(context, customer);
    } catch (failure) {
      if (mounted) setState(() => error = context.flyError(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _batchImport() async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    final result = await showDialog<CustomerImportResult>(
      context: context,
      builder: (_) => const CustomerImportDialog(),
    );
    if (!mounted || result?.firstCustomerId == null) return;
    final customer = await ref
        .read(customerRepositoryProvider)
        .watchCustomer(result!.firstCustomerId!)
        .first;
    if (mounted && customer != null) Navigator.pop(context, customer);
  }

  Future<void> _template() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final bytes = ref
          .read(customerImportServiceProvider)
          .buildTemplate(
            translate: context.l10n.isZh
                ? null
                : (value) => crmEnglish[value] ?? value,
          );
      final box = context.findRenderObject() as RenderBox;
      final result = await ref
          .read(customerTemplateExporterProvider)
          .save(bytes, shareOrigin: box.localToGlobal(Offset.zero) & box.size);
      if (mounted && result != TemplateExportResult.cancelled) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text(
              t(
                '模板已生成；带 * 的四项为必填，其余选填。',
                'Template ready. The four starred fields are required.',
              ),
            ),
          ),
        );
      }
    } on Object catch (failure) {
      if (mounted) setState(() => error = context.flyError(failure));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget heading(String label, {bool required = false}) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(
      '$label${required ? ' *' : ''}',
      style: Theme.of(context).textTheme.labelLarge,
    ),
  );
  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(customerCategoriesProvider);
    final sources =
        ref.watch(customerSourcesProvider).valueOrNull ?? <CustomerSource>[];
    final colors = Theme.of(context).colorScheme;
    String sourceLabel(String value) => switch (value) {
      'Exhibition' => t('展会', 'Exhibition'),
      'Customs data' => t('海关数据', 'Customs data'),
      'Referral' => t('朋友介绍', 'Referral'),
      'Website' => t('网站', 'Website'),
      'Existing Customer' => t('老客户介绍', 'Existing customer'),
      'Other' => t('其他', 'Other'),
      _ => value,
    };
    return PopScope(
      canPop: !busy && !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _dismiss();
      },
      child: FlyFormDialog(
        title: Text(t('新建客户', 'New customer')),
        content: SizedBox(
          width: 520,
          child: Scrollbar(
            controller: formScroll,
            thumbVisibility: true,
            child: SingleChildScrollView(
              controller: formScroll,
              padding: const EdgeInsets.fromLTRB(0, 12, 8, 12),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: Form(
                key: form,
                autovalidateMode: attempted
                    ? AutovalidateMode.onUserInteraction
                    : AutovalidateMode.disabled,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      key: const ValueKey('customer-quick-add-input'),
                      controller: name,
                      onChanged: (_) => setState(() {}),
                      enabled: !busy,
                      autofocus: true,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: t('客户姓名 *', 'Customer name *'),
                      ),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? t('请填写客户姓名', 'Enter a customer name')
                          : null,
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      key: const ValueKey('customer-create-country'),
                      controller: country,
                      onChanged: (_) => setState(() {}),
                      enabled: !busy,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: t('国家 *', 'Country *'),
                      ),
                      validator: (v) => v == null || v.trim().isEmpty
                          ? t('请填写国家', 'Enter a country')
                          : null,
                    ),
                    heading(t('客户级别', 'Customer category'), required: true),
                    categories.when(
                      data: (items) => FlyNavigationGroup(
                        group: 'customer-categories',
                        wrap: true,
                        items: [
                          for (final item in items)
                            (
                              item.id,
                              ChoiceChip(
                                key: ValueKey(
                                  'customer-create-category-${item.id}',
                                ),
                                label: Text(item.name),
                                selected: category == item.id,
                                onSelected: busy
                                    ? null
                                    : (_) => setState(() => category = item.id),
                              ),
                            ),
                        ],
                      ),
                      loading: () => const LinearProgressIndicator(),
                      error: (e, _) => Text(context.flyError(e)),
                    ),
                    if (attempted && category == null)
                      Text(
                        t('请选择客户级别', 'Choose a category'),
                        style: TextStyle(color: colors.error),
                      ),
                    heading(t('客户状态', 'Customer status'), required: true),
                    CustomerStatusChoices(
                      value: status,
                      enabled: !busy,
                      onChanged: (value) => setState(() => status = value),
                    ),
                    if (attempted && status == null)
                      Text(
                        t('请选择客户状态', 'Choose a status'),
                        style: TextStyle(color: colors.error),
                      ),
                    heading(t('客户来源（选填）', 'Source (optional)')),
                    TextField(
                      key: const ValueKey('customer-create-source'),
                      controller: source,
                      enabled: !busy,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: t(
                          '输入来源，或点选下方标签',
                          'Type a source or choose a tag',
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    FlyNavigationGroup(
                      group: 'customer-sources',
                      wrap: true,
                      items: [
                        for (final item in sources)
                          (
                            item.id,
                            ChoiceChip(
                              label: Text(sourceLabel(item.name)),
                              selected:
                                  source.text.trim().toLowerCase() ==
                                  item.name.toLowerCase(),
                              onSelected: busy
                                  ? null
                                  : (selected) => setState(
                                      () => source.text = selected
                                          ? item.name
                                          : '',
                                    ),
                            ),
                          ),
                      ],
                    ),
                    if (source.text.trim().isNotEmpty &&
                        !sources.any(
                          (s) =>
                              s.name.toLowerCase() ==
                              source.text.trim().toLowerCase(),
                        ))
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          t(
                            '创建时保存为新的来源标签',
                            'Saved as a new source tag when you create the customer',
                          ),
                        ),
                      ),
                    if (busy) const LinearProgressIndicator(),
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          error!,
                          style: TextStyle(color: colors.error),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        actions: [
          SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!isMobilePlatform) ...[
                  const Divider(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      TextButton.icon(
                        key: const ValueKey('customer-batch-import'),
                        onPressed: busy ? null : _batchImport,
                        icon: const Icon(Icons.upload_file_outlined, size: 18),
                        label: Text(t('批量导入', 'Batch import')),
                      ),
                      TextButton.icon(
                        key: const ValueKey('customer-import-template'),
                        onPressed: busy ? null : _template,
                        icon: const Icon(Icons.download_outlined, size: 18),
                        label: Text(t('Excel模板', 'Excel template')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],
                OverflowBar(
                  alignment: MainAxisAlignment.end,
                  spacing: 8,
                  overflowSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: busy ? null : _dismiss,
                      child: Text(t('取消', 'Cancel')),
                    ),
                    FilledButton(
                      key: const ValueKey('phone-create-customer'),
                      onPressed: busy ? null : submit,
                      child: Text(t('创建', 'Create')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
