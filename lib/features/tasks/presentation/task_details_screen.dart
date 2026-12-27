import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/services/database/app_database.dart';
import '../../../core/widgets/app_background.dart';
import '../../../core/widgets/surfaces/app_glass_card.dart';
import '../../../core/theme/app_colors.dart';
import '../presentation/task_controller.dart';
import '../../../core/widgets/sheets/app_confirmation_bottom_sheet.dart';
import '../../../core/widgets/menus/app_glass_popup_menu.dart';
import '../../tasks/presentation/task_time_entries_provider.dart';

import '../presentation/task_by_id_provider.dart';
import '../presentation/archived_tasks_provider.dart';

import '../../authentication/data/current_user_id_provider.dart';
import '../../timer/data/time_entry_providers.dart';
// import '../../timer/domain/time_entry_with_segments.dart';
import 'widgets/session_details_bottom_sheet.dart';
import 'widgets/manual_session_bottom_sheet.dart';

class TaskDetailsScreen extends ConsumerWidget {
  const TaskDetailsScreen({super.key, required this.taskId});

  final int taskId;

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(taskControllerProvider);
    ref.invalidate(archivedTasksProvider);
    ref.invalidate(taskByIdProvider(taskId));
    ref.invalidate(taskTimeEntriesProvider(taskId));

    await Future.wait([
      ref.read(taskByIdProvider(taskId).future),
      ref.read(taskTimeEntriesProvider(taskId).future),
    ]);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final taskAsync = ref.watch(taskByIdProvider(taskId));

    return taskAsync.when(
      loading: () => const _DetailsScaffold(
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stackTrace) => _DetailsScaffold(
        child: _ErrorState(
          message: 'Could not load this task.',
          onRetry: () => ref.invalidate(taskByIdProvider(taskId)),
        ),
      ),
      data: (task) {
        if (task == null) {
          return const _DetailsScaffold(
            child: _EmptyState(
              icon: Icons.task_alt_rounded,
              title: 'Task not found',
              subtitle: 'This task may have been deleted.',
            ),
          );
        }

        final entriesAsync = ref.watch(taskTimeEntriesProvider(taskId));

        return _DetailsScaffold(
          task: task,
          child: entriesAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stackTrace) => _ErrorState(
              message: 'Could not load task activity.',
              onRetry: () => ref.invalidate(taskTimeEntriesProvider(taskId)),
            ),
            data: (entries) => RefreshIndicator(
              onRefresh: () => _refresh(ref),
              child: _TaskDetailsContent(task: task, entries: entries),
            ),
          ),
        );
      },
    );
  }
}

class _DetailsScaffold extends StatelessWidget {
  const _DetailsScaffold({required this.child, this.task});

  final Widget child;
  final Task? task;

