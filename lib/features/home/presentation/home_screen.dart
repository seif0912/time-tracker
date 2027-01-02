import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/app_page_header.dart';
import '../../tasks/data/task_providers.dart';
import '../../tasks/presentation/selected_task_provider.dart';
import '../../timer/data/time_entry_providers.dart';
import '../../timer/domain/timer_state.dart';
import '../../timer/presentation/timer_controller.dart';
import 'providers/today_time_stats_provider.dart';
import 'widgets/home_timer_widget.dart';
import 'widgets/home_quick_actions.dart';
import 'widgets/home_recent_entries.dart';
import 'widgets/home_today_overview.dart';
import 'widgets/home_ai_insights.dart';
import '../../../core/theme/app_colors.dart';
import '../../tasks/presentation/widgets/manual_session_bottom_sheet.dart';
import '../../../core/sync/sync_controller.dart';

import '../../timer/presentation/time_summary_controller.dart';
import 'widgets/switch_task_bottom_sheet.dart';
import 'widgets/home_more_bottom_sheet.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static const int _dailyGoalSeconds = 12 * 60 * 60;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timerState = ref.watch(timerControllerProvider);
    final selectedTaskId = ref.watch(selectedTaskIdProvider);

    final tasksAsync = ref.watch(userTasksProvider);
    final recentTasksAsync = ref.watch(recentlyTrackedTasksProvider);
    final todayStatsAsync = ref.watch(todayTimeStatsProvider);

    final timerController = ref.read(timerControllerProvider.notifier);

    final tasks = tasksAsync.asData?.value ?? [];
    final recentTasks = recentTasksAsync.asData?.value ?? [];

    // ---------------------------------------------------------------
    // Timer and task selection
    // ---------------------------------------------------------------

    // A running or paused session always takes priority over selection.
    final runningSession = timerState.runningSession;

    final pausedSessions =
        timerState.sessions.values
            .where((session) => session.status == TimerStatus.paused)
            .toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

    final selectedSession =
        runningSession ??
        (pausedSessions.isNotEmpty ? pausedSessions.first : null);

    // When there is no active session, use the shared task selection.
    final effectiveTaskId = selectedSession?.taskId ?? selectedTaskId;

    final selectedTask = effectiveTaskId != null
        ? tasks.where((task) => task.id == effectiveTaskId).firstOrNull
        : null;

    // Fallback to the first task only when nothing is selected.
    final taskToDisplay =
        selectedTask ?? (tasks.isNotEmpty ? tasks.first : null);

    final isRunning = selectedSession?.status == TimerStatus.running;
    final isPaused = selectedSession?.status == TimerStatus.paused;

    final elapsedSeconds = selectedSession?.totalElapsedSeconds ?? 0;

    // Any existing session, including paused, blocks another task.
    final hasAnySession = timerState.sessions.isNotEmpty;

    // ---------------------------------------------------------------
    // Recently tracked tasks
    // ---------------------------------------------------------------

    final activeTaskIds = tasks.map((task) => task.id).toSet();

    final recentItems = recentTasks.map((task) {
      final isTaskActive = activeTaskIds.contains(task.taskId);

      return RecentTimeEntryItem(
        taskId: task.taskId,
        taskName: task.taskName,
        categoryName: task.category,
        icon: _categoryIcon(task.category),
        totalDuration: _formatDuration(task.totalDurationSeconds),
        onResume: !isTaskActive || hasAnySession
            ? null
            : () {
                ref.read(selectedTaskIdProvider.notifier).select(task.taskId);
                timerController.start(taskId: task.taskId);
              },
      );
    }).toList();

    // ---------------------------------------------------------------
    // Today's analytics
    // ---------------------------------------------------------------

    final todayStats = todayStatsAsync.asData?.value;

    final todayTotalSeconds = todayStats?.totalSeconds ?? 0;

    final hourlySeconds = todayStats?.hourlySeconds ?? List<int>.filled(24, 0);

    final maxHourlySeconds = hourlySeconds.fold<int>(
      0,
      (maximum, seconds) => seconds > maximum ? seconds : maximum,
    );

    final hourlyActivity = hourlySeconds.map((seconds) {
      if (maxHourlySeconds == 0) return 0.0;
      return seconds / maxHourlySeconds;
    }).toList();

    final todayProgress = (todayTotalSeconds / _dailyGoalSeconds)
        .clamp(0.0, 1.0)
        .toDouble();

    // ---------------------------------------------------------------
    // UI
    // ---------------------------------------------------------------

    return AppBackground(
      child: SafeArea(
        child: Column(
          children: [
            AppPageHeader(
              title: 'Good Morning',
              subtitle: 'Small Steps, Big Progress.',
              subtitleBelowHeader: false,
              titleStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontSize: 16,
                fontWeight: FontWeight.w400,
              ),
              subtitleStyle: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w400,
              ),
              onSettingsTap: () {
                Scaffold.of(context).openEndDrawer();
              },
            ),

            Expanded(
              child: RefreshIndicator(
                onRefresh: () => _refreshHome(ref),
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Timer
                      HomeTimerWidget(
                        taskName:
                            taskToDisplay?.name ??
                            (tasksAsync.isLoading
                                ? 'Loading tasks...'
                                : 'No tasks yet'),
                        taskIcon: _categoryIcon(taskToDisplay?.category),
                        elapsedTime: _formatClockDuration(elapsedSeconds),
                        isRunning: isRunning,
                        taskColor: taskToDisplay == null
                            ? null
                            : _parseTaskColor(taskToDisplay.color),

                        isPaused: isPaused,
                        onToggle: taskToDisplay == null
                            ? null
                            : () {
                                final taskId = taskToDisplay.id;

                                if (isPaused) {
                                  timerController.resume(taskId);
                                } else {
                                  ref
                                      .read(selectedTaskIdProvider.notifier)
                                      .select(taskId);

                                  timerController.start(taskId: taskId);
                                }
                              },
                        onPause: selectedSession == null
                            ? null
                            : () =>
                                  timerController.pause(selectedSession.taskId),
                        onStop: selectedSession == null
                            ? null
                            : () async {
                                final taskId = selectedSession.taskId;

                                await timerController.stop(taskId);

                                // Retain the task after stopping.
                                ref
                                    .read(selectedTaskIdProvider.notifier)
                                    .select(taskId);

                                ref.invalidate(recentlyTrackedTasksProvider);
                                ref.invalidate(todayTimeStatsProvider);
                              },
                      ),

                      const SizedBox(height: 16),

                      // Quick actions
                      HomeQuickActions(
                        onAddTask: () {
                          context.push('/tasks/create');
                        },
                        onAddTime: () async {
                          if (taskToDisplay == null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Create a task before adding time.',
                                ),
                              ),
                            );
                            return;
                          }

                          final saved = await ManualSessionBottomSheet.show(
                            context,
                            taskId: taskToDisplay.id,
                          );

                          if (saved == true) {
                            ref.invalidate(todayTimeStatsProvider);
                            ref.invalidate(taskTimeSummariesProvider);
                            ref.invalidate(recentlyTrackedTasksProvider);
                            ref.invalidate(switchTaskRecentTasksProvider);
                          }
                        },
                        onSwitchTask: () async {
                          // Prevent opening while a running or paused session exists.
                          if (ref
                              .read(timerControllerProvider)
                              .sessions
                              .isNotEmpty) {
                            return;
                          }

                          try {
                            final recentTasks = await ref.read(
                              switchTaskRecentTasksProvider.future,
                            );

                            final summaries = await ref.read(
                              taskTimeSummariesProvider.future,
                            );

                            // Ensure the HomeScreen still exists after async operations.
                            if (!context.mounted) return;

                            final result = await SwitchTaskBottomSheet.show(
                              context,
                              currentTask: taskToDisplay,
                              tasks: tasks,
                              recentTasks: recentTasks,
                              allTimeSummaries: summaries.$1,
                              todaySummaries: summaries.$2,
                              selectedTaskId: selectedTaskId,
                              onViewAll: () {
                                Navigator.pop(context);
                                context.push('/tasks');
                              },
                            );

                            if (!context.mounted) return;

                            if (result != null) {
                              ref
                                  .read(selectedTaskIdProvider.notifier)
                                  .select(result);
                            }
                          } catch (error) {
                            if (!context.mounted) return;

                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Could not load recent tasks. Please try again.',
                                ),
                              ),
                            );
                          }
                        },
                        onMore: () async {
                          final taskId =
                              selectedSession?.taskId ?? taskToDisplay?.id;

                          if (taskId == null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Create a task before using more actions.',
                                ),
                              ),
                            );
                            return;
                          }

                          await HomeMoreBottomSheet.show(
                            context,
                            taskId: taskId,
                            hasSession: selectedSession != null,
                            onDiscard: () async {
                              // A discard action is only available when a session exists.
                              final session = selectedSession;
                              if (session == null) return;

                              await timerController.reset(session.taskId);

                              ref.invalidate(recentlyTrackedTasksProvider);
                              ref.invalidate(todayTimeStatsProvider);
                            },
                          );
                        },
                        canSwitchTask: timerState.sessions.isEmpty,
                      ),

                      const SizedBox(height: 16),

                      // Recently tracked tasks
                      HomeRecentEntries(entries: recentItems, onViewAll: () {}),

                      const SizedBox(height: 16),

                      // Today's real tracking statistics
                      HomeTodayOverview(
                        totalTime: _formatClockHoursMinutes(todayTotalSeconds),
                        goalTime: '12h',
                        progress: todayProgress,
                        hourlyActivity: hourlyActivity,
                      ),

                      const SizedBox(height: 16),

                      // AI Insights
                      HomeAiInsights(onTap: () => context.push('/upgrade')),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------
  // Formatting helpers
  // ---------------------------------------------------------------

  static String _formatDuration(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;

    if (hours > 0) return '${hours}h ${minutes}m';
    if (minutes > 0) return '${minutes}m';

    return '${totalSeconds}s';
  }

  static String _formatClockDuration(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;

    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  static String _formatClockHoursMinutes(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;

    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}';
  }

  static IconData _categoryIcon(String? category) {
    switch (category?.toLowerCase()) {
      case 'development':
      case 'programming':
      case 'coding':
        return Icons.code_rounded;

      case 'design':
        return Icons.brush_outlined;

      case 'study':
      case 'learning':
        return Icons.school_outlined;

      case 'personal':
        return Icons.person_outline_rounded;

      case 'work':
      default:
        return Icons.work_outline_rounded;
    }
  }

  static Color _parseTaskColor(String? value) {
    if (value == null || value.isEmpty) {
      return AppColors.primary;
    }

    final hex = value.replaceFirst('#', '');
    final normalized = hex.length == 6 ? 'FF$hex' : hex;
    final parsed = int.tryParse(normalized, radix: 16);

    return parsed == null ? AppColors.primary : Color(parsed);
  }

  Future<void> _refreshHome(WidgetRef ref) async {
    await ref.read(syncControllerProvider.notifier).sync();

    ref.invalidate(userTasksProvider);
    ref.invalidate(recentlyTrackedTasksProvider);
    ref.invalidate(todayTimeStatsProvider);
    ref.invalidate(taskTimeSummariesProvider);
    ref.invalidate(switchTaskRecentTasksProvider);

    await Future.wait([
      ref.read(userTasksProvider.future),
      ref.read(recentlyTrackedTasksProvider.future),
      ref.read(todayTimeStatsProvider.future),
    ]);
  }
}
