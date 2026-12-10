import 'package:flutter/material.dart';
import 'package:flutter_inset_shadow/flutter_inset_shadow.dart' as inset;

import '../theme/app_colors.dart';
import '../theme/app_dimensions.dart';

class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.size = 42,
    this.iconSize = 22,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final double iconSize;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final borderColor = isDark ? const Color(0xFF555555) : Colors.white;

    final shadowColor = isDark
        ? Colors.white.withValues(alpha: 0.32)
        : Colors.black.withValues(alpha: 0.25);

    final iconColor = isDark ? AppColors.darkText : AppColors.lightText;

    return SizedBox(
      width: size,
      height: size,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: Ink(
            decoration: inset.BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              border: Border.all(color: borderColor, width: 1.5),
              boxShadow: [
                inset.BoxShadow(
                  color: shadowColor,
                  blurRadius: 10,
                  offset: Offset.zero,
                  inset: true,
                ),
              ],
            ),
            child: Tooltip(
              message: tooltip ?? '',
              child: Icon(icon, size: iconSize, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}
