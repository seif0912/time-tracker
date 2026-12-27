import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

// import 'package:time_tracker/core/theme/app_colors.dart';

enum ConfirmationSheetVariant { normal, red }

class AppConfirmationBottomSheet extends StatelessWidget {
  const AppConfirmationBottomSheet({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.onConfirm,
    required this.icon,
    this.variant = ConfirmationSheetVariant.normal,
    this.cancelLabel = 'Cancel',
  });

  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final IconData icon;
  final VoidCallback onConfirm;
  final ConfirmationSheetVariant variant;

  static Future<void> show(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
    required IconData icon,
    required VoidCallback onConfirm,
    ConfirmationSheetVariant variant = ConfirmationSheetVariant.normal,
    String cancelLabel = 'Cancel',
  }) {
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.black.withValues(alpha: 0.55),
      builder: (_) => AppConfirmationBottomSheet(
        title: title,
        message: message,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        icon: icon,
        onConfirm: onConfirm,
        variant: variant,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isRed = variant == ConfirmationSheetVariant.red;

    // Adjust this value to change the SVG overlay zoom.
    const double svgZoom = 2.3;

    final foreground = isDark
        ? const Color(0xFFF5F1E8)
        : const Color(0xFF171717);

    final muted = isDark ? const Color(0xFFC8C4BA) : const Color(0xFF55534D);

    final accent = isRed ? const Color(0xFFDB3939) : const Color(0xFF171717);

    final backgroundColor = isDark ? const Color(0xFF251819) : Colors.white;

    final iconBackground = isRed
        ? const Color(0xFFFFCECE)
        : (isDark ? const Color(0xFF30302D) : const Color(0xFFF3EFE6));

    final iconColor = isRed
        ? const Color(0xFFDB3939)
        : (isDark ? const Color(0xFFE8E3D9) : const Color(0xFF171717));

    final backgroundAsset = isRed
        ? (isDark
              ? 'assets/backgrounds/bottom_scheet_background_dark_red.svg'
              : 'assets/backgrounds/bottom_scheet_background_light_red.svg')
        : (isDark
              ? 'assets/backgrounds/bottom_scheet_background_dark_white.svg'
              : 'assets/backgrounds/bottom_scheet_background_light_white.svg');

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Stack(
          children: [
            // Base background color.
            Positioned.fill(child: ColoredBox(color: backgroundColor)),

            // Decorative SVG overlay.
            Positioned.fill(
              child: ClipRect(
                child: Transform.scale(
                  scale: svgZoom, // Change zoom here.
                  child: SvgPicture.asset(backgroundAsset, fit: BoxFit.cover),
                ),
              ),
            ),

            // Bottom sheet content.
            Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                60,
                24,
                80 + MediaQuery.of(context).viewInsets.bottom,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Icon circle: 72 × 72.
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: iconBackground,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(icon, size: 30, color: iconColor),
                  ),

                  const SizedBox(height: 20),

                  // Title: 22px, medium.
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 22,
                      fontWeight: FontWeight.w500,
                    ),
                  ),

                  const SizedBox(height: 10),

                  // Description: 16px, regular.
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: muted,
                      fontSize: 16,
                      fontWeight: FontWeight.w400,
                      height: 1.5,
                    ),
                  ),

                  const SizedBox(height: 28),

                  // Confirm button.
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        onConfirm();
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: isRed
                            ? accent
                            : (isDark ? const Color(0xFFF5F1E8) : accent),
                        foregroundColor: isRed || !isDark
                            ? Colors.white
                            : const Color(0xFF171717),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                        elevation: 0,
                      ),
                      child: Text(
                        confirmLabel,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Cancel button.
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: foreground,
                        side: BorderSide(
                          color: isDark
                              ? const Color(0xFF77736D)
                              : const Color(0xFF99938B),
                          width: 1.4,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(30),
                        ),
                      ),
                      child: Text(
                        cancelLabel,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
