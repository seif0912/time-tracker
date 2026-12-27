import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/services/database/app_database.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/sheets/app_confirmation_bottom_sheet.dart';
import '../../../../core/widgets/surfaces/app_glass_card.dart';
import '../../../../core/sync/sync_controller.dart';

import '../../../authentication/data/current_user_id_provider.dart';
import '../../../timer/data/time_entry_providers.dart';
import '../../../timer/domain/time_entry_with_segments.dart';
import '../../../timer/presentation/time_summary_controller.dart';

import '../task_time_entries_provider.dart';
import 'manual_session_bottom_sheet.dart';

class SessionDetailsBottomSheet extends ConsumerStatefulWidget {
  const SessionDetailsBottomSheet({super.key, required this.session});

  final TimeEntryWithSegments session;

  static Future<void> show(
    BuildContext context, {
    required TimeEntryWithSegments session,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (_) => SessionDetailsBottomSheet(session: session),
    );
  }

  @override
  ConsumerState<SessionDetailsBottomSheet> createState() =>
      _SessionDetailsBottomSheetState();
}

class _SessionDetailsBottomSheetState
    extends ConsumerState<SessionDetailsBottomSheet> {
  late TimeEntryWithSegments _session;

  bool _isDeleting = false;

  TimeEntry get _entry => _session.entry;

  bool get _isSegmented => _session.segments.length > 1;

  bool get _isManual => _entry.source == 'manual';

  int get _totalDurationSeconds {
    if (_session.segments.isNotEmpty) {
      return _session.segments.fold<int>(
        0,
        (total, segment) => total + segment.durationSeconds,
      );
    }

    return _entry.durationSeconds ?? 0;
  }

  @override
  void initState() {
    super.initState();
    _session = widget.session;
  }

  String _formatDuration(int seconds) {
    final hours = seconds ~/ 3600;
    final minutes = (seconds % 3600) ~/ 60;
    final remainingSeconds = seconds % 60;

    if (hours > 0) {
      return '${hours}h ${minutes}m';
    }

    if (minutes > 0) {
      return '${minutes}m ${remainingSeconds}s';
    }

    return '${remainingSeconds}s';
  }

  String _formatTime(DateTime dateTime) {
    final hour = dateTime.hour % 12 == 0 ? 12 : dateTime.hour % 12;
    final minute = dateTime.minute.toString().padLeft(2, '0');
    final period = dateTime.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }

  String _formatDate(DateTime dateTime) {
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

    return '${months[dateTime.month - 1]} ${dateTime.day}, ${dateTime.year}';
  }

  void _invalidateSessionData() {
    ref.invalidate(taskTimeEntriesProvider(_entry.taskId));
    ref.invalidate(taskTimeSummariesProvider);
    ref.invalidate(recentlyTrackedTasksProvider);
  }

  Future<void> _editSession() async {
    final result = await ManualSessionBottomSheet.show(
      context,
      taskId: _entry.taskId,
      entry: _entry,
    );

    if (result != true || !mounted) return;

    _invalidateSessionData();

    final userId = ref.read(currentUserIdProvider);
    if (userId == null) return;

    try {
      final updated = await ref
          .read(timeEntryRepositoryProvider)
          .getTimeEntryWithSegments(entryId: _entry.id, userId: userId);

      if (!mounted || updated == null) return;

      setState(() {
        _session = updated;
      });
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Session updated, but its details could not be refreshed.',
          ),
        ),
      );
    }
  }

  Future<void> _deleteSession() async {
    if (_isDeleting) return;

    await AppConfirmationBottomSheet.show(
      context,
      title: 'Delete manual session?',
      message:
          'This session will be removed from your task history. '
          'This action cannot be undone.',
      confirmLabel: 'Delete session',
      icon: Icons.delete_outline_rounded,
      variant: ConfirmationSheetVariant.red,
      onConfirm: _performDelete,
    );
  }

  Future<void> _performDelete() async {
    if (!mounted || _isDeleting) return;

    final userId = ref.read(currentUserIdProvider);

    if (userId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in to delete this session.')),
      );
      return;
    }

    setState(() => _isDeleting = true);

    try {
      final deleted = await ref
          .read(timeEntryRepositoryProvider)
          .softDeleteTimeEntry(entryId: _entry.id, userId: userId);

      if (!mounted) {
        return;
      }

      if (!deleted) {
        throw StateError('Session was not found or was already deleted.');
      }

      _invalidateSessionData();

      // Close the session details sheet after local deletion succeeds.
      Navigator.of(context).pop();

      // Synchronize in the background. Local deletion is already persisted.
      Future.microtask(() async {
        try {
          await ref.read(syncControllerProvider.notifier).sync();
        } catch (error) {
          debugPrint('Session deletion sync failed: $error');
        }
      });
    } catch (error, stackTrace) {
      debugPrint('Session deletion failed: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!mounted) return;

      setState(() => _isDeleting = false);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not delete this session. Please try again.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final foreground = isDark ? AppColors.darkText : AppColors.lightText;

    final muted = isDark
        ? AppColors.darkSecondaryText
        : AppColors.lightSecondaryText;

    final backgroundColor = isDark ? AppColors.darkSurface : AppColors.white;

    final backgroundAsset = isDark
        ? 'assets/backgrounds/bottom_scheet_background_dark_white.svg'
        : 'assets/backgrounds/bottom_scheet_background_light_white.svg';

    final segments = _session.segments;

    final start = segments.isNotEmpty
        ? segments.first.startedAt
        : _entry.startedAt;

    final end = segments.isNotEmpty ? segments.last.endedAt : _entry.endedAt;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: backgroundColor)),
            Positioned.fill(
              child: ClipRect(
                child: Transform.scale(
                  scale: 2.3,
                  child: SvgPicture.asset(backgroundAsset, fit: BoxFit.cover),
                ),
              ),
            ),
            SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  24,
                  20,
                  24,
                  32 + MediaQuery.of(context).viewInsets.bottom,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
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

                    const SizedBox(height: 28),

                    // Date, source, and manual-session actions.
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _formatDate(_entry.startedAt),
                            style: TextStyle(
                              color: muted,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        _SourceBadge(isManual: _isManual, isDark: isDark),
                      ],
                    ),

                    if (_isManual) ...[
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Expanded(
                            child: _SessionActionButton(
                              label: 'Edit',
                              icon: Icons.edit_outlined,
                              isDark: isDark,
                              onTap: _editSession,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _SessionActionButton(
                              label: _isDeleting ? 'Deleting...' : 'Delete',
                              icon: Icons.delete_outline_rounded,
                              isDark: isDark,
                              isDestructive: true,
                              onTap: _isDeleting ? null : _deleteSession,
                            ),
                          ),
                        ],
                      ),
                    ],

                    const SizedBox(height: 18),

                    // Total active duration.
                    Text(
                      _formatDuration(_totalDurationSeconds),
                      style: TextStyle(
                        color: foreground,
                        fontSize: 36,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1.2,
                      ),
                    ),

                    if (_isSegmented) ...[
                      const SizedBox(height: 6),
                      Text(
                        '${segments.length} tracking segments',
                        style: TextStyle(color: muted, fontSize: 14),
                      ),
                    ],

                    const SizedBox(height: 28),

                    // Overall start and end.
                    _TimeRangeCard(
                      start: start,
                      end: end,
                      formatTime: _formatTime,
                      isDark: isDark,
                    ),

                    // Segmented session timeline.
                    if (_isSegmented) ...[
                      const SizedBox(height: 28),
                      Text(
                        'Timeline',
                        style: TextStyle(
                          color: foreground,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ...List.generate(
                        segments.length,
                        (index) => _SegmentTile(
                          index: index + 1,
                          segment: segments[index],
                          formatTime: _formatTime,
                          formatDuration: _formatDuration,
                          isLast: index == segments.length - 1,
                          isDark: isDark,
                        ),
                      ),
                    ],

                    const SizedBox(height: 24),

                    // Notes / Pro preview.
                    Row(
                      children: [
                        Text(
                          'Notes',
                          style: TextStyle(
                            color: foreground,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        _ProBadge(isDark: isDark),
                      ],
                    ),

                    const SizedBox(height: 12),

                    Material(
                      color: Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        onTap: () => context.push('/upgrade'),
                        borderRadius: BorderRadius.circular(16),
                        child: AppGlassCard(
                          backgroundColor: isDark
                              ? AppColors.darkElevated.withValues(alpha: 0.65)
                              : AppColors.lightElevated.withValues(alpha: 0.75),
                          borderColor: isDark
                              ? AppColors.darkBorder.withValues(alpha: 0.6)
                              : AppColors.lightBorder.withValues(alpha: 0.7),
                          child: Row(
                            children: [
                              Icon(
                                Icons.lock_outline_rounded,
                                color: muted,
                                size: 21,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  'Add notes to your sessions with Pro.',
                                  style: TextStyle(
                                    color: muted,
                                    fontSize: 14,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(
                                    alpha: 0.12,
                                  ),
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: const Text(
                                  'PRO',
                                  style: TextStyle(
                                    color: AppColors.primary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: muted,
                                size: 20,
                              ),
                            ],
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
    );
  }
}

class _SessionActionButton extends StatelessWidget {
  const _SessionActionButton({
    required this.label,
    required this.icon,
    required this.isDark,
    required this.onTap,
    this.isDestructive = false,
  });

  final String label;
  final IconData icon;
  final bool isDark;
  final VoidCallback? onTap;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final foreground = isDestructive
        ? AppColors.error
        : (isDark ? AppColors.darkText : AppColors.lightText);

    final muted = isDark
        ? AppColors.darkSecondaryText
        : AppColors.lightSecondaryText;

    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: AppGlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          backgroundColor: isDark
              ? AppColors.darkElevated.withValues(alpha: 0.65)
              : AppColors.lightElevated.withValues(alpha: 0.75),
          borderColor: isDark
              ? AppColors.darkBorder.withValues(alpha: 0.6)
              : AppColors.lightBorder.withValues(alpha: 0.7),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: onTap == null ? muted : foreground),
              const SizedBox(width: 7),
              Text(
                label,
                style: TextStyle(
                  color: onTap == null ? muted : foreground,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SourceBadge extends StatelessWidget {
  const _SourceBadge({required this.isManual, required this.isDark});

  final bool isManual;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final color = isManual ? AppColors.primary : AppColors.success;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.18 : 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isManual ? Icons.edit_outlined : Icons.timer_outlined,
            size: 13,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            isManual ? 'Manual' : 'Tracked',
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProBadge extends StatelessWidget {
  const _ProBadge({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.primary.withValues(alpha: isDark ? 0.22 : 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Text(
        'PRO',
        style: TextStyle(
          color: AppColors.primary,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _TimeRangeCard extends StatelessWidget {
  const _TimeRangeCard({
    required this.start,
    required this.end,
    required this.formatTime,
    required this.isDark,
  });

  final DateTime start;
  final DateTime? end;
  final String Function(DateTime) formatTime;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final foreground = isDark ? AppColors.darkText : AppColors.lightText;

    final muted = isDark
        ? AppColors.darkSecondaryText
        : AppColors.lightSecondaryText;

    return AppGlassCard(
      backgroundColor: isDark
          ? AppColors.darkElevated.withValues(alpha: 0.65)
          : AppColors.lightElevated.withValues(alpha: 0.75),
      borderColor: isDark
          ? AppColors.darkBorder.withValues(alpha: 0.6)
          : AppColors.lightBorder.withValues(alpha: 0.7),
      child: Row(
        children: [
          Expanded(
            child: _TimeValue(
              label: 'STARTED',
              value: formatTime(start),
              foreground: foreground,
              muted: muted,
            ),
          ),
          Container(
            width: 1,
            height: 38,
            color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          ),
          Expanded(
            child: _TimeValue(
              label: 'ENDED',
              value: end == null ? 'In progress' : formatTime(end!),
              foreground: foreground,
              muted: muted,
            ),
          ),
        ],
      ),
    );
  }
}

class _TimeValue extends StatelessWidget {
  const _TimeValue({
    required this.label,
    required this.value,
    required this.foreground,
    required this.muted,
  });

  final String label;
  final String value;
  final Color foreground;
  final Color muted;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Text(
          label,
          style: TextStyle(
            color: muted,
            fontSize: 10,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          value,
          style: TextStyle(
            color: foreground,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _SegmentTile extends StatelessWidget {
  const _SegmentTile({
    required this.index,
    required this.segment,
    required this.formatTime,
    required this.formatDuration,
    required this.isLast,
    required this.isDark,
  });

  final int index;
  final TimeEntrySegment segment;
  final String Function(DateTime) formatTime;
  final String Function(int) formatDuration;
  final bool isLast;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final foreground = isDark ? AppColors.darkText : AppColors.lightText;

    final muted = isDark
        ? AppColors.darkSecondaryText
        : AppColors.lightSecondaryText;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 28,
            child: Column(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 1,
                      color: isDark
                          ? AppColors.darkBorder
                          : AppColors.lightBorder,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: AppGlassCard(
                backgroundColor: isDark
                    ? AppColors.darkElevated.withValues(alpha: 0.65)
                    : AppColors.lightElevated.withValues(alpha: 0.75),
                borderColor: isDark
                    ? AppColors.darkBorder.withValues(alpha: 0.6)
                    : AppColors.lightBorder.withValues(alpha: 0.7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Segment $index',
                      style: TextStyle(
                        color: muted,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${formatTime(segment.startedAt)} – '
                            '${formatTime(segment.endedAt)}',
                            style: TextStyle(
                              color: foreground,
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          formatDuration(segment.durationSeconds),
                          style: TextStyle(
                            color: foreground,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
