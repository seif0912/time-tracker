import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/app_colors.dart';
import 'app_icon_button.dart';
import '../theme/app_dimensions.dart';

class AppPageHeader extends StatelessWidget {
  const AppPageHeader({
    super.key,
    required this.title,
    required this.onSettingsTap,
    this.subtitle,
    this.titleStyle,
    this.subtitleStyle,
    this.isPro = false,
    this.onPlanTap,
    this.subtitleBelowHeader = true,
  });

  final String title;
  final String? subtitle;
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;
  final bool isPro;
  final VoidCallback onSettingsTap;
  final VoidCallback? onPlanTap;

  /// When true, title, plan badge and settings share a centered row,
  /// with the subtitle underneath.
  ///
  /// Set false for Home's original header layout.
  final bool subtitleBelowHeader;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final titleColor = isDark ? AppColors.darkText : AppColors.lightText;
    final subtitleColor = isDark
        ? AppColors.darkSecondaryText
        : AppColors.lightSecondaryText;

    final effectiveTitleStyle =
        titleStyle ??
        theme.textTheme.titleLarge?.copyWith(
          fontSize: 24,
          fontWeight: FontWeight.w600,
          color: titleColor,
        );

    final effectiveSubtitleStyle =
        subtitleStyle ??
        theme.textTheme.bodyMedium?.copyWith(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: subtitleColor,
        );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: subtitleBelowHeader
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: effectiveTitleStyle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    _buildPlanBadge(context, isDark),
                    const SizedBox(width: 12),
                    _buildSettingsButton(titleColor, isDark),
                  ],
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(subtitle!, style: effectiveSubtitleStyle),
                ],
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: effectiveTitleStyle),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(subtitle!, style: effectiveSubtitleStyle),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                _buildPlanBadge(context, isDark),
                const SizedBox(width: 12),
                _buildSettingsButton(titleColor, isDark),
              ],
            ),
    );
  }

  Widget _buildPlanBadge(BuildContext context, bool isDark) {
    return InkWell(
      onTap: isPro ? null : onPlanTap ?? () => context.push('/upgrade'),
      borderRadius: BorderRadius.circular(AppRadius.full),
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF29231D) : const Color(0xFFF8E9DC),
          borderRadius: BorderRadius.circular(AppRadius.full),
          border: Border.all(
            color: isDark ? const Color(0xFF55483B) : Colors.white,
            width: 1.5,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.workspace_premium_outlined,
              size: 17,
              color: isDark ? Colors.white : Colors.black,
            ),
            const SizedBox(width: 5),
            Text(
              isPro ? 'Pro' : 'Free',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : Colors.black,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingsButton(Color titleColor, bool isDark) {
    return AppIconButton(
      icon: Icons.tune_rounded,
      tooltip: 'Settings',
      onTap: onSettingsTap,
    );
  }
}
