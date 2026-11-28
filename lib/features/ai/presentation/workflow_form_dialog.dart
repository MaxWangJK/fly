import '../../../l10n/fly_localizations.dart';

import 'package:flutter/material.dart';

import '../../../core/ai/ai_types.dart';

class WorkflowFormField {
  const WorkflowFormField(
    this.key,
    this.label, {
    this.lines = 1,
    this.max = 4000,
    this.number = false,
  });
  final String key, label;
  final int lines, max;
  final bool number;
}

Future<Json?> showWorkflowForm(
  BuildContext context, {
  required String title,
  required List<WorkflowFormField> fields,
  Json initial = const {},
  String? note,
  String submit = '确认保存',
  Map<String, String> toggles = const {},
  Map<String, Map<String, String>> choices = const {},
}) => showDialog<Json>(
  context: context,
  builder: (_) => _WorkflowFormDialog(
    title: title,
    fields: fields,
    initial: initial,
    note: note,
    submit: submit,
    toggles: toggles,
    choices: choices,
  ),
);

/// Controllers belong to the route's widget lifetime, including its reverse
/// transition, not to the Future which completes as soon as Navigator.pop runs.
class _WorkflowFormDialog extends StatefulWidget {
  const _WorkflowFormDialog({
    required this.title,
    required this.fields,
    required this.initial,
    required this.note,
    required this.submit,
    required this.toggles,
    required this.choices,
  });
  final String title, submit;
  final String? note;
  final List<WorkflowFormField> fields;
  final Json initial;
  final Map<String, String> toggles;
  final Map<String, Map<String, String>> choices;
  @override
  State<_WorkflowFormDialog> createState() => _WorkflowFormDialogState();
}

class _WorkflowFormDialogState extends State<_WorkflowFormDialog> {
  late final controllers = {
    for (final f in widget.fields)
      f.key: TextEditingController(
        text: widget.initial[f.key]?.toString() ?? '',
      ),
  };
  late final Json values = {...widget.initial};
  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SizedBox(
      width: 580,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (widget.note != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(widget.note!),
              ),
            for (final field in widget.fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: TextField(
                  controller: controllers[field.key],
                  minLines: field.lines,
                  maxLines: field.lines == 1 ? 1 : 14,
                  maxLength: field.max,
                  keyboardType: field.number ? TextInputType.number : null,
                  decoration: InputDecoration(labelText: field.label),
                ),
              ),
            for (final entry in widget.choices.entries)
              DropdownButtonFormField<String>(
                initialValue:
                    values[entry.key] as String? ?? entry.value.keys.first,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: entry.key == 'priority' ? '优先级' : entry.key,
                ),
                items: entry.value.entries
                    .map(
                      (c) =>
                          DropdownMenuItem(value: c.key, child: Text(c.value)),
                    )
                    .toList(),
                onChanged: (v) => values[entry.key] = v,
              ),
            for (final entry in widget.toggles.entries)
              CheckboxListTile(
                value: values[entry.key] == true,
                title: Text(context.systemCopy(entry.value)),
                onChanged: (v) => setState(() => values[entry.key] = v == true),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.systemCopy('取消')),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, <String, dynamic>{
          for (final e in controllers.entries) e.key: e.value.text,
          for (final k in widget.toggles.keys) k: values[k] == true,
          for (final e in widget.choices.entries)
            e.key: values[e.key] ?? e.value.keys.first,
        }),
        child: Text(widget.submit),
      ),
    ],
  );
}
