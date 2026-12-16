import '../../../shared/design_system/movable_create_button.dart';
import '../../sync/presentation/mobile_sync_button.dart';
import '../../../shared/design_system/overlay_anchor.dart';
import '../../../shared/design_system/animated_records.dart';
import '../../../shared/design_system/adaptive_workspace.dart';
import '../../../app/settings/workspace_preferences.dart';
import '../../../shared/design_system/workspace_intents.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/design_system/responsive_layout.dart';
import '../../../shared/design_system/mobile_workspace_actions.dart';
import 'widgets/task_view_links.dart';
import 'today_business.dart';
import 'widgets/task_completion_feedback.dart';

import '../../../l10n/fly_localizations.dart';
import '../../../shared/design_system/design_tokens.dart';
import '../../../shared/design_system/workspace_empty_state.dart';
import '../../../shared/search/fuzzy_match.dart';
import '../domain/task.dart';
import '../domain/task_date_range.dart';
import '../domain/task_list.dart';
import '../domain/task_order.dart';
import 'task_providers.dart';
import 'task_delete_action.dart';
import 'widgets/task_components.dart';

enum TaskCollection { all, today, inbox, upcoming, custom, completed, trash }

class TaskListPage extends ConsumerStatefulWidget {
  const TaskListPage({required this.collection, this.listId, super.key});

  final TaskCollection collection;
  final String? listId;

  @override
  ConsumerState<TaskListPage> createState() => _TaskListPageState();
}

class _TaskListPageState extends ConsumerState<TaskListPage> {
  final _quickAddController = TextEditingController();
  final _searchController = TextEditingController();
  final _quickAddFocus = FocusNode();
  final _searchFocus = FocusNode();
  final _listFocus = FocusNode();
  final _scrollController = ScrollController();
  String _search = '';
  bool _initialSelectionPending = true;

