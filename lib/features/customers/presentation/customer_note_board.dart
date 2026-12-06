import 'customer_note_drafts.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/fly_localizations.dart';
import '../../../l10n/service_error_copy.dart';
import '../../../shared/design_system/fly_color_scheme.dart';
import '../domain/customer.dart';
import 'customer_providers.dart';

class CustomerNoteBoard extends ConsumerStatefulWidget {
  const CustomerNoteBoard({required this.customerId, super.key});
  final String customerId;
  @override
  ConsumerState<CustomerNoteBoard> createState() => _CustomerNoteBoardState();
}

class _CustomerNoteBoardState extends ConsumerState<CustomerNoteBoard> {
  bool adding = false, sorting = false;
  String? pendingId;
  @override
  void initState() {
    super.initState();
    adding =
        ref
            .read(customerNoteDraftsProvider)['new-${widget.customerId}']
            ?.dirty ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final zh = context.l10n.isZh;
    final value = ref.watch(
      customerNotesProvider((
        customerId: widget.customerId,
        search: '',
        limit: 1000,
      )),
    );
    return value.when(
      loading: () => const LinearProgressIndicator(),
      error: (e, _) => Text(context.flyError(e)),
      data: (all) {
        final notes = all.where((n) => n.id != pendingId).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              zh ? '备注' : 'Notes',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 10),
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: notes.length,
              onReorderItem: sorting
                  ? (_, _) {}
                  : (old, next) async {
                      final sorted = [...notes];

                      sorted.insert(next, sorted.removeAt(old));
                      setState(() => sorting = true);
                      try {
                        await ref
                            .read(customerRepositoryProvider)
                            .reorderNotes(
                              widget.customerId,
                              sorted.map((n) => n.id).toList(),
                            );
                      } catch (e) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(context.flyError(e))),
                          );
                        }
                      } finally {
                        if (mounted) setState(() => sorting = false);
                      }
                    },
              itemBuilder: (context, i) => _NoteCard(
                key: ValueKey(notes[i].id),
                note: notes[i],
                drag: ReorderableDragStartListener(
                  index: i,
                  child: const Tooltip(
                    message: 'Drag / 拖动排序',
                    child: Padding(
                      padding: EdgeInsets.all(10),
                      child: Icon(Icons.drag_indicator, size: 18),
                    ),
                  ),
                ),
              ),
            ),
            if (adding || notes.isEmpty)
              _NoteCard(
                key: ValueKey('new-note-${widget.customerId}'),
                customerId: widget.customerId,
                onCreated: (note) {
                  if (mounted) {
                    setState(() {
                      pendingId = note.id;
                      adding = true;
                    });
                  }
                },
                onFinished: () {
                  if (mounted) {
                    setState(() {
                      pendingId = null;
                      adding = false;
                    });
                  }
                },
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const ValueKey('customer-add-note'),
                onPressed: adding ? null : () => setState(() => adding = true),
                icon: const Icon(Icons.add, size: 18),
                label: Text(zh ? '新增备注' : 'Add note'),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _NoteCard extends ConsumerStatefulWidget {
  const _NoteCard({
    this.note,
    this.customerId,
    this.onCreated,
    this.onFinished,
    this.drag,
    super.key,
  });
  final CustomerNote? note;
  final String? customerId;
  final ValueChanged<CustomerNote>? onCreated;
  final VoidCallback? onFinished;
  final Widget? drag;
  @override
  ConsumerState<_NoteCard> createState() => _NoteCardState();
}

class _NoteCardState extends ConsumerState<_NoteCard> {
  late final CustomerNoteDraft draft;
  late final TextEditingController controller;
  late final Map<String, CustomerNoteDraft> sessions;
  final focus = FocusNode();
  bool editing = false, saving = false;
  String? error;
  CustomerNote? get saved => draft.saved;
  @override
  void initState() {
    super.initState();
    sessions = ref.read(customerNoteDraftsProvider);
    final key = widget.note?.id ?? 'new-${widget.customerId}';
    draft = sessions.putIfAbsent(
      key,
      () => CustomerNoteDraft(
        repository: ref.read(customerRepositoryProvider),
        customerId: widget.note?.customerId ?? widget.customerId!,
        saved: widget.note,
      ),
    );
    draft.readers++;
    controller = TextEditingController(text: draft.text)
      ..addListener(_textChanged);
    draft.onCreated = (note) {
      sessions[note.id] = draft;
      final newKey = 'new-${draft.customerId}';
      if (identical(sessions[newKey], draft)) sessions.remove(newKey);
      if (mounted) widget.onCreated?.call(note);
    };
    focus.addListener(_focus);
  }

  void _textChanged() {
    draft.text = controller.text;
  }

  void _focus() {
    if (!focus.hasFocus) {
      unawaited(save());
    } else if (!editing) {
      setState(() => editing = true);
    }
  }

  @override
  void didUpdateWidget(covariant _NoteCard old) {
    super.didUpdateWidget(old);
    if (!editing && !saving && !draft.dirty && widget.note != null) {
      draft.saved = widget.note;
      draft.text = widget.note!.content;
      if (controller.text != draft.text) controller.text = draft.text;
    }
  }

  Future<void> save() async {
    if (!mounted) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      await draft.flush();
      if (mounted && !focus.hasFocus) {
        setState(() => editing = false);
        if (widget.note == null && saved != null) widget.onFinished?.call();
      }
    } catch (e) {
      if (mounted) setState(() => error = context.flyError(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  void dispose() {
    draft.text = controller.text;
    draft.readers--;
    draft.onCreated = null;
    // Capture the repository-backed session, never read WidgetRef after dispose.
    unawaited(
      draft.flush().then(
        (_) {
          if (!draft.dirty && draft.readers == 0) {
            sessions.removeWhere((key, value) => identical(value, draft));
          }
        },
        onError: (Object _) {
          /* Retain the draft for retry and close protection. */
        },
      ),
    );
    focus.removeListener(_focus);
    focus.dispose();
    controller.removeListener(_textChanged);
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
    onExit: (_) {
      if (editing) unawaited(save());
    },
    child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 6, 4, 10),
      decoration: BoxDecoration(
        color: context.flyColors.surfaceMuted,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.flyColors.divider),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: controller,
                  focusNode: focus,
                  readOnly: saved != null && !editing,
                  minLines: 2,
                  maxLines: null,
                  onTap: () {
                    if (!editing) setState(() => editing = true);
                  },
                  onTapOutside: (_) {
                    focus.unfocus();
                    unawaited(save());
                  },
                  decoration: InputDecoration(
                    hintText: context.l10n.isZh
                        ? '点击记录客户备注…'
                        : 'Click to write a note…',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                  ),
                ),
                if (error != null || draft.error != null)
                  TextButton(
                    onPressed: save,
                    child: Text(
                      error ?? context.flyError(draft.error!),
                      style: TextStyle(color: context.flyColors.danger),
                    ),
                  ),
                if (editing)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: saving
                          ? null
                          : () {
                              focus.unfocus();
                              save();
                            },
                      child: Text(context.l10n.isZh ? '完成' : 'Done'),
                    ),
                  ),
              ],
            ),
          ),
          if (widget.drag != null) widget.drag!,
        ],
      ),
    ),
  );
}
