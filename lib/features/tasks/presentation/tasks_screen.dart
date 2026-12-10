import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/services/database/app_database.dart';
// import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/app_page_header.dart';
// import '../../../core/widgets/surfaces/app_glass_card.dart';
import '../../timer/domain/time_summary.dart';
import '../../timer/presentation/time_summary_controller.dart';
import '../../timer/presentation/timer_controller.dart';
import 'archived_tasks_provider.dart';
import 'selected_task_provider.dart';
import 'task_controller.dart';
import 'widgets/task_filter_dropdown.dart';

import '../../../core/widgets/task_card.dart';

class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  TaskFilter _selectedFilter = TaskFilter.all;

  Future<void> _refresh() async {
    ref.invalidate(taskTimeSummariesProvider);
    ref.invalidate(taskControllerProvider);
    ref.invalidate(archivedTasksProvider);

    await Future.wait([
      ref.read(taskTimeSummariesProvider.future),
      ref.read(taskControllerProvider.future),
      ref.read(archivedTasksProvider.future),
    ]);
  }

  void _openTask(int taskId) {
    context.push('/tasks/$taskId');
  }

  void _toggleTaskSelection(int taskId) {
    final runningTaskId = ref
        .read(timerControllerProvider)
        .runningSession
        ?.taskId;

    if (runningTaskId != null && runningTaskId != taskId) {
      return;
    }

    ref.read(selectedTaskIdProvider.notifier).toggle(taskId);
  }

  @override
  Widget build(BuildContext context) {
    final tasksAsync = ref.watch(taskControllerProvider);
    final archivedTasksAsync = ref.watch(archivedTasksProvider);
    final summariesAsync = ref.watch(taskTimeSummariesProvider);
    final selectedTaskId = ref.watch(selectedTaskIdProvider);

    final timerState = ref.watch(timerControllerProvider);
    final runningTaskId = timerState.runningSession?.taskId;

    return AppBackground(
      child: SafeArea(
        child: Column(
          children: [
            AppPageHeader(
              title: 'Tasks',
              isPro: false,
              onSettingsTap: () {
                Scaffold.of(context).openEndDrawer();
              },
              onPlanTap: () => context.push('/upgrade'),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'What gets measured,\ngets accomplished.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  TaskFilterDropdown(
                    value: _selectedFilter,
                    onChanged: (filter) {
                      setState(() {
                        _selectedFilter = filter;
                      });
                    },
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: () => context.push('/tasks/search'),
                    icon: const Icon(Icons.search_rounded),
                    tooltip: 'Search tasks',
                  ),
                  const SizedBox(width: 8),
                  AppIconButton(
                    icon: Icons.add_rounded,
                    tooltip: 'Create task',
                    onTap: () => context.push('/tasks/create'),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            Expanded(
              child: tasksAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stackTrace) => _buildErrorState(error),
                data: (tasks) {
                  if (_selectedFilter == TaskFilter.archived) {
                    return archivedTasksAsync.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (error, stackTrace) => _buildErrorState(error),
                      data: (archivedTasks) {
                        if (archivedTasks.isEmpty) {
                          return _buildEmptyState();
                        }

                        return summariesAsync.when(
                          loading: () =>
                              const Center(child: CircularProgressIndicator()),
                          error: (error, stackTrace) => _buildErrorState(error),
                          data: (summaries) => _buildArchivedList(
                            archivedTasks,
                            summaries.$1,
                            summaries.$2,
                          ),
                        );
                      },
                    );
                  }

                  final availableTasks = tasks
                      .where((task) => !task.archived)
                      .toList();

                  final activeTasks = availableTasks
                      .where((task) => !task.completed)
                      .toList();

                  final completedTasks = availableTasks
                      .where((task) => task.completed)
                      .toList();

                  final showActive = _selectedFilter != TaskFilter.completed;
                  final showCompleted = _selectedFilter != TaskFilter.active;

                  final hasVisibleTasks =
                      (showActive && activeTasks.isNotEmpty) ||
                      (showCompleted && completedTasks.isNotEmpty);

                  if (!hasVisibleTasks) {
                    return _buildEmptyState();
                  }

                  return summariesAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, stackTrace) => _buildErrorState(error),
                    data: (summaries) {
                      final allTimeSummaries = summaries.$1;
                      final todaySummaries = summaries.$2;

                      return RefreshIndicator(
                        onRefresh: _refresh,
                        child: ListView(
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          ),
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                          children: [
                            if (showActive) ...[
                              _buildSectionHeader(
                                'ACTIVE',
                                count: activeTasks.length,
                              ),
                              const SizedBox(height: 12),
                              if (activeTasks.isEmpty)
                                _buildSectionEmptyState('No active tasks')
                              else
                                ...activeTasks.map(
                                  (task) => Padding(
                                    padding: const EdgeInsets.only(bottom: 9),
                                    child: TaskCard(
                                      task: task,
                                      selected: selectedTaskId == task.id,
                                      canSelect:
                                          runningTaskId == null ||
                                          runningTaskId == task.id,
                                      totalSeconds:
                                          allTimeSummaries[task.id]
                                              ?.totalSeconds ??
                                          0,
                                      todaySeconds:
                                          todaySummaries[task.id]
                                              ?.totalSeconds ??
                                          0,
                                      onTap: () => _openTask(task.id),
                                      onSelectionTap: () =>
                                          _toggleTaskSelection(task.id),
                                    ),
                                  ),
                                ),
                              if (showCompleted) const SizedBox(height: 24),
                            ],
                            if (showCompleted) ...[
                              _buildSectionHeader(
                                'COMPLETED',
                                count: completedTasks.length,
                              ),
                              const SizedBox(height: 12),
                              if (completedTasks.isEmpty)
                                _buildSectionEmptyState('No completed tasks')
                              else
                                ...completedTasks.map(
                                  (task) => Padding(
                                    padding: const EdgeInsets.only(bottom: 9),
                                    child: TaskCard(
                                      task: task,
                                      completed: true,
                                      selected: false,
                                      canSelect: false,
                                      totalSeconds:
                                          allTimeSummaries[task.id]
                                              ?.totalSeconds ??
                                          0,
                                      todaySeconds:
                                          todaySummaries[task.id]
                                              ?.totalSeconds ??
                                          0,
                                      onTap: () => _openTask(task.id),
                                      onSelectionTap: null,
                                    ),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, {required int count}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Row(
      children: [
        Text(
          title,
          style: TextStyle(
            color: isDark ? Colors.white : Colors.black,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(width: 8),
        Text(
          count.toString(),
          style: TextStyle(
            color: isDark ? Colors.white54 : Colors.black45,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final message = switch (_selectedFilter) {
      TaskFilter.all => 'No tasks yet',
      TaskFilter.active => 'No active tasks',
      TaskFilter.completed => 'No completed tasks yet',
      TaskFilter.archived => 'No archived tasks',
    };

    final description = switch (_selectedFilter) {
      TaskFilter.all => 'Create your first task to start tracking your time.',
      TaskFilter.active => 'All your tasks are completed. Nice work!',
      TaskFilter.completed => 'Completed tasks will appear here.',
      TaskFilter.archived => 'No archived tasks',
    };

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.checklist_rounded,
              size: 42,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
            const SizedBox(height: 14),
            Text(
              message,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              description,
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            if (_selectedFilter == TaskFilter.all) ...[
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => context.push('/tasks/create'),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Create task'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSectionEmptyState(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(message, style: Theme.of(context).textTheme.bodySmall),
    );
  }

  Widget _buildErrorState(Object? error) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 32),
            const SizedBox(height: 12),
            const Text('Could not load your tasks.'),
            const SizedBox(height: 8),
            if (error != null)
              Text(
                error.toString(),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: 16),
            TextButton(onPressed: _refresh, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }

  Widget _buildArchivedList(
    List<Task> archivedTasks,
    Map<int, TimeSummary> allTimeSummaries,
    Map<int, TimeSummary> todaySummaries,
  ) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          _buildSectionHeader('ARCHIVED', count: archivedTasks.length),
          const SizedBox(height: 12),
          ...archivedTasks.map(
            (task) => Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: TaskCard(
                task: task,
                archived: true,
                completed: task.completed,
                selected: false,
                canSelect: false,
                totalSeconds: allTimeSummaries[task.id]?.totalSeconds ?? 0,
                todaySeconds: todaySummaries[task.id]?.totalSeconds ?? 0,
                onTap: () => _openTask(task.id),
                onSelectionTap: null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
