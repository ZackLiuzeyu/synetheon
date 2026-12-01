import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'style.dart';

/// One entry of a [GlassDropdownButton] menu.
///
/// Same look and behaviour as pncs_app's `GlassDropdownButton`
/// (lib/widgets/glass_dropdown_button.dart), without the backdrop blur.
/// [enabled] and [dividerBefore] are additions this app's menus need.
class GlassDropdownItem<T> {
  final T value;
  final String label;
  final IconData? icon;
  final Color? textColor;
  final Color? iconColor;
  final bool enabled;
  final bool dividerBefore;

  const GlassDropdownItem({
    required this.value,
    required this.label,
    this.icon,
    this.textColor,
    this.iconColor,
    this.enabled = true,
    this.dividerBefore = false,
  });
}

/// The app's only dropdown / popup menu: never use PopupMenuButton or DropdownButton.
class GlassDropdownButton<T> extends StatefulWidget {
  final Widget? icon;
  final Widget? customButton;
  final List<GlassDropdownItem<T>> items;
  final T? selectedValue;
  final ValueChanged<T> onSelected;
  final EdgeInsetsGeometry? padding;
  final String? tooltip;
  final double dropdownWidth;
  final double dropdownItemHeight;
  final bool matchButtonWidth;
  final double? maxHeight;
  final bool enabled;

  const GlassDropdownButton({
    super.key,
    this.icon,
    this.customButton,
    required this.items,
    required this.onSelected,
    this.selectedValue,
    this.padding,
    this.tooltip,
    this.dropdownWidth = 160.0,
    this.dropdownItemHeight = 32.0,
    this.matchButtonWidth = false,
    this.maxHeight,
    this.enabled = true,
  });

  @override
  State<GlassDropdownButton<T>> createState() => _GlassDropdownButtonState<T>();
}

/// Desktop vs. touch sizing, decided the same way pncs_app does.
bool dropdownIsDesktop(BuildContext context) =>
    MediaQuery.of(context).size.width > 800 ||
    (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.windows ||
            defaultTargetPlatform == TargetPlatform.macOS ||
            defaultTargetPlatform == TargetPlatform.linux));

class _GlassDropdownButtonState<T> extends State<GlassDropdownButton<T>> {
  bool _isButtonHovered = false;

  /// Width the longest label needs (matches the item widget's padding, icon and check mark)
  double _requiredMenuWidth(BuildContext context, bool isMobile) {
    final double fontSize = isMobile ? 15.0 : 13.0;
    final double iconSize = isMobile ? 22.0 : 14.0;
    final scaler = MediaQuery.textScalerOf(context);
    double widest = 0;
    for (final item in widget.items) {
      final painter = TextPainter(
        text: TextSpan(
          text: item.label,
          style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w600),
        ),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      double w = painter.width;
      if (item.icon != null) w += iconSize + (isMobile ? 14 : 6);
      w += iconSize;
      widest = math.max(widest, w);
    }
    return widest + 8 + (isMobile ? 28 : 20) + 2 + 6;
  }

