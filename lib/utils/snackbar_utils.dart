import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_text_styles.dart';

/// Utility class for showing consistent SnackBars throughout the app
class SnackBarUtils {
  // Prevent instantiation
  SnackBarUtils._();

  static const _cardColor = Color(0xFF0F172A);

  /// Base method: dark floating card with a status dot, message and a
  /// countdown bar that runs for [duration].
  static void _showSnackBar(
    BuildContext context, {
    required String message,
    required Color backgroundColor,
    required IconData icon,
    Duration duration = const Duration(seconds: 3),
    SnackBarAction? action,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: _SnackContent(
          message: message,
          color: backgroundColor,
          leading: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: backgroundColor,
              shape: BoxShape.circle,
            ),
          ),
          countdown: duration,
        ),
        padding: EdgeInsets.zero,
        backgroundColor: _cardColor,
        elevation: 6,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        clipBehavior: Clip.antiAlias,
        duration: duration,
        action: action,
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 16),
      ),
    );
  }

  /// Show error SnackBar (red background)
  static void showError(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 4),
    SnackBarAction? action,
  }) {
    _showSnackBar(
      context,
      message: message,
      backgroundColor: AppColors.error,
      icon: Icons.error_outline,
      duration: duration,
      action: action,
    );
  }

  /// Show success SnackBar (green background)
  static void showSuccess(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
    SnackBarAction? action,
  }) {
    _showSnackBar(
      context,
      message: message,
      backgroundColor: AppColors.success,
      icon: Icons.check_circle_outline,
      duration: duration,
      action: action,
    );
  }

  /// Show info SnackBar (blue background)
  static void showInfo(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
    SnackBarAction? action,
  }) {
    _showSnackBar(
      context,
      message: message,
      backgroundColor: AppColors.info,
      icon: Icons.info_outline,
      duration: duration,
      action: action,
    );
  }

  /// Show warning SnackBar (amber background)
  static void showWarning(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
    SnackBarAction? action,
  }) {
    _showSnackBar(
      context,
      message: message,
      backgroundColor: AppColors.warning,
      icon: Icons.warning_amber_outlined,
      duration: duration,
      action: action,
    );
  }

  /// Show loading/updating SnackBar with progress indicator
  static void showLoading(
    BuildContext context,
    String message, {
    Color backgroundColor = AppColors.primary,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: _SnackContent(
          message: message,
          color: backgroundColor,
          leading: const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
            ),
          ),
        ),
        padding: EdgeInsets.zero,
        backgroundColor: _cardColor,
        elevation: 6,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        clipBehavior: Clip.antiAlias,
        duration: const Duration(days: 365), // Long duration for loading
        margin: const EdgeInsets.fromLTRB(14, 0, 14, 16),
      ),
    );
  }

  /// Hide current SnackBar
  static void hide(BuildContext context) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
  }

  /// Clear all SnackBars
  static void clearAll(BuildContext context) {
    ScaffoldMessenger.of(context).clearSnackBars();
  }

  /// Show custom SnackBar with full customization
  static void showCustom(
    BuildContext context, {
    required Widget content,
    Color backgroundColor = const Color(0xFF323232),
    Duration duration = const Duration(seconds: 3),
    SnackBarAction? action,
    EdgeInsets margin = const EdgeInsets.all(16),
    double borderRadius = 12,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: content,
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(borderRadius),
        ),
        duration: duration,
        action: action,
        margin: margin,
      ),
    );
  }
}

class _SnackContent extends StatelessWidget {
  final String message;
  final Color color;
  final Widget leading;
  final Duration? countdown;

  const _SnackContent({
    required this.message,
    required this.color,
    required this.leading,
    this.countdown,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 13, 14, 12),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  message,
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 2,
          child: countdown == null
              ? ColoredBox(color: Colors.white.withValues(alpha: 0.1))
              : TweenAnimationBuilder<double>(
                  tween: Tween(begin: 1, end: 0),
                  duration: countdown!,
                  builder: (context, value, _) => LinearProgressIndicator(
                    value: value,
                    minHeight: 2,
                    color: color,
                    backgroundColor: Colors.white.withValues(alpha: 0.1),
                  ),
                ),
        ),
      ],
    );
  }
}
