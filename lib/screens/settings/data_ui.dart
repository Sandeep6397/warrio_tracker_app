import 'package:flutter/material.dart';

import '../../utils/app_colors.dart';

/// Shared palette + building blocks for the Export / Import data screens.
class DataUi {
  final BuildContext context;
  DataUi(this.context);

  ColorScheme get scheme => Theme.of(context).colorScheme;
  bool get isDark => Theme.of(context).brightness == Brightness.dark;
  Color get brand => isDark ? AppColors.primaryOnDark : AppColors.primary;
  Color get accent => isDark ? AppColors.accentOnDark : AppColors.primary;
  Color get accentBg => accent.withValues(alpha: isDark ? 0.16 : 0.08);
  Color get emerald => isDark ? AppColors.successDark : AppColors.success;
  Color get amber => isDark ? AppColors.warningDark : AppColors.warning;
  Color get rose => isDark ? AppColors.errorDark : AppColors.error;
  Color get sky => isDark ? const Color(0xFF38BDF8) : const Color(0xFF0EA5E9);
  Color get sub =>
      isDark ? AppColors.textSecondaryDark : AppColors.textSecondary;
  Color get muted => AppColors.textMuted;

  Widget card({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.all(16),
    Color? color,
    Color? borderColor,
  }) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borderColor ?? scheme.outlineVariant),
      ),
      child: child,
    );
  }

  Widget label(String text) => Text(
    text.toUpperCase(),
    style: TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.8,
      color: muted,
    ),
  );

  Widget tag(String text, Color color, {bool bordered = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(6),
      border: bordered ? Border.all(color: color.withValues(alpha: 0.3)) : null,
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 9,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.3,
        color: color,
      ),
    ),
  );

  TextStyle title([double size = 14]) => TextStyle(
    fontSize: size,
    fontWeight: FontWeight.w800,
    color: scheme.onSurface,
  );

  TextStyle caption([double size = 11]) =>
      TextStyle(fontSize: size, height: 1.4, color: sub);

  Widget primaryButton({
    required String label,
    required IconData icon,
    VoidCallback? onTap,
    bool busy = false,
  }) {
    return Opacity(
      opacity: onTap == null ? 0.55 : 1,
      child: Material(
        color: brand,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: SizedBox(
            height: 52,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(icon, size: 18, color: Colors.white),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget statTile(
    String value,
    String text, {
    Color? valueColor,
    Color? tint,
    String? footnote,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      decoration: BoxDecoration(
        color: tint?.withValues(alpha: 0.1) ?? scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: tint?.withValues(alpha: 0.3) ?? scheme.outlineVariant,
        ),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: valueColor ?? scheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            text,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: tint != null ? scheme.onSurface : muted,
            ),
          ),
          if (footnote != null)
            Text(footnote, style: TextStyle(fontSize: 9, color: sub)),
        ],
      ),
    );
  }
}
