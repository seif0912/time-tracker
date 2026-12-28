import 'package:flutter/material.dart';

import '../../../../core/services/database/app_database.dart';
import '../../../../core/widgets/task_card.dart';
import '../../../timer/domain/recently_tracked_task.dart';
import '../../../timer/domain/time_summary.dart';

class SwitchTaskBottomSheet extends StatelessWidget {
  const SwitchTaskBottomSheet({
    super.key,
    required this.currentTask,
    required this.tasks,
    required this.recentTasks,
    required this.allTimeSummaries,
    required this.todaySummaries,
    required this.selectedTaskId,
    required this.onViewAll,
  });

  final Task? currentTask;
  final List<Task> tasks;
  final List<RecentlyTrackedTask> recentTasks;
  final Map<int, TimeSummary> allTimeSummaries;
  final Map<int, TimeSummary> todaySummaries;
  final int? selectedTaskId;
  final VoidCallback onViewAll;

  static Future<int?> show(
    BuildContext context, {
    required Task? currentTask,
    required List<Task> tasks,
    required List<RecentlyTrackedTask> recentTasks,
    required Map<int, TimeSummary> allTimeSummaries,
    required Map<int, TimeSummary> todaySummaries,
    required int? selectedTaskId,
    required VoidCallback onViewAll,
  }) {
    return showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      builder: (_) => SwitchTaskBottomSheet(
        currentTask: currentTask,
        tasks: tasks,
        recentTasks: recentTasks,
        allTimeSummaries: allTimeSummaries,
        todaySummaries: todaySummaries,
        selectedTaskId: selectedTaskId,
        onViewAll: onViewAll,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final availableTasks = tasks
        .where((task) => !task.archived && !task.completed)
        .toList();

    final availableTaskIds = availableTasks.map((task) => task.id).toSet();

    final recentItems = <Task>[];

    for (final recent in recentTasks) {
      if (recent.taskId == currentTask?.id) continue;
      if (!availableTaskIds.contains(recent.taskId)) continue;

      final task = availableTasks.firstWhere(
        (task) => task.id == recent.taskId,
      );

      recentItems.add(task);

      if (recentItems.length == 3) break;
    }

    return SafeArea(
      top: false,
      child: Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.78,
        ),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border.all(color: isDark ? Colors.white12 : Colors.black12),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 12, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Switch task',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),

            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                children: [
                  // Current task
                  if (currentTask != null) ...[
                    _sectionTitle(context, 'CURRENT TASK'),
                    const SizedBox(height: 10),
                    TaskCard(
                      task: currentTask!,
                      selected: true,
                      canSelect: false,
                      totalSeconds:
                          allTimeSummaries[currentTask!.id]?.totalSeconds ?? 0,
                      todaySeconds:
                          todaySummaries[currentTask!.id]?.totalSeconds ?? 0,
                      onTap: () {},
                      onSelectionTap: null,
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Recent tasks
                  _sectionTitle(context, 'RECENT TASKS'),
                  const SizedBox(height: 10),

                  if (recentItems.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: Text(
                          'No other recently tracked tasks.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    )
                  else
                    ...recentItems.map(
                      (task) => Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: TaskCard(
                          task: task,
                          selected: selectedTaskId == task.id,
                          canSelect: true,
                          totalSeconds:
                              allTimeSummaries[task.id]?.totalSeconds ?? 0,
                          todaySeconds:
                              todaySummaries[task.id]?.totalSeconds ?? 0,
                          onTap: () => Navigator.pop(context, task.id),
                          onSelectionTap: () => Navigator.pop(context, task.id),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Footer
            Divider(height: 1, color: isDark ? Colors.white12 : Colors.black12),

            InkWell(
              onTap: onViewAll,
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(24),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 17,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.format_list_bulleted_rounded,
                      size: 19,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'View all tasks',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    const Icon(Icons.north_east_rounded, size: 17),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Text(
      title,
      style: TextStyle(
        color: isDark ? Colors.white70 : Colors.black54,
        fontSize: 12,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.4,
      ),
    );
  }
}
