import 'package:flutter/material.dart';

import '../../../../core/services/database/app_database.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/surfaces/app_glass_card.dart';

class TaskCard extends StatelessWidget {
  const TaskCard({
    super.key,
    required this.task,
    required this.selected,
    required this.totalSeconds,
    required this.todaySeconds,
    required this.onTap,
    required this.onSelectionTap,
    required this.canSelect,
    this.completed = false,
    this.archived = false,
  });

  final Task task;
  final bool selected;
  final bool completed;
  final int totalSeconds;
  final int todaySeconds;
  final VoidCallback onTap;
  final VoidCallback? onSelectionTap;
  final bool canSelect;
  final bool archived;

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
          if (archived)
            Icon(Icons.archive_outlined, color: secondary, size: 19)
          else if (completed)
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