  @override
  Widget build(BuildContext context) {
    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Column(
            children: [
              _DetailsHeader(task: task),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailsHeader extends ConsumerWidget {
  const _DetailsHeader({this.task});

  final Task? task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SizedBox(
      height: 64,
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: IconButton(
              onPressed: () => context.pop(),
              tooltip: 'Back',
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 23),
            ),
          ),
          const Expanded(
            child: Center(
              child: Text(
                'Task Details',
                style: TextStyle(
                  fontSize: 16,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          SizedBox(
            width: 64,
            child: Center(child: _TaskOptionsButton(task: task)),
          ),
        ],
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  const _HeaderButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = isDark ? AppColors.darkText : AppColors.lightText;

    return SizedBox(
      width: 42,
      height: 42,
      child: Material(
        color: isDark
            ? Colors.white.withValues(alpha: 0.07)
            : Colors.white.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Icon(icon, size: 21, color: foreground),
        ),
      ),
    );
  }
}

class _TaskOptionsButton extends ConsumerWidget {
  const _TaskOptionsButton({required this.task});

  final Task? task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentTask = task;

    if (currentTask == null) {
      return const _HeaderButton(icon: Icons.more_vert_rounded, onTap: null);
    }

    return AppGlassPopupMenu<String>(
      width: 184,
      items: [
        const AppGlassPopupMenuItem(
          value: 'edit',
          label: 'Edit Task',
          icon: Icons.edit_outlined,
        ),
        AppGlassPopupMenuItem(
          value: currentTask.completed ? 'reopen' : 'complete',
          label: currentTask.completed ? 'Mark as Active' : 'Task Completed',
          icon: currentTask.completed
              ? Icons.refresh_rounded
              : Icons.check_circle_outline_rounded,
        ),
        if (currentTask.archived)
          const AppGlassPopupMenuItem(
            value: 'restore',
            label: 'Restore Task',
            icon: Icons.unarchive_outlined,
          )
        else
          const AppGlassPopupMenuItem(
            value: 'archive',
            label: 'Archive Task',
            icon: Icons.inventory_2_outlined,
          ),
        const AppGlassPopupMenuItem(
          value: 'delete',
          label: 'Delete Task',
          icon: Icons.delete_outline_rounded,
          isDestructive: true,
        ),
      ],
      onSelected: (action) async {
        await _handleAction(context, ref, action, currentTask);
      },
      child: const _HeaderButton(icon: Icons.more_vert_rounded, onTap: null),
    );
  }

  Future<void> _handleAction(
    BuildContext context,
    WidgetRef ref,
    String action,
    Task currentTask,
  ) async {
    final controller = ref.read(taskControllerProvider.notifier);

    switch (action) {
      case 'edit':
        context.push('/tasks/edit/${currentTask.id}');
        break;

      case 'complete':
        await controller.setTaskCompleted(currentTask.id, true);
        ref.invalidate(taskByIdProvider(currentTask.id));
        break;

      case 'reopen':
        await controller.setTaskCompleted(currentTask.id, false);
        ref.invalidate(taskByIdProvider(currentTask.id));
        break;

      case 'archive':
        AppConfirmationBottomSheet.show(
          context,
          title: 'Archive Task',
          message:
              'Are you sure you want to archive this task? This action can be undone.',
          confirmLabel: 'Archive',
          icon: Icons.inventory_2_outlined,
          onConfirm: () async {
            await controller.archiveTask(currentTask.id);
            ref.invalidate(taskByIdProvider(currentTask.id));
            ref.invalidate(archivedTasksProvider);
            if (context.mounted) context.pop();
          },
        );
        break;

      case 'restore':
        await controller.restoreTask(currentTask.id);
        ref.invalidate(taskByIdProvider(currentTask.id));
        ref.invalidate(archivedTasksProvider);
        break;

      case 'delete':
        AppConfirmationBottomSheet.show(
          context,
          title: 'Delete Task',
          message:
              'Are you sure you want to delete this task? This action cannot be undone.',
          confirmLabel: 'Delete',
          icon: Icons.delete_rounded,
          variant: ConfirmationSheetVariant.red,
          onConfirm: () async {
            await controller.deleteTask(currentTask.id);
            ref.invalidate(taskByIdProvider(currentTask.id));
            ref.invalidate(archivedTasksProvider);
            if (context.mounted) context.pop();
          },
        );
        break;
    }
  }
}

class _TaskDetailsContent extends ConsumerWidget {
  const _TaskDetailsContent({required this.task, required this.entries});

  final Task task;
  final List<TimeEntry> entries;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);

    final totalSeconds = entries.fold<int>(
      0,
      (total, entry) => total + (entry.durationSeconds ?? 0),
    );

    final todayEntries = entries.where((entry) {
      return !entry.startedAt.isBefore(todayStart) &&
          entry.startedAt.isBefore(todayStart.add(const Duration(days: 1)));
    }).toList();

    final todaySeconds = todayEntries.fold<int>(
      0,
      (total, entry) => total + (entry.durationSeconds ?? 0),
    );

    final estimatedSeconds = task.estimatedDurationSeconds;
    final hasEstimate = estimatedSeconds != null && estimatedSeconds > 0;
    final estimateProgress = hasEstimate
        ? totalSeconds / estimatedSeconds
        : 0.0;
    final remainingSeconds = hasEstimate ? estimatedSeconds - totalSeconds : 0;
    final averageSessionSeconds = entries.isEmpty
        ? null
        : totalSeconds ~/ entries.length;

    final activity = _buildDailyActivity(entries, now);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
      children: [
        _TaskIdentity(task: task),
        const SizedBox(height: 26),
        _SectionHeading(title: 'OVERVIEW'),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.65,
          children: [
            _StatCard(
              label: 'TOTAL TIME',
              value: _formatDuration(totalSeconds),
              icon: Icons.schedule_rounded,
            ),
            _StatCard(
              label: 'TODAY',
              value: _formatDuration(todaySeconds),
              icon: Icons.today_rounded,
            ),
            _StatCard(
              label: 'TOTAL SESSIONS',
              value: '${entries.length}',
              icon: Icons.repeat_rounded,
            ),
            _StatCard(
              label: 'AVG. SESSION',
              value: averageSessionSeconds == null
                  ? '—'
                  : _formatDuration(averageSessionSeconds),
              icon: Icons.timelapse_rounded,
            ),
          ],
        ),
        if (hasEstimate) ...[
          const SizedBox(height: 12),
          _EstimateProgressCard(
            totalSeconds: totalSeconds,
            estimatedSeconds: estimatedSeconds,
            progress: estimateProgress,
            remainingSeconds: remainingSeconds,
          ),
        ],
        const SizedBox(height: 28),
        _SectionHeading(title: 'TIME ACTIVITY', trailing: 'LAST 7 DAYS'),
        const SizedBox(height: 12),
        AppGlassCard(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
          child: activity.every((day) => day.seconds == 0)
              ? const _InlineEmptyState(
                  message: 'Your daily activity will appear here.',
                )
              : Column(
                  children: [
                    for (var i = 0; i < activity.length; i++) ...[
                      _ActivityRow(
                        day: activity[i],
                        maximum: activity.fold<int>(
                          0,
                          (max, item) =>
                              item.seconds > max ? item.seconds : max,
                        ),
                      ),
                      if (i != activity.length - 1) const SizedBox(height: 17),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: 28),
        Row(
          children: [
            Expanded(
              child: _SectionHeading(
                title: 'RECENT SESSIONS',
                trailing: '${entries.length} TOTAL',
              ),
            ),
            const SizedBox(width: 8),
            TextButton.icon(
              onPressed: () {
                ManualSessionBottomSheet.show(context, taskId: task.id);
              },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Session'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (entries.isEmpty)
          const AppGlassCard(
            child: _InlineEmptyState(
              message:
                  'No sessions recorded yet. Start tracking to see your history.',
            ),
          )
        else
          AppGlassCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                for (var i = 0; i < entries.length && i < 4; i++) ...[
                  _SessionRow(entry: entries[i]),
                  if (i < entries.length - 1 && i < 3)
                    Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                      color: Theme.of(
                        context,
                      ).dividerColor.withValues(alpha: 0.35),
                    ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _TaskIdentity extends StatelessWidget {
  const _TaskIdentity({required this.task});

  final Task task;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final taskColor = _parseColor(task.color);
    final titleColor = isDark ? AppColors.darkText : AppColors.lightText;
    final secondaryColor = isDark
        ? AppColors.darkSecondaryText
        : AppColors.lightSecondaryText;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Task title
        Text(
          task.name,
          style: TextStyle(
            color: titleColor,
            fontSize: 26,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
          ),
        ),

        const SizedBox(height: 12),

        // Category and task status
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: taskColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  _capitalize(task.category),
                  style: TextStyle(
                    color: secondaryColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),

            if (task.archived)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.archive_outlined, color: secondaryColor, size: 15),
                  const SizedBox(width: 4),
                  Text(
                    'Archived',
                    style: TextStyle(
                      color: secondaryColor,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),

            if (task.completed)
              const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    color: AppColors.success,
                    size: 15,
                  ),
                  SizedBox(width: 4),
                  Text(
                    'Completed',
                    style: TextStyle(
                      color: AppColors.success,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
          ],
        ),

        if (task.description?.trim().isNotEmpty == true) ...[
          const SizedBox(height: 12),
          Text(
            task.description!,
            style: TextStyle(color: secondaryColor, fontSize: 14, height: 1.5),
          ),
        ],
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = isDark ? AppColors.darkText : AppColors.lightText;
    final secondary = isDark
        ? AppColors.darkMutedText
        : AppColors.lightMutedText;

    return AppGlassCard(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: secondary),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: secondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: foreground,
                fontSize: 23,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.7,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EstimateProgressCard extends StatelessWidget {
  const _EstimateProgressCard({
    required this.totalSeconds,
    required this.estimatedSeconds,
    required this.progress,
    required this.remainingSeconds,
  });

  final int totalSeconds;
  final int estimatedSeconds;
  final double progress;
  final int remainingSeconds;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = isDark ? AppColors.darkText : AppColors.lightText;
    final muted = isDark ? AppColors.darkMutedText : AppColors.lightMutedText;

    final isOverEstimate = progress > 1;
    final isEstimateReached = progress >= 1;
    final percentage = (progress * 100).round();

    final status = isOverEstimate
        ? '${_formatDuration(remainingSeconds.abs())} over estimate'
        : isEstimateReached
        ? 'Estimate reached'
        : '${_formatDuration(remainingSeconds)} remaining';

    final progressColor = isOverEstimate
        ? Colors.redAccent
        : isEstimateReached
        ? AppColors.success
        : AppColors.primary;

    return AppGlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'ESTIMATE PROGRESS',
                style: TextStyle(
                  color: muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              Text(
                '$percentage%',
                style: TextStyle(
                  color: progressColor,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.06),
              valueColor: AlwaysStoppedAnimation<Color>(progressColor),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${_formatDuration(totalSeconds)} tracked',
                style: TextStyle(color: foreground, fontSize: 11),
              ),
              Text(
                '${_formatDuration(estimatedSeconds)} estimated',
                style: TextStyle(color: muted, fontSize: 11),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            status,
            style: TextStyle(
              color: progressColor,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, this.trailing});

  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isDark
        ? AppColors.darkSecondaryText
        : AppColors.lightSecondaryText;

    return Row(
      children: [
        Text(
          title,
          style: TextStyle(
            color: color,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.1,
          ),
        ),
        const Spacer(),
        if (trailing != null)
          Text(
            trailing!,
            style: TextStyle(
              color: isDark
                  ? AppColors.darkMutedText
                  : AppColors.lightMutedText,
              fontSize: 10,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
      ],
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.day, required this.maximum});

  final _DailyActivity day;
  final int maximum;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = isDark ? AppColors.darkText : AppColors.lightText;
    final muted = isDark ? AppColors.darkMutedText : AppColors.lightMutedText;
    final progress = maximum == 0 ? 0.0 : day.seconds / maximum;

    return Row(
      children: [
        SizedBox(
          width: 42,
          child: Text(
            day.label,
            style: TextStyle(
              color: muted,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 7,
              backgroundColor: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.black.withValues(alpha: 0.06),
              valueColor: AlwaysStoppedAnimation<Color>(
                AppColors.primary.withValues(alpha: 0.85),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        SizedBox(
          width: 55,
          child: Text(
            _formatDuration(day.seconds),
            textAlign: TextAlign.end,
            style: TextStyle(
              color: foreground,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              fontFeatures: const [],
            ),
          ),
        ),
      ],
    );
  }
}

class _SessionRow extends ConsumerWidget {
  const _SessionRow({required this.entry});

  final TimeEntry entry;

  Future<void> _openDetails(BuildContext context, WidgetRef ref) async {
    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;

    final result = await ref
        .read(timeEntryRepositoryProvider)
        .getTimeEntryWithSegments(entryId: entry.id, userId: userId);

    if (!context.mounted || result == null) return;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SessionDetailsBottomSheet(session: result),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = isDark ? AppColors.darkText : AppColors.lightText;
    final muted = isDark ? AppColors.darkMutedText : AppColors.lightMutedText;

    final start = entry.startedAt;
    final end = entry.endedAt;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _openDetails(context, ref),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  color: AppColors.primary,
                  size: 19,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _formatSessionDate(start),
                      style: TextStyle(
                        color: foreground,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_formatClock(start)} – ${end == null ? 'In progress' : _formatClock(end)}',
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Text(
                _formatDuration(entry.durationSeconds ?? 0),
                style: TextStyle(
                  color: foreground,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right_rounded, color: muted, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineEmptyState extends StatelessWidget {
  const _InlineEmptyState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: isDark ? AppColors.darkMutedText : AppColors.lightMutedText,
          fontSize: 13,
          height: 1.5,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: AppColors.primary),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark
                    ? AppColors.darkMutedText
                    : AppColors.lightMutedText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message),
          const SizedBox(height: 12),
          TextButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    );
  }
}

class _DailyActivity {
  const _DailyActivity({required this.label, required this.seconds});

  final String label;
  final int seconds;
}

List<_DailyActivity> _buildDailyActivity(
  List<TimeEntry> entries,
  DateTime now,
) {
  final today = DateTime(now.year, now.month, now.day);
  final result = <_DailyActivity>[];

  for (var offset = 6; offset >= 0; offset--) {
    final day = today.subtract(Duration(days: offset));
    final nextDay = day.add(const Duration(days: 1));

    final seconds = entries
        .where(
          (entry) =>
              !entry.startedAt.isBefore(day) &&
              entry.startedAt.isBefore(nextDay),
        )
        .fold<int>(0, (total, entry) => total + (entry.durationSeconds ?? 0));

    result.add(
      _DailyActivity(
        label: offset == 0
            ? 'Today'
            : offset == 1
            ? 'Yesterday'
            : _weekdayShort(day.weekday),
        seconds: seconds,
      ),
    );
  }

  return result;
}

String _formatDuration(int seconds) {
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;

  if (hours > 0) return '${hours}h ${minutes}m';
  if (minutes > 0) return '${minutes}m';
  return seconds > 0 ? '${seconds}s' : '0m';
}

String _formatClock(DateTime date) {
  final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
  final minute = date.minute.toString().padLeft(2, '0');
  final period = date.hour < 12 ? 'AM' : 'PM';
  return '$hour:$minute $period';
}

String _formatSessionDate(DateTime date) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final dateOnly = DateTime(date.year, date.month, date.day);

  if (dateOnly == today) return 'Today';
  if (dateOnly == today.subtract(const Duration(days: 1))) {
    return 'Yesterday';
  }

  return '${_monthShort(date.month)} ${date.day}, ${date.year}';
}

String _weekdayShort(int weekday) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  return days[weekday - 1];
}

String _monthShort(int month) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return months[month - 1];
}

String _capitalize(String value) {
  if (value.isEmpty) return value;
  return '${value[0].toUpperCase()}${value.substring(1)}';
}

Color _parseColor(String hex) {
  final normalized = hex.replaceFirst('#', '');
  final value = int.tryParse(normalized, radix: 16) ?? 0xFF7143AC;
  return Color(normalized.length == 6 ? 0xFF000000 | value : value);
}