  void _showDropdown(BuildContext context) {
    final RenderBox button = context.findRenderObject() as RenderBox;
    final RenderBox overlay =
        Navigator.of(context, rootNavigator: true).overlay!.context.findRenderObject() as RenderBox;
    final Offset buttonPosition = button.localToGlobal(Offset.zero, ancestor: overlay);
    final Size buttonSize = button.size;
    final Size overlaySize = overlay.size;

    final isMobile = !dropdownIsDesktop(context);

    final double defaultWidth = isMobile ? 216.0 : 160.0;
    final double itemHeight = isMobile
        ? (widget.dropdownItemHeight == 32.0 ? 48.0 : widget.dropdownItemHeight * 1.35)
        : widget.dropdownItemHeight;
    final double baseMenuWidth = widget.matchButtonWidth
        ? buttonSize.width
        : (widget.dropdownWidth == 160.0 ? defaultWidth : widget.dropdownWidth);
    final double menuWidth = math.min(
      math.max(baseMenuWidth, _requiredMenuWidth(context, isMobile)),
      overlaySize.width - 24,
    );

    final double spaceAbove = buttonPosition.dy - MediaQuery.of(context).padding.top - 8.0;
    final double spaceBelow = overlaySize.height - (buttonPosition.dy + buttonSize.height) - 16.0;

    final double maxAllowedHeight = widget.maxHeight ?? double.infinity;
    final double estimatedContentHeight = (widget.items.length * itemHeight) + (isMobile ? 20.0 : 12.0);
    final double desiredHeight = math.min(estimatedContentHeight, maxAllowedHeight);

    double? top;
    double? bottom;
    final bool showUpward = spaceBelow < desiredHeight && spaceAbove > spaceBelow;
    final double space = math.max(60.0, showUpward ? spaceAbove : spaceBelow);
    final double menuHeight = widget.maxHeight != null ? math.min(desiredHeight, space) : space;
    if (showUpward) {
      bottom = overlaySize.height - buttonPosition.dy + 6.0;
    } else {
      top = buttonPosition.dy + buttonSize.height + 6.0;
    }

    double? left;
    double? right;
    if (widget.matchButtonWidth) {
      // A menu wider than its button (long labels) must still stay on screen
      left = buttonPosition.dx.clamp(12.0, math.max(12.0, overlaySize.width - menuWidth - 12.0));
    } else {
      final double buttonRight = buttonPosition.dx + buttonSize.width;
      final double calculatedRight = overlaySize.width - buttonRight;
      final bool preferRightAlign =
          (buttonPosition.dx + buttonSize.width / 2) > (overlaySize.width / 2) ||
          (buttonPosition.dx + menuWidth > overlaySize.width - 16.0);
      if (preferRightAlign && (buttonRight >= menuWidth + 12.0 || calculatedRight >= 12.0)) {
        right = calculatedRight.clamp(12.0, math.max(12.0, overlaySize.width - menuWidth - 12.0));
      } else {
        left = buttonPosition.dx.clamp(12.0, math.max(12.0, overlaySize.width - menuWidth - 12.0));
      }
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final double borderRadius = isMobile ? 12.0 : 8.0;
    final double iconSize = isMobile ? 22.0 : 14.0;
    final double fontSize = isMobile ? 15.0 : 12.0;
    final selectedColor = AppColors.accent(context);

    showGeneralDialog(
      context: context,
      useRootNavigator: true,
      barrierColor: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
      barrierDismissible: true,
      barrierLabel: 'menu',
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (context, animation, secondaryAnimation) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
        return Stack(
          children: [
            Positioned(
              top: top,
              bottom: bottom,
              left: left,
              right: right,
              child: FadeTransition(
                opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: showUpward ? const Offset(0, 0.05) : const Offset(0, -0.05),
                    end: Offset.zero,
                  ).animate(curved),
                  child: ClipRect(
                    child: AnimatedBuilder(
                      animation: curved,
                      builder: (context, child) => Align(
                        alignment: showUpward ? Alignment.bottomCenter : Alignment.topCenter,
                        heightFactor: curved.value.clamp(0.0, 1.0),
                        child: child,
                      ),
                      child: Material(
                        color: Colors.transparent,
                        child: Container(
                          width: menuWidth,
                          constraints: BoxConstraints(maxHeight: menuHeight),
                          // Paper (ink at night) with a gold hairline and a warm shadow
                          decoration: BoxDecoration(
                            color: AppColors.cardBackground(context),
                            borderRadius: BorderRadius.circular(borderRadius),
                            border: Border.all(color: selectedColor.withValues(alpha: isDark ? 0.45 : 0.5), width: 0.8),
                            boxShadow: [
                              BoxShadow(
                                color: (isDark ? Colors.black : const Color(0xFF5A4520)).withValues(alpha: isDark ? 0.5 : 0.14),
                                blurRadius: isMobile ? 22 : 18,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(borderRadius),
                            child: SingleChildScrollView(
                              physics: const ClampingScrollPhysics(),
                              padding: EdgeInsets.symmetric(vertical: isMobile ? 6 : 4),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (final item in widget.items) ...[
                                    if (item.dividerBefore)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                        child: Divider(height: 1, thickness: 0.8, color: selectedColor.withValues(alpha: 0.3)),
                                      ),
                                    GlassDropdownItemWidget<T>(
                                      item: item,
                                      isSelected: item.value == widget.selectedValue,
                                      isDark: isDark,
                                      isMobile: isMobile,
                                      fontSize: fontSize,
                                      iconSize: iconSize,
                                      selectedColor: selectedColor,
                                      defaultTextColor: Theme.of(context).colorScheme.onSurface,
                                      defaultIconColor: Theme.of(context).hintColor,
                                      onTap: () {
                                        Navigator.pop(context);
                                        widget.onSelected(item.value);
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) => child,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final onTap = widget.enabled && widget.items.isNotEmpty ? () => _showDropdown(context) : null;

    Widget button;
    if (widget.customButton != null) {
      button = MouseRegion(
        cursor: onTap != null ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _isButtonHovered = true),
        onExit: (_) => setState(() => _isButtonHovered = false),
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutCubic,
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.input),
              color: _isButtonHovered && onTap != null ? AppColors.accent(context).withValues(alpha: 0.09) : Colors.transparent,
              border: Border.all(
                color: _isButtonHovered && onTap != null ? AppColors.accent(context).withValues(alpha: 0.4) : Colors.transparent,
                width: 1.0,
              ),
            ),
            child: Opacity(opacity: widget.enabled ? 1 : 0.45, child: widget.customButton),
          ),
        ),
      );
    } else {
      button = InkWell(
        onTap: onTap,
        customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.button)),
        splashFactory: NoSplash.splashFactory,
        hoverColor: AppColors.accent(context).withValues(alpha: isDark ? 0.16 : 0.10),
        highlightColor: AppColors.accent(context).withValues(alpha: 0.2),
        child: Padding(padding: widget.padding ?? const EdgeInsets.all(8.0), child: widget.icon),
      );
    }

    if (widget.tooltip != null) return Tooltip(message: widget.tooltip!, child: button);
    return button;
  }
}

@visibleForTesting
class GlassDropdownItemWidget<T> extends StatefulWidget {
  final GlassDropdownItem<T> item;
  final bool isSelected;
  final bool isDark;
  final bool isMobile;
  final double fontSize;
  final double iconSize;
  final Color selectedColor;
  final Color defaultTextColor;
  final Color defaultIconColor;
  final VoidCallback onTap;

  const GlassDropdownItemWidget({
    super.key,
    required this.item,
    required this.isSelected,
    required this.isDark,
    required this.isMobile,
    required this.fontSize,
    required this.iconSize,
    required this.selectedColor,
    required this.defaultTextColor,
    required this.defaultIconColor,
    required this.onTap,
  });

  @override
  State<GlassDropdownItemWidget<T>> createState() => _GlassDropdownItemWidgetState<T>();
}

class _GlassDropdownItemWidgetState<T> extends State<GlassDropdownItemWidget<T>> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.item.enabled;
    final hovered = _isHovered && enabled;
    final Color backgroundColor = hovered
        ? widget.selectedColor.withValues(alpha: widget.isDark ? 0.16 : 0.11)
        : widget.isSelected
        ? widget.selectedColor.withValues(alpha: widget.isDark ? 0.10 : 0.06)
        : Colors.transparent;
    final textColor = widget.item.textColor ?? widget.defaultTextColor;
    final iconColor = hovered || widget.isSelected
        ? widget.selectedColor
        : (widget.item.iconColor ?? widget.item.textColor ?? widget.defaultIconColor);

    return Semantics(
      button: true,
      enabled: enabled,
      selected: widget.isSelected,
      child: MouseRegion(
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: enabled ? widget.onTap : null,
          behavior: HitTestBehavior.opaque,
          child: Opacity(
            opacity: enabled ? 1 : 0.38,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
              padding: EdgeInsets.symmetric(horizontal: widget.isMobile ? 14 : 11, vertical: widget.isMobile ? 10 : 8),
              // A gold rule at the left marks the row under the pointer or the chosen one
              decoration: BoxDecoration(
                color: backgroundColor,
                borderRadius: BorderRadius.circular(widget.isMobile ? 8 : 5),
                border: Border(left: BorderSide(color: hovered || widget.isSelected ? widget.selectedColor : Colors.transparent, width: 2)),
              ),
              child: Row(
                children: [
                  if (widget.item.icon != null) ...[
                    Icon(widget.item.icon, size: widget.iconSize, color: iconColor),
                    SizedBox(width: widget.isMobile ? 14 : 6),
                  ],
                  Expanded(
                    child: Text(
                      widget.item.label,
                      style: TextStyle(
                        fontSize: widget.fontSize,
                        fontWeight: widget.isSelected ? FontWeight.w600 : FontWeight.normal,
                        letterSpacing: 0.3,
                        color: textColor,
                      ),
                      softWrap: true,
                    ),
                  ),
                  if (widget.isSelected)
                    Transform.rotate(angle: 0.7854, child: Container(width: 5.5, height: 5.5, color: widget.selectedColor)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
