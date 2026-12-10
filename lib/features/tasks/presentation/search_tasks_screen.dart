import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/services/database/app_database.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/surfaces/app_glass_card.dart';
import '../../timer/domain/time_summary.dart';
import '../../timer/presentation/time_summary_controller.dart';
import '../../timer/presentation/timer_controller.dart';
import 'selected_task_provider.dart';
import 'task_controller.dart';

class SearchTasksScreen extends ConsumerStatefulWidget {
  const SearchTasksScreen({super.key});

  @override
  ConsumerState<SearchTasksScreen> createState() => _SearchTasksScreenState();
}

class _SearchTasksScreenState extends ConsumerState<SearchTasksScreen> {
  final TextEditingController _searchController = TextEditingController();

  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    setState(() {
      _query = value;
    });
  }

  void _clearSearch() {
    _searchController.clear();
    setState(() {
      _query = '';
    });
  }

  void _openTask(int taskId) {
    context.push('/tasks/$taskId');
  }

  void _toggleTaskSelection(int taskId) {
    final runningTaskId = ref
        .read(timerControllerProvider)
        .runningSession
        ?.taskId;

    // Do not allow switching tasks while another task is running.
    if (runningTaskId != null && runningTaskId != taskId) {
      return;
    }

    ref.read(selectedTaskIdProvider.notifier).toggle(taskId);
  }

  List<Task> _filterTasks(List<Task> tasks) {
    final query = _query.trim().toLowerCase();

    return tasks.where((task) {
      // Archived tasks are not included in search.
      if (task.archived) return false;

      if (query.isEmpty) return true;

      return task.name.toLowerCase().contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final tasksAsync = ref.watch(taskControllerProvider);
    final summariesAsync = ref.watch(taskTimeSummariesProvider);

    final selectedTaskId = ref.watch(selectedTaskIdProvider);
    final timerState = ref.watch(timerControllerProvider);
    final runningTaskId = timerState.runningSession?.taskId;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return AppBackground(
      child: SafeArea(
        child: Column(
          children: [
            // ---------------------------------------------------------
            // Header
            // ---------------------------------------------------------
            // Header
            SizedBox(
              height: 64,
              child: Row(
                children: [
                  SizedBox(
                    width: 64,
                    child: IconButton(
                      onPressed: () => context.pop(),
                      tooltip: 'Back',
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 23,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Text(
                        'Search Tasks',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 64),
                ],
              ),
            ),

            // ---------------------------------------------------------
            // Search field
            // ---------------------------------------------------------
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
              child: SizedBox(
                height: 54,
                child: TextField(
                  controller: _searchController,
                  autofocus: true,
                  onChanged: _onSearchChanged,
                  textInputAction: TextInputAction.search,
                  style: TextStyle(
                    fontSize: 16,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Search tasks',
                    hintStyle: TextStyle(
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.45),
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 26,
                      color: Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.85),
                    ),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            onPressed: _clearSearch,
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close_rounded),
                          )
                        : null,
                    filled: true,
                    fillColor: Theme.of(
                      context,
                    ).colorScheme.surface.withValues(alpha: 0.20),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9),
                      borderSide: BorderSide(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.55),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9),
                      borderSide: BorderSide(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.55),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(9),
                      borderSide: BorderSide(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.8),
                        width: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // ---------------------------------------------------------
            // Results label
            // ---------------------------------------------------------
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'RESULT',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
            ),

            // ---------------------------------------------------------
            // Results
            // ---------------------------------------------------------
            Expanded(
              child: tasksAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, stackTrace) => _buildErrorState(),
                data: (tasks) {
                  final filteredTasks = _filterTasks(tasks);

                  final activeTasks = filteredTasks
                      .where((task) => !task.completed)
                      .toList();

                  final completedTasks = filteredTasks
                      .where((task) => task.completed)
                      .toList();

                  if (filteredTasks.isEmpty) {
                    return _buildEmptyState(isDark);
                  }

                  return summariesAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (error, stackTrace) => _buildSummaryErrorState(),
                    data: (summaries) {
                      final allTimeSummaries = summaries.$1;
                      final todaySummaries = summaries.$2;

                      return _buildResultsList(
                        activeTasks: activeTasks,
                        completedTasks: completedTasks,
                        allTimeSummaries: allTimeSummaries,
                        todaySummaries: todaySummaries,
                        selectedTaskId: selectedTaskId,
                        runningTaskId: runningTaskId,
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

  // -------------------------------------------------------------------
  // Results list
  // -------------------------------------------------------------------

  Widget _buildResultsList({
    required List<Task> activeTasks,
    required List<Task> completedTasks,
    required Map<int, TimeSummary> allTimeSummaries,
    required Map<int, TimeSummary> todaySummaries,
    required int? selectedTaskId,
    required int? runningTaskId,
  }) {
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        if (activeTasks.isNotEmpty) ...[
          _buildSectionHeader('ACTIVE', count: activeTasks.length),
          const SizedBox(height: 12),
          ...activeTasks.map(
            (task) => Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: _SearchTaskCard(
                task: task,
                selected: selectedTaskId == task.id,
                canSelect: runningTaskId == null || runningTaskId == task.id,
                totalSeconds: allTimeSummaries[task.id]?.totalSeconds ?? 0,
                todaySeconds: todaySummaries[task.id]?.totalSeconds ?? 0,
                onTap: () => _openTask(task.id),
                onSelectionTap: () => _toggleTaskSelection(task.id),
              ),
            ),
          ),
          if (completedTasks.isNotEmpty) const SizedBox(height: 20),
        ],

        if (completedTasks.isNotEmpty) ...[
          _buildSectionHeader('COMPLETED', count: completedTasks.length),
          const SizedBox(height: 12),
          ...completedTasks.map(
            (task) => Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: _SearchTaskCard(
                task: task,
                completed: true,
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
      ],
    );
  }

  // -------------------------------------------------------------------
  // Section header
  // -------------------------------------------------------------------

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

  // -------------------------------------------------------------------
  // Empty state
  // -------------------------------------------------------------------

  Widget _buildEmptyState(bool isDark) {
    final hasQuery = _query.trim().isNotEmpty;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              hasQuery ? Icons.search_off_rounded : Icons.checklist_rounded,
              size: 42,
              color: isDark ? Colors.white38 : Colors.black38,
            ),
            const SizedBox(height: 14),
            Text(
              hasQuery ? 'No tasks found' : 'No tasks yet',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            Text(
              hasQuery
                  ? 'Try another task name.'
                  : 'Create your first task to start tracking your time.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (!hasQuery) ...[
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

  // -------------------------------------------------------------------
  // Error states
  // -------------------------------------------------------------------

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 32),
            const SizedBox(height: 12),
            const Text('Could not load your tasks.'),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () {
                ref.invalidate(taskControllerProvider);
              },
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 32),
            const SizedBox(height: 12),
            const Text('Could not load time summaries.'),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () {
                ref.invalidate(taskTimeSummariesProvider);
              },
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

// =====================================================================
// Task card
// Same visual implementation as the card in TasksScreen.
// Kept local so this screen does not depend on a separate extraction.
// =====================================================================

class _SearchTaskCard extends StatelessWidget {
  const _SearchTaskCard({
    required this.task,
    required this.selected,
    required this.totalSeconds,
    required this.todaySeconds,
    required this.onTap,
    required this.onSelectionTap,
    required this.canSelect,
    this.completed = false,
  });

  final Task task;
  final bool selected;
  final bool completed;
  final int totalSeconds;
  final int todaySeconds;
  final VoidCallback onTap;
  final VoidCallback? onSelectionTap;
  final bool canSelect;

  static const Color _selectedBackground = Color(0xFF212124);
  static const Color _selectedBorder = Color(0xFF24211D);

  Color _parseTaskColor(String value) {
    final hex = value.replaceFirst('#', '').trim();
    final normalized = hex.length == 6 ? 'FF$hex' : hex;
    final parsed = int.tryParse(normalized, radix: 16);

    return parsed == null ? AppColors.primary : Color(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final foreground = selected
        ? const Color(0xFFF5F1E8)
        : (isDark ? AppColors.darkText : AppColors.lightText);

    final secondary = selected
        ? const Color(0xFFB8B5B0)
        : (isDark ? AppColors.darkSecondaryText : AppColors.lightSecondaryText);

    final categoryColor = _parseTaskColor(task.color);

    return AppGlassCard(
      onTap: onTap,
      radius: 13,
      blur: 12,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      backgroundColor: selected
          ? _selectedBackground.withValues(alpha: 0.98)
          : null,
      borderColor: selected ? _selectedBorder.withValues(alpha: 0.85) : null,
      child: Row(
        children: [
          Container(
            width: 31,
            height: 31,
            decoration: BoxDecoration(
              border: Border.all(
                color: foreground.withValues(alpha: 0.65),
                width: 1,
              ),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(
              _categoryIcon(task.category),
              color: foreground,
              size: 19,
            ),
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  task.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: categoryColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        task.category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: secondary, fontSize: 10.5),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _formatDuration(totalSeconds),
                style: TextStyle(
                  color: foreground,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${_formatDuration(todaySeconds)} · Today',
                style: TextStyle(color: secondary, fontSize: 9.5),
              ),
            ],
          ),
          const SizedBox(width: 6),
          if (completed)
            Icon(Icons.check_circle_rounded, color: foreground, size: 19)
          else
            IconButton(
              onPressed: canSelect ? onSelectionTap : null,
              tooltip: !canSelect
                  ? 'Another task is currently running'
                  : selected
                  ? 'Deselect task'
                  : 'Select task',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              padding: EdgeInsets.zero,
              icon: Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: canSelect
                    ? foreground
                    : foreground.withValues(alpha: 0.3),
                size: 19,
              ),
            ),
        ],
      ),
    );
  }

  String _formatDuration(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;

    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }

    if (minutes > 0) {
      return '${minutes}m';
    }

    return '0m';
  }

  IconData _categoryIcon(String? category) {
    switch (category?.toLowerCase()) {
      case 'work':
        return Icons.work_outline_rounded;
      case 'reading':
        return Icons.menu_book_outlined;
      case 'personal':
        return Icons.person_outline_rounded;
      case 'fitness':
        return Icons.fitness_center_rounded;
      default:
        return Icons.work_outline_rounded;
    }
  }
}
