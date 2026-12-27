import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/sync/sync_controller.dart';
import '../../../../../core/sync/sync_providers.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/widgets/surfaces/app_glass_card.dart';
import '../../../authentication/data/current_user_id_provider.dart';
import '../../../timer/data/time_entry_providers.dart';
import '../../../timer/presentation/time_summary_controller.dart';
import '../task_time_entries_provider.dart';
import '../../../../core/services/database/app_database.dart';

class ManualSessionBottomSheet extends ConsumerStatefulWidget {
  const ManualSessionBottomSheet({super.key, required this.taskId, this.entry});

  final int taskId;
  final TimeEntry? entry;

  bool get isEditing => entry != null;

  static Future<bool?> show(
    BuildContext context, {
    required int taskId,
    TimeEntry? entry,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ManualSessionBottomSheet(taskId: taskId, entry: entry),
    );
  }

  @override
  ConsumerState<ManualSessionBottomSheet> createState() =>
      _ManualSessionBottomSheetState();
}

class _ManualSessionBottomSheetState
    extends ConsumerState<ManualSessionBottomSheet> {
  late DateTime _selectedDate;
  late TimeOfDay _startTime;
  late TimeOfDay _endTime;

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();

    final entry = widget.entry;

    if (entry != null) {
      final start = entry.startedAt;
      final end = entry.endedAt ?? start.add(const Duration(hours: 1));

      _selectedDate = DateTime(start.year, start.month, start.day);
      _startTime = TimeOfDay.fromDateTime(start);
      _endTime = TimeOfDay.fromDateTime(end);
    } else {
      final now = DateTime.now();

      _selectedDate = DateTime(now.year, now.month, now.day);
      _startTime = TimeOfDay.fromDateTime(
        now.subtract(const Duration(hours: 1)),
      );
      _endTime = TimeOfDay.fromDateTime(now);
    }
  }

  DateTime get _startedAt => DateTime(
    _selectedDate.year,
    _selectedDate.month,
    _selectedDate.day,
    _startTime.hour,
    _startTime.minute,
  );

  DateTime get _endedAt {
    var result = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      _endTime.hour,
      _endTime.minute,
    );

    // An earlier end time means the session finished the following day.
    if (!result.isAfter(_startedAt)) {
      result = result.add(const Duration(days: 1));
    }

    return result;
  }

  bool get _hasValidDuration =>
      _endTime.hour != _startTime.hour || _endTime.minute != _startTime.minute;

  int get _durationSeconds =>
      _hasValidDuration ? _endedAt.difference(_startedAt).inSeconds : 0;

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (picked == null || !mounted) return;

    setState(() {
      _selectedDate = DateTime(picked.year, picked.month, picked.day);
    });
  }

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _startTime,
    );

    if (picked == null || !mounted) return;

    setState(() => _startTime = picked);
  }

  Future<void> _pickEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _endTime,
    );

    if (picked == null || !mounted) return;

    setState(() => _endTime = picked);
  }

  void _invalidateSessionData() {
    ref.invalidate(taskTimeEntriesProvider(widget.taskId));
    ref.invalidate(taskTimeSummariesProvider);
    ref.invalidate(recentlyTrackedTasksProvider);
  }

  Future<void> _save() async {
    final userId = ref.read(currentUserIdProvider);

    if (userId == null) {
      _showMessage('Please sign in before saving a session.');
      return;
    }

    if (!_hasValidDuration || !_endedAt.isAfter(_startedAt)) {
      _showMessage('Start and end times cannot be the same.');
      return;
    }

    setState(() => _isSaving = true);

    try {
      final repository = ref.read(timeEntryRepositoryProvider);

      if (widget.isEditing) {
        final updated = await repository.updateManualTimeEntry(
          entryId: widget.entry!.id,
          userId: userId,
          startedAt: _startedAt,
          endedAt: _endedAt,
        );

        if (!updated) {
          throw StateError('The manual session could not be updated.');
        }
      } else {
        await repository.createManualTimeEntry(
          taskId: widget.taskId,
          syncId: ref.read(syncIdGeneratorProvider).generate(),
          userId: userId,
          startedAt: _startedAt,
          endedAt: _endedAt,
        );
      }

      _invalidateSessionData();

      // Local changes are already saved. A failed sync leaves the
      // record pending so it can be retried later.
      try {
        await ref.read(syncControllerProvider.notifier).sync();
      } catch (_) {
        // Do not discard the local change.
      }

      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop(true);
    } catch (_) {
      if (!mounted) return;

      setState(() => _isSaving = false);
      _showMessage(
        widget.isEditing
            ? 'Could not update this session. Please try again.'
            : 'Could not save this session. Please try again.',
      );
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = isDark ? AppColors.darkText : AppColors.lightText;
    final secondary = isDark
        ? AppColors.darkSecondaryText
        : AppColors.lightSecondaryText;
    final muted = isDark ? AppColors.darkMutedText : AppColors.lightMutedText;

    final crossesMidnight =
        _endedAt.day != _startedAt.day ||
        _endedAt.month != _startedAt.month ||
        _endedAt.year != _startedAt.year;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkSurface : AppColors.lightSurface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: muted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                widget.isEditing ? 'Edit Session' : 'Add Session',
                style: TextStyle(
                  color: foreground,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.isEditing
                    ? 'Update the date and time for this session.'
                    : 'Add time you spent working on this task.',
                style: TextStyle(color: secondary, fontSize: 13),
              ),
              const SizedBox(height: 24),
              _PickerTile(
                label: 'DATE',
                value: _formatDate(_selectedDate),
                icon: Icons.calendar_today_rounded,
                onTap: _isSaving ? null : _pickDate,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _PickerTile(
                      label: 'START TIME',
                      value: _startTime.format(context),
                      icon: Icons.play_arrow_rounded,
                      onTap: _isSaving ? null : _pickStartTime,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _PickerTile(
                      label: 'END TIME',
                      value: _endTime.format(context),
                      icon: Icons.stop_rounded,
                      onTap: _isSaving ? null : _pickEndTime,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              AppGlassCard(
                backgroundColor: isDark
                    ? AppColors.darkElevated
                    : AppColors.lightElevated,
                borderColor: Colors.transparent,
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    const Icon(
                      Icons.timelapse_rounded,
                      color: AppColors.primary,
                      size: 22,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TOTAL DURATION',
                            style: TextStyle(
                              color: muted,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _hasValidDuration
                                ? _formatDuration(_durationSeconds)
                                : 'Choose different times',
                            style: TextStyle(
                              color: foreground,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (crossesMidnight) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Ends the following day',
                              style: TextStyle(color: secondary, fontSize: 11),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.success,
                      size: 20,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  onPressed: _isSaving || !_hasValidDuration ? null : _save,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: AppColors.primary.withValues(
                      alpha: 0.35,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          width: 21,
                          height: 21,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          widget.isEditing ? 'Save Changes' : 'Save Session',
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickerTile extends StatelessWidget {
  const _PickerTile({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = isDark ? AppColors.darkText : AppColors.lightText;
    final muted = isDark ? AppColors.darkMutedText : AppColors.lightMutedText;

    return AppGlassCard(
      onTap: onTap,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: muted),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: muted,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.7,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            value,
            style: TextStyle(
              color: foreground,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

String _formatDate(DateTime date) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  return '${months[date.month - 1]} ${date.day}, ${date.year}';
}

String _formatDuration(int seconds) {
  final hours = seconds ~/ 3600;
  final minutes = (seconds % 3600) ~/ 60;

  if (hours > 0) return '${hours}h ${minutes}m';
  if (minutes > 0) return '${minutes}m';
  return '${seconds}s';
}
