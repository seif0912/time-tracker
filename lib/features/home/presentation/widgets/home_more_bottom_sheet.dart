import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';

class HomeMoreBottomSheet extends StatelessWidget {
  const HomeMoreBottomSheet({
    super.key,
    required this.taskId,
    required this.onDiscard,
    required this.hasSession,
  });

  final int taskId;
  final Future<void> Function() onDiscard;
  final bool hasSession;

  static Future<void> show(
    BuildContext context, {
    required int taskId,
    required Future<void> Function() onDiscard,
    bool hasSession = true,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black54,
      useSafeArea: false,
      builder: (_) => HomeMoreBottomSheet(
        taskId: taskId,
        onDiscard: onDiscard,
        hasSession: hasSession,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final foreground = isDark ? AppColors.darkText : AppColors.lightText;

    final secondary = isDark
        ? AppColors.darkSecondaryText
        : AppColors.lightSecondaryText;

    final background = isDark
        ? const Color(0xFF191918)
        : const Color(0xFFFAF9F5);

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(34)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),

            // Drag handle
            Container(
              width: 48,
              height: 5,
              decoration: BoxDecoration(
                color: isDark ? Colors.white24 : Colors.black26,
                borderRadius: BorderRadius.circular(10),
              ),
            ),

            // Header
            SizedBox(
              height: 48,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Center(
                    child: Text(
                      'More',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close),
                    ),
                  ),
                ],
              ),
            ),

            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // SESSION
                    // _sectionTitle('SESSION', secondary),
                    if (hasSession) ...[
                      _sectionTitle('SESSION', secondary),

                      _MoreActionTile(
                        icon: Icons.edit_note_rounded,
                        title: 'Add Note',
                        isPro: true,
                        foreground: foreground,
                        onTap: () => _openUpgrade(context),
                      ),

                      _MoreActionTile(
                        icon: Icons.edit_document,
                        title: 'Edit Session',
                        isPro: true,
                        foreground: foreground,
                        onTap: () => _openUpgrade(context),
                      ),

                      const SizedBox(height: 24),
                    ],

                    const SizedBox(height: 24),

                    // TASK
                    _sectionTitle('TASK', secondary),

                    _MoreActionTile(
                      icon: Icons.assignment_outlined,
                      title: 'View Task Details',
                      foreground: foreground,
                      onTap: () {
                        Navigator.pop(context);
                        context.push('/tasks/$taskId');
                      },
                    ),

                    const SizedBox(height: 24),

                    // TIMER
                    _sectionTitle('TIMER', secondary),

                    _MoreActionTile(
                      icon: Icons.notifications_none_rounded,
                      title: 'Set Timer Reminder',
                      isPro: true,
                      foreground: foreground,
                      onTap: () => _openUpgrade(context),
                    ),

                    const SizedBox(height: 28),

                    // DESTRUCTIVE ACTION
                    if (hasSession) ...[
                      const SizedBox(height: 28),

                      _MoreActionTile(
                        icon: Icons.delete_outline_rounded,
                        title: 'Discard Session',
                        foreground: AppColors.red,
                        isDestructive: true,
                        onTap: () => _confirmDiscard(context),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, Color color) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 2),
      child: Text(
        title,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w500,
          letterSpacing: 0.3,
        ),
      ),
    );
  }

  void _openUpgrade(BuildContext context) {
    Navigator.pop(context);
    context.push('/upgrade');
  }

  Future<void> _confirmDiscard(BuildContext context) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF242421) : Colors.white,
        title: const Text('Discard Session?'),
        content: const Text(
          'This session will be permanently discarded. '
          'Its tracked time will not be saved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFD74747),
            ),
            child: const Text('Discard'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    Navigator.pop(context);

    await onDiscard();
  }
}

class _MoreActionTile extends StatelessWidget {
  const _MoreActionTile({
    required this.icon,
    required this.title,
    required this.foreground,
    required this.onTap,
    this.isPro = false,
    this.isDestructive = false,
  });

  final IconData icon;
  final String title;
  final Color foreground;
  final VoidCallback onTap;
  final bool isPro;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final crownColor = isDark
        ? const Color(0xFFB8B6C0)
        : const Color(0xFF55545F);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        height: 48,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Row(
            children: [
              Icon(icon, size: 25, color: foreground),

              const SizedBox(width: 20),

              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                    color: foreground,
                  ),
                ),
              ),

              if (isPro) ...[
                Icon(
                  Icons.workspace_premium_rounded,
                  size: 20,
                  color: crownColor,
                ),
                const SizedBox(width: 4),
                Text('Pro', style: TextStyle(fontSize: 12, color: foreground)),
                const SizedBox(width: 20),
              ],

              Icon(Icons.chevron_right_rounded, size: 28, color: foreground),
            ],
          ),
        ),
      ),
    );
  }
}
