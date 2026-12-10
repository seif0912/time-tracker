import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/menus/app_glass_popup_menu.dart';

enum TaskFilter { all, active, completed, archived }

class TaskFilterDropdown extends StatelessWidget {
  const TaskFilterDropdown({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final TaskFilter value;
  final ValueChanged<TaskFilter> onChanged;

  String get _label {
    switch (value) {
      case TaskFilter.all:
        return 'All Tasks';
      case TaskFilter.active:
        return 'Active';
      case TaskFilter.completed:
        return 'Completed';
      case TaskFilter.archived:
        return 'Archived';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final foreground = isDark ? AppColors.darkText : AppColors.lightText;

    final background = isDark
        ? AppColors.darkElevated.withValues(alpha: 0.75)
        : Colors.white.withValues(alpha: 0.43);

    return AppGlassPopupMenu<TaskFilter>(
      width: 172,
      offset: const Offset(0, 8),
      alignment: AppGlassPopupMenuAlignment.left,
      onSelected: onChanged,
      items: [
        AppGlassPopupMenuItem(
          value: TaskFilter.all,
          label: 'All Tasks',
          icon: Icons.grid_view_rounded,
          isSelected: value == TaskFilter.all,
        ),
        AppGlassPopupMenuItem(
          value: TaskFilter.active,
          label: 'Active',
          icon: Icons.play_circle_outline_rounded,
          isSelected: value == TaskFilter.active,
        ),
        AppGlassPopupMenuItem(
          value: TaskFilter.completed,
          label: 'Completed',
          icon: Icons.check_circle_outline_rounded,
          isSelected: value == TaskFilter.completed,
        ),
        AppGlassPopupMenuItem(
          value: TaskFilter.archived,
          label: 'Archived',
          icon: Icons.archive_outlined,
          isSelected: value == TaskFilter.archived,
        ),
      ],
      child: Container(
        height: 42,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark ? const Color(0xFF555555) : Colors.white,
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _label,
              style: TextStyle(
                color: foreground,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              color: foreground,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
