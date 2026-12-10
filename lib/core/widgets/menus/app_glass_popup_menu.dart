import 'dart:ui';

import 'package:flutter/material.dart';

enum AppGlassPopupMenuAlignment { left, right }

class AppGlassPopupMenuItem<T> {
  const AppGlassPopupMenuItem({
    required this.value,
    required this.label,
    required this.icon,
    this.isDestructive = false,
    this.isSelected = false,
  });

  final T value;
  final String label;
  final IconData icon;
  final bool isDestructive;
  final bool isSelected;
}

class AppGlassPopupMenu<T> extends StatefulWidget {
  const AppGlassPopupMenu({
    super.key,
    required this.items,
    required this.onSelected,
    required this.child,
    this.width = 184,
    this.offset = const Offset(0, 8),
    this.alignment = AppGlassPopupMenuAlignment.right,
  });

  final List<AppGlassPopupMenuItem<T>> items;
  final ValueChanged<T> onSelected;
  final Widget child;
  final double width;
  final Offset offset;
  final AppGlassPopupMenuAlignment alignment;

  @override
  State<AppGlassPopupMenu<T>> createState() => _AppGlassPopupMenuState<T>();
}

class _AppGlassPopupMenuState<T> extends State<AppGlassPopupMenu<T>> {
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;

  bool get _isOpen => _overlayEntry != null;

  void _toggleMenu() {
    if (_isOpen) {
      _closeMenu();
    } else {
      _openMenu();
    }
  }

  void _openMenu() {
    final overlay = Overlay.of(context);

    final isLeftAligned = widget.alignment == AppGlassPopupMenuAlignment.left;

    _overlayEntry = OverlayEntry(
      builder: (overlayContext) {
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: _closeMenu,
                child: const SizedBox.expand(),
              ),
            ),
            CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              targetAnchor: isLeftAligned
                  ? Alignment.bottomLeft
                  : Alignment.bottomRight,
              followerAnchor: isLeftAligned
                  ? Alignment.topLeft
                  : Alignment.topRight,
              offset: widget.offset,
              child: Material(
                color: Colors.transparent,
                child: _GlassMenuSurface<T>(
                  width: widget.width,
                  items: widget.items,
                  onSelected: (value) {
                    _closeMenu();
                    widget.onSelected(value);
                  },
                ),
              ),
            ),
          ],
        );
      },
    );

    overlay.insert(_overlayEntry!);
    setState(() {});
  }

  void _closeMenu() {
    _overlayEntry?.remove();
    _overlayEntry = null;

    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _overlayEntry?.remove();
    _overlayEntry = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CompositedTransformTarget(
      link: _layerLink,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleMenu,
        child: widget.child,
      ),
    );
  }
}

class _GlassMenuSurface<T> extends StatelessWidget {
  const _GlassMenuSurface({
    required this.width,
    required this.items,
    required this.onSelected,
  });

  final double width;
  final List<AppGlassPopupMenuItem<T>> items;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final background = isDark
        ? const Color(0xFF17191D).withValues(alpha: 0.80)
        : const Color(0xFFEEF3FF).withValues(alpha: 0.80);

    final borderColor = isDark ? const Color(0xFF333333) : Colors.white;

    final innerShadowColor = isDark
        ? const Color(0xFF303032).withValues(alpha: 0.64)
        : Colors.white.withValues(alpha: 0.30);

    final textColor = isDark
        ? const Color(0xFFF0F0F0)
        : const Color(0xFF252525);

    return ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
        child: Container(
          width: width,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: borderColor, width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                offset: const Offset(0, 4),
                blurRadius: 12,
              ),
            ],
          ),
          child: CustomPaint(
            painter: _InnerShadowPainter(
              color: innerShadowColor,
              blur: isDark ? 22 : 17,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  _MenuRow<T>(
                    item: items[i],
                    defaultColor: textColor,
                    onTap: () => onSelected(items[i].value),
                  ),
                  if (i != items.length - 1)
                    Divider(
                      height: 1,
                      thickness: 0.5,
                      indent: 12,
                      endIndent: 12,
                      color: textColor.withValues(alpha: 0.08),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuRow<T> extends StatelessWidget {
  const _MenuRow({
    required this.item,
    required this.defaultColor,
    required this.onTap,
  });

  final AppGlassPopupMenuItem<T> item;
  final Color defaultColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final color = item.isDestructive
        ? const Color(0xFFE5393D)
        : item.isSelected
        ? Theme.of(context).colorScheme.primary
        : defaultColor;

    final selectedBackground = item.isSelected
        ? Theme.of(
            context,
          ).colorScheme.primary.withValues(alpha: isDark ? 0.16 : 0.10)
        : Colors.transparent;

    return Material(
      color: selectedBackground,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 41,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11),
            child: Row(
              children: [
                Icon(item.icon, size: 17, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontSize: 12,
                      fontWeight: item.isSelected
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                ),
                if (item.isSelected)
                  Icon(Icons.check_rounded, size: 16, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InnerShadowPainter extends CustomPainter {
  const _InnerShadowPainter({required this.color, required this.blur});

  final Color color;
  final double blur;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(rect.deflate(1), const Radius.circular(12)),
      );

    canvas.save();
    canvas.clipPath(path);

    final shadowPaint = Paint()
      ..color = color
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur / 2);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.shift(const Offset(0, -2)),
        const Radius.circular(13),
      ),
      shadowPaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _InnerShadowPainter oldDelegate) {
    return color != oldDelegate.color || blur != oldDelegate.blur;
  }
}