  @override
  void didUpdateWidget(covariant TaskListPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.collection != widget.collection ||
        oldWidget.listId != widget.listId) {
      _initialSelectionPending = true;
    }
  }

  @override
  void dispose() {
    _quickAddController.dispose();
    _searchController.dispose();
    _quickAddFocus.dispose();
    _searchFocus.dispose();
    _listFocus.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  AsyncValue<List<FlyTask>> _tasks() => switch (widget.collection) {
    TaskCollection.all => ref.watch(allTasksProvider),
    TaskCollection.today => ref.watch(todayWorkspaceTasksProvider),
    TaskCollection.inbox => ref.watch(inboxTasksProvider),
    TaskCollection.upcoming => ref.watch(upcomingTasksProvider),
    TaskCollection.custom => ref.watch(
      listTasksProvider(widget.listId ?? 'inbox'),
    ),
    TaskCollection.completed => ref.watch(completedTasksProvider),
    TaskCollection.trash => ref.watch(deletedTasksProvider),
  };

  bool get _canAdd =>
      widget.collection != TaskCollection.completed &&
      widget.collection != TaskCollection.trash;

  String _title(BuildContext context, List<FlyTaskList> lists) =>
      switch (widget.collection) {
        TaskCollection.all => context.l10n.isZh ? '全部任务' : 'All tasks',
        TaskCollection.today => context.l10n.t('today'),
        TaskCollection.inbox => context.l10n.t('inbox'),
        TaskCollection.upcoming => context.l10n.t('next7'),
        TaskCollection.completed => context.l10n.t('completed'),
        TaskCollection.trash => context.l10n.t('trash'),
        TaskCollection.custom =>
          lists.where((list) => list.id == widget.listId).firstOrNull?.name ??
              context.l10n.t('list'),
      };

  Future<void> _addTask() async {
    final title = _quickAddController.text.trim();
    if (title.isEmpty) return;
    final now = DateTime.now();
    final dueDate = switch (widget.collection) {
      TaskCollection.today => DateTime(now.year, now.month, now.day),
      TaskCollection.upcoming => DateTime(now.year, now.month, now.day),
      _ => null,
    };
    final task = await ref
        .read(taskRepositoryProvider)
        .createTask(
          title: title,
          listId: widget.listId ?? 'inbox',
          dueDate: dueDate,
        );
    _quickAddController.clear();
    if (!mounted) return;
    setState(() => _search = '');
    ref.read(workspaceDetailRequestProvider('tasks').notifier).state++;
    ref.read(selectedTaskIdProvider.notifier).state = task.id;
    _quickAddFocus.requestFocus();
  }

  void _beginAdd() {
    if (isPhoneLayout(context)) {
      _addOnPhone();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _quickAddFocus.requestFocus(),
    );
  }

  Future<void> _addOnPhone() async {
    final title = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _PhoneTaskCreation(
        listName: _title(
          context,
          ref.read(taskListsProvider).valueOrNull ?? [],
        ),
      ),
    );
    if (!mounted || title == null || title.trim().isEmpty) return;
    try {
      final day = ref.read(localTodayProvider);
      await ref
          .read(taskRepositoryProvider)
          .createTask(
            title: title,
            listId: widget.collection == TaskCollection.custom
                ? widget.listId ?? 'inbox'
                : 'inbox',
            dueDate:
                widget.collection == TaskCollection.today ||
                    widget.collection == TaskCollection.upcoming
                ? DateTime(day.year, day.month, day.day)
                : null,
          );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.l10n.isZh
                  ? '任务创建失败：$error'
                  : 'Unable to create task: $error',
            ),
          ),
        );
      }
    }
  }

  void _cancelAdd() {
    _quickAddController.clear();
    setState(() => _search = '');
    _quickAddFocus.unfocus();
  }

  KeyEventResult _handleKeys(KeyEvent event, List<FlyTask> tasks) {
    if (isPhoneLayout(context)) return KeyEventResult.ignored;
    if (event is! KeyDownEvent || _quickAddFocus.hasFocus) {
      return KeyEventResult.ignored;
    }
    final selectedId = ref.read(selectedTaskIdProvider);
    final index = tasks.indexWhere((task) => task.id == selectedId);

    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      if (tasks.isNotEmpty) {
        final next = index < 0 ? 0 : (index + 1).clamp(0, tasks.length - 1);
        ref.read(selectedTaskIdProvider.notifier).state = tasks[next].id;
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      if (tasks.isNotEmpty) {
        final next = index < 0 ? 0 : (index - 1).clamp(0, tasks.length - 1);
        ref.read(selectedTaskIdProvider.notifier).state = tasks[next].id;
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.delete &&
        index >= 0 &&
        widget.collection != TaskCollection.trash) {
      ref.read(taskRepositoryProvider).deleteTask(tasks[index].id);
      ref.read(selectedTaskIdProvider.notifier).state = null;
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.enter && _canAdd) {
      _beginAdd();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      ref.read(selectedTaskIdProvider.notifier).state = null;
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      workspaceSearchRequestProvider,
      (_, _) => (_canAdd ? _quickAddFocus : _searchFocus).requestFocus(),
    );
    final phone = isPhoneLayout(context);
    final tasks = _tasks();
    final query = _search.trim();
    final visibleTasks = (!phone && _canAdd) || query.isEmpty
        ? tasks
        : tasks.whenData(
            (items) => items
                .where(
                  (task) => FuzzyMatch.matches(_search, [
                    task.title,
                    task.description,
                  ]),
                )
                .toList(),
          );
    final searchTasks = !phone && _canAdd && query.isNotEmpty
        ? ref.watch(allTasksProvider).whenData((items) {
            final matches =
                items
                    .where(
                      (task) => FuzzyMatch.matches(query, [
                        task.title,
                        task.description,
                      ]),
                    )
                    .toList()
                  ..sort(compareTaskCreatedNewestFirst);
            return matches;
          })
        : null;
    final lists = ref.watch(taskListsProvider).valueOrNull ?? const [];
    final items =
        (searchTasks ?? visibleTasks).valueOrNull ?? const <FlyTask>[];
    final currentResult = searchTasks ?? visibleTasks;
    if (currentResult.hasValue &&
        !currentResult.isLoading &&
        !currentResult.hasError) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final selected = ref.read(selectedTaskIdProvider);
        if (selected != null && !items.any((task) => task.id == selected)) {
          ref
              .read(selectedTaskIdProvider.notifier)
              .state = widget.collection == TaskCollection.today
              ? items
                    .where(
                      (task) =>
                          !task.isCompleted &&
                          TaskDateRange.isToday(
                            task,
                            ref.read(localTodayProvider),
                          ),
                    )
                    .firstOrNull
                    ?.id
              : null;
        }
      });
    }
    final title = _title(context, lists);
    if (_initialSelectionPending &&
        query.isEmpty &&
        widget.collection != TaskCollection.trash &&
        MediaQuery.sizeOf(context).width >= FlyBreakpoints.expanded) {
      final loaded = tasks.valueOrNull;
      if (loaded != null && loaded.isNotEmpty) {
        final first = widget.collection == TaskCollection.today
            ? loaded
                      .where(
                        (task) => TaskDateRange.isToday(
                          task,
                          ref.read(localTodayProvider),
                        ),
                      )
                      .firstOrNull ??
                  (loaded
                          .where(
                            (task) => TaskDateRange.isOverdue(
                              task,
                              ref.read(localTodayProvider),
                            ),
                          )
                          .toList()
                        ..sort(compareTaskCreatedNewestFirst))
                      .firstOrNull
            : loaded.firstOrNull;
        _initialSelectionPending = false;
        if (first != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && ref.read(selectedTaskIdProvider) == null) {
              ref.read(selectedTaskIdProvider.notifier).state = first.id;
            }
          });
        }
      }
    }

    final page = LayoutBuilder(
      builder: (context, layout) => SafeArea(
        child: Focus(
          focusNode: _listFocus,
          autofocus: true,
          onKeyEvent: (_, event) => _handleKeys(event, items),
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                phone ? 16 : FlySpacing.lg,
                phone ? 0 : FlySpacing.lg,
                phone ? 16 : FlySpacing.lg,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!isPhoneLayout(context)) ...[
                    _ListHeader(
                      title: title,
                      tasks: tasks,
                      collection: widget.collection,
                    ),
                    const SizedBox(height: FlySpacing.md),
                  ],
                  if (_canAdd && !phone) ...[
                    Focus(
                      onKeyEvent: (_, event) {
                        if (event is KeyDownEvent &&
                            event.logicalKey == LogicalKeyboardKey.escape) {
                          _cancelAdd();
                          return KeyEventResult.handled;
                        }
                        return KeyEventResult.ignored;
                      },
                      child: TextField(
                        key: const ValueKey('quick-add-input'),
                        controller: _quickAddController,
                        focusNode: _quickAddFocus,
                        onChanged: (value) => setState(() => _search = value),
                        onSubmitted: (_) => _addTask(),
                        textInputAction: TextInputAction.done,
                        decoration: InputDecoration(
                          hintText: context.l10n.isZh
                              ? '搜索或新建任务'
                              : 'Search or create a task',
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 19,
                          ),
                          suffixIcon: query.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: context.l10n.isZh
                                      ? '清除输入'
                                      : 'Clear input',
                                  onPressed: _cancelAdd,
                                  icon: const Icon(Icons.close, size: 17),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: FlySpacing.xs),
                  ],
                  if (!_canAdd && !phone)
                    SizedBox(
                      height: 36,
                      child: TextField(
                        key: const ValueKey('task-search'),
                        controller: _searchController,
                        focusNode: _searchFocus,
                        onChanged: (value) => setState(() => _search = value),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: context.l10n.isZh ? '搜索任务' : 'Search tasks',
                          prefixIcon: const Icon(Icons.search, size: 17),
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 8,
                          ),
                        ),
                      ),
                    ),
                  if (!phone) const SizedBox(height: FlySpacing.xs),
                  if (_canAdd && !phone && query.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: FlySpacing.xs),
                      child: Row(
                        children: [
                          const Icon(Icons.keyboard_return, size: 14),
                          const SizedBox(width: FlySpacing.xs),
                          Expanded(
                            child: Text(
                              context.l10n.isZh
                                  ? '按 Enter 新建「$query」，或点击下方历史任务查看'
                                  : 'Press Enter to create "$query", or select a result below',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (_, area) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (widget.collection == TaskCollection.today &&
                              query.isEmpty)
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxHeight: area.maxHeight * .44,
                              ),
                              child: const SingleChildScrollView(
                                primary: false,
                                child: TodayBusiness(),
                              ),
                            ),
                          Expanded(
                            child: (searchTasks ?? visibleTasks).when(
                              data: (data) => data.isEmpty
                                  ? query.isNotEmpty
                                        ? Center(
                                            child: Text(
                                              _canAdd && !phone
                                                  ? context.l10n.isZh
                                                        ? '没有匹配的历史任务，按 Enter 新建'
                                                        : 'No matching tasks. Press Enter to create.'
                                                  : context.l10n.isZh
                                                  ? '没有匹配的任务'
                                                  : 'No matching tasks',
                                            ),
                                          )
                                        : _canAdd
                                        ? WorkspaceEmptyState(
                                            icon: Icons.task_alt,
                                            title: context.l10n.t('emptyTitle'),
                                            actionLabel: context.l10n.t(
                                              'addTask',
                                            ),
                                            onCreate: _beginAdd,
                                          )
                                        : _EmptyTasks(
                                            collection: widget.collection,
                                          )
                                  : searchTasks != null
                                  ? _TaskSearchResults(
                                      tasks: data,
                                      lists: lists,
                                    )
                                  : _TaskRows(
                                      key: ValueKey(
                                        'task-collection-${widget.collection.name}-${widget.listId}',
                                      ),
                                      tasks: data,
                                      lists: lists,
                                      scrollController: _scrollController,
                                      collection: widget.collection,
                                    ),
                              loading: () => const Center(
                                child: CircularProgressIndicator.adaptive(),
                              ),
                              error: (error, stack) => Center(
                                child: Text(
                                  context.l10n.error(
                                    context.l10n.t('list'),
                                    error,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return phone
        ? MobileWorkspaceActions(
            actionId: 'task',
            headerActions: const [MobileSyncButton(compact: true)],
            belowHeader: const TaskViewLinks(
              current: 'tasks',
              inPhoneToolbar: true,
            ),
            query: _search,
            searchHint: context.l10n.isZh ? '搜索任务' : 'Search tasks',
            onSearchChanged: (value) => setState(() => _search = value),
            onAdd: _canAdd ? _beginAdd : null,
            addLabel: context.l10n.t('addTask'),
            child: page,
          )
        : MovableCreateButton(
            actionKey: 'task-add-button',
            label: context.l10n.t('addTask'),
            onPressed: _canAdd ? _beginAdd : null,
            child: page,
          );
  }
}

class _PhoneTaskCreation extends StatefulWidget {
  const _PhoneTaskCreation({required this.listName});
  final String listName;
  @override
  State<_PhoneTaskCreation> createState() => _PhoneTaskCreationState();
}

class _PhoneTaskCreationState extends State<_PhoneTaskCreation> {
  final controller = TextEditingController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: EdgeInsets.fromLTRB(
      16,
      8,
      16,
      MediaQuery.viewInsetsOf(context).bottom + 16,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.l10n.t('addTask'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        Text(widget.listName, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        TextField(
          key: const ValueKey('phone-task-title'),
          controller: controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: context.l10n.isZh ? '任务名称' : 'Task name',
          ),
          onSubmitted: (value) {
            if (value.trim().isNotEmpty) Navigator.pop(context, value.trim());
          },
        ),
        const SizedBox(height: 12),
        FilledButton(
          key: const ValueKey('phone-create-task'),
          onPressed: () {
            if (controller.text.trim().isNotEmpty) {
              Navigator.pop(context, controller.text.trim());
            }
          },
          child: Text(context.l10n.isZh ? '创建' : 'Create'),
        ),
      ],
    ),
  );
}

class _ListHeader extends StatelessWidget {
  const _ListHeader({
    required this.title,
    required this.tasks,
    required this.collection,
  });

  final String title;
  final AsyncValue<List<FlyTask>> tasks;
  final TaskCollection collection;

  @override
  Widget build(BuildContext context) {
    final values = tasks.valueOrNull;
    final count = values == null
        ? null
        : collection == TaskCollection.completed ||
              collection == TaskCollection.trash
        ? values.length
        : values.where((task) => !task.isCompleted).length;
    final compact = useCompactLayout(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          if (compact) const TaskViewLinks(current: 'tasks'),
          if (count != null && !compact)
            Text(
              collection == TaskCollection.completed ||
                      collection == TaskCollection.trash
                  ? context.l10n.taskCount(count)
                  : context.l10n.openCount(count),
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }
}

class _TaskSearchResults extends ConsumerWidget {
  const _TaskSearchResults({required this.tasks, required this.lists});

  final List<FlyTask> tasks;
  final List<FlyTaskList> lists;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedId = ref.watch(selectedTaskIdProvider);
    return ListView.builder(
      itemCount: tasks.length,
      itemBuilder: (context, index) {
        final task = tasks[index];
        final listName = lists
            .where((list) => list.id == task.listId)
            .firstOrNull
            ?.name;
        final metadata = [
          ?listName,
          if (task.isCompleted)
            context.l10n.t('completed')
          else if (task.dueDate != null)
            context.l10n.shortDate(task.dueDate!),
        ];
        return Material(
          type: MaterialType.transparency,
          child: ListTile(
            key: ValueKey('task-search-result-${task.id}'),
            dense: true,
            selected: selectedId == task.id,
            leading: Icon(
              task.isCompleted ? Icons.check_circle_outline : Icons.history,
              size: 20,
            ),
            title: FlyTaskTitle(task: task),
            subtitle: metadata.isEmpty ? null : Text(metadata.join(' · ')),
            trailing: const Icon(Icons.chevron_right, size: 18),
            onTap: () {
              ref
                  .read(workspaceDetailRequestProvider('tasks').notifier)
                  .state++;
              ref.read(selectedTaskIdProvider.notifier).state = task.id;
              if (MediaQuery.sizeOf(context).width < FlyBreakpoints.splitPane) {
                context.push('/task/${task.id}');
              }
            },
          ),
        );
      },
    );
  }
}

class _TaskRows extends ConsumerWidget {
  const _TaskRows({
    super.key,
    required this.tasks,
    required this.lists,
    required this.scrollController,
    required this.collection,
  });

  final List<FlyTask> tasks;
  final List<FlyTaskList> lists;
  final ScrollController scrollController;
  final TaskCollection collection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (collection == TaskCollection.today) {
      final day = ref.watch(localTodayProvider);
      final today = tasks.where((t) => TaskDateRange.isToday(t, day)).toList();
      final overdue =
          tasks.where((t) => TaskDateRange.isOverdue(t, day)).toList()
            ..sort(compareTaskCreatedNewestFirst);
      final rows = <Object>[
        'today',
        ...today,
        if (overdue.isNotEmpty) ...['overdue', ...overdue],
      ];
      return FlyAnimatedRecords<Object>(
        items: rows,
        identity: (item) => item is FlyTask ? item.id : 'section-$item',
        controller: scrollController,
        padding: EdgeInsets.only(bottom: isPhoneLayout(context) ? 104 : 0),
        itemBuilder: (context, item) {
          if (item is String) {
            return ListTile(
              dense: true,
              title: Text(
                '${context.l10n.t(item)}  ${item == 'today' ? today.length : overdue.length}',
              ),
              trailing: item == 'overdue'
                  ? TextButton(
                      onPressed: () =>
                          _postponeTasks(context, ref, overdue, confirm: true),
                      child: Text(context.l10n.t('postponeAll')),
                    )
                  : null,
            );
          }
          final task = item as FlyTask;
          return _TaskRow(
            key: ValueKey(task.id),
            task: task,
            index: 0,
            reorderable: false,
            lists: lists,
            collection: collection,
          );
        },
      );
    }
    final completedView =
        collection == TaskCollection.completed ||
        collection == TaskCollection.trash;
    final completed = completedView
        ? <FlyTask>[]
        : tasks.where((task) => task.isCompleted).toList();
    final pending = completedView
        ? tasks
        : tasks.where((task) => !task.isCompleted).toList();
    final list = FlyAnimatedRecords<Object>(
      items: [...pending, if (completed.isNotEmpty) completed],
      identity: (item) => item is FlyTask ? item.id : 'completed-group',
      controller: scrollController,
      padding: EdgeInsets.only(bottom: isPhoneLayout(context) ? 104 : 0),
      itemBuilder: (context, item) {
        if (item is FlyTask) {
          return _TaskRow(
            key: ValueKey(item.id),
            task: item,
            index: 0,
            lists: lists,
            collection: collection,
          );
        }
        return ExpansionTile(
          title: Text('${context.l10n.t('completed')} ${completed.length}'),
          children: [
            for (final task in completed)
              _TaskRow(
                key: ValueKey(task.id),
                task: task,
                index: 0,
                lists: lists,
                collection: collection,
              ),
          ],
        );
      },
    );
    return Scrollbar(controller: scrollController, child: list);
  }
}

class _TaskRow extends ConsumerWidget {
  const _TaskRow({
    required this.task,
    required this.index,
    required this.lists,
    required this.collection,
    this.reorderable = false,
    super.key,
  });

  final FlyTask task;
  final bool reorderable;
  final int index;
  final List<FlyTaskList> lists;
  final TaskCollection collection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(selectedTaskIdProvider) == task.id;
    final date = task.dueDate;
    final inTrash = collection == TaskCollection.trash;
    return FlyTaskRowSurface(
      compact: ref.watch(workspacePreferencesProvider).compactRows,
      task: task,
      metadata: isPhoneLayout(context)
          ? lists.where((l) => l.id == task.listId).firstOrNull?.name
          : null,
      selected: !inTrash && selected,
      disabled: inTrash,
      dateLabel: date == null ? null : context.l10n.shortDate(date),
      onTap: inTrash ? () {} : () => _open(context, ref),
      onCompletedAt: inTrash
          ? null
          : (value, position) => completeTaskWithFeedback(
              context,
              ref,
              task.id,
              value,
              globalPosition: position,
            ),
      onSecondaryTapDown: (details) => inTrash
          ? _showTrashContextMenu(context, ref, details.globalPosition)
          : _showContextMenu(context, ref, details.globalPosition),
      trailing: inTrash
          ? IconButton(
              tooltip: context.l10n.t('restore'),
              onPressed: () =>
                  ref.read(taskRepositoryProvider).restoreTask(task.id),
              icon: const Icon(Icons.restore, size: 18),
            )
          : !reorderable
          ? null
          : ReorderableDragStartListener(
              index: index,
              child: const SizedBox(
                width: 30,
                child: Icon(Icons.drag_indicator, size: 17),
              ),
            ),
    );
  }

  void _open(BuildContext context, WidgetRef ref) {
    ref.read(workspaceDetailRequestProvider('tasks').notifier).state++;
    ref.read(selectedTaskIdProvider.notifier).state = task.id;
    if (MediaQuery.sizeOf(context).width < FlyBreakpoints.splitPane) {
      context.push('/task/${task.id}');
    }
  }

  Future<void> _showContextMenu(
    BuildContext context,
    WidgetRef ref,
    Offset position,
  ) async {
    final entries = <PopupMenuEntry<String>>[
      if (TaskDateRange.isOverdue(task, ref.read(localTodayProvider)))
        PopupMenuItem(
          value: 'postpone',
          child: Text(context.l10n.t('postponeToday')),
        ),
      PopupMenuItem(
        value: 'delete',
        child: Text(
          context.l10n.t('deleteTask'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
    ];
    final action = await showMenu<String>(
      context: context,
      position: flyMenuAnchor(context, position),
      items: entries,
    );
    if (action == null || !context.mounted) return;
    if (action == 'delete') {
      await deleteTaskWithConfirmation(context, ref, task);
    } else if (action == 'postpone') {
      await _postponeTasks(context, ref, [task]);
    }
  }

  Future<void> _showTrashContextMenu(
    BuildContext context,
    WidgetRef ref,
    Offset position,
  ) async {
    final action = await showMenu<String>(
      context: context,
      position: flyMenuAnchor(context, position),
      items: [
        PopupMenuItem(value: 'restore', child: Text(context.l10n.t('restore'))),
        PopupMenuItem(
          value: 'deleteForever',
          child: Text(
            context.l10n.t('deleteForever'),
            style: const TextStyle(color: FlyColors.danger),
          ),
        ),
      ],
    );
    if (action == 'restore') {
      await ref.read(taskRepositoryProvider).restoreTask(task.id);
      return;
    }
    if (action != 'deleteForever' || !context.mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.t('deleteForeverTitle')),
        content: Text(context.l10n.t('deleteForeverBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.l10n.t('deleteForever')),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(taskRepositoryProvider).deleteTaskPermanently(task.id);
    }
  }
}

Future<void> _postponeTasks(
  BuildContext context,
  WidgetRef ref,
  List<FlyTask> tasks, {
  bool confirm = false,
}) async {
  if (confirm) {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(context.l10n.t('postponeAll')),
        content: Text(
          context.l10n
              .t('postponeConfirm')
              .replaceAll('{count}', '${tasks.length}'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(context.l10n.t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(context.l10n.t('confirm')),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
  }
  try {
    await ref
        .read(taskRepositoryProvider)
        .postponeOverdueTasks(
          tasks.map((t) => t.id).toList(),
          ref.read(localTodayProvider),
        );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }
}

class _EmptyTasks extends StatelessWidget {
  const _EmptyTasks({required this.collection});

  final TaskCollection collection;

  @override
  Widget build(BuildContext context) {
    final (icon, titleKey, bodyKey) = switch (collection) {
      TaskCollection.completed => (
        Icons.task_alt,
        'emptyCompletedTitle',
        'emptyCompletedBody',
      ),
      TaskCollection.trash => (
        Icons.delete_outline,
        'emptyTrashTitle',
        'emptyTrashBody',
      ),
      _ => (Icons.check_circle_outline, 'emptyTitle', 'emptyBody'),
    };
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 260),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: FlySpacing.sm),
            Text(
              context.l10n.t(titleKey),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: FlySpacing.xs),
            Text(
              context.l10n.t(bodyKey),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
