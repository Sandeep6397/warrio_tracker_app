import 'package:flutter/material.dart';

/// App-wide color palette following Material Design 3 principles
/// This ensures consistent branding across the entire app
class AppColors {
  // Primary Brand Colors - Electric Blue & Purple Gradient
  static const Color primary = Color(0xFF4F46E5); // Indigo
  static const Color primaryDark = Color(0xFF4338CA);
  static const Color primaryLight = Color(0xFF818CF8);

  static const Color secondary = Color(0xFF7C3AED); // Purple
  static const Color secondaryDark = Color(0xFF6D28D9);
  static const Color secondaryLight = Color(0xFFA78BFA);

  // Accent Colors
  static const Color accent = Color(0xFFFF6B6B); // Coral
  static const Color accentLight = Color(0xFFFF8E8E);

  // Semantic Colors
  static const Color success = Color(0xFF10B981); // Green
  static const Color warning = Color(0xFFF59E0B); // Amber
  static const Color error = Color(0xFFF43F5E); // Rose
  static const Color info = Color(0xFF3B82F6); // Blue

  // Neutral Colors - Light Mode
  static const Color background = Color(0xFFF8FAFC); // Slate-50 canvas
  static const Color surface = Color(0xFFFFFFFF); // Cards
  static const Color surfaceVariant = Color(0xFFF1F5F9); // Tiles / tracks
  static const Color border = Color(0xFFE2E8F0);

  // Text Colors - Light Mode
  static const Color textPrimary = Color(0xFF0F172A);
  static const Color textSecondary = Color(0xFF475569);
  static const Color textMuted = Color(0xFF64748B);
  static const Color textTertiary = Color(0xFF94A3B8);
  static const Color textDisabled = Color(0xFFCBD5E1);

  // Dark Mode Colors
  static const Color backgroundDark = Color(0xFF0F172A);
  static const Color surfaceDark = Color(0xFF1E293B);
  static const Color surfaceVariantDark = Color(0xFF263348);
  static const Color borderDark = Color(0xFF334155);
  static const Color primaryOnDark = Color(0xFF6366F1);
  static const Color accentOnDark = Color(0xFFA5B4FC);

  // Status colors - Dark Mode (brighter for contrast on slate)
  static const Color successDark = Color(0xFF34D399);
  static const Color warningDark = Color(0xFFFBBF24);
  static const Color errorDark = Color(0xFFFB7185);

  // Text Colors - Dark Mode
  static const Color textPrimaryDark = Color(0xFFF1F5F9);
  static const Color textSecondaryDark = Color(0xFF94A3B8);
  static const Color textTertiaryDark = Color(0xFF64748B);

  // Gradient Colors
  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primary, secondary],
  );

  static const LinearGradient accentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, Color(0xFFFEA07E)],
  );

  static const LinearGradient successGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [success, Color(0xFF34D399)],
  );

  // Glass Morphism Colors
  static Color glassSurface = Colors.white.withOpacity(0.2);
  static Color glassBorder = Colors.white.withOpacity(0.3);

  // Shadows
  static List<BoxShadow> cardShadow = [
    BoxShadow(
      color: Colors.black.withOpacity(0.08),
      blurRadius: 20,
      offset: const Offset(0, 4),
    ),
  ];

  static List<BoxShadow> buttonShadow = [
    BoxShadow(
      color: primary.withOpacity(0.3),
      blurRadius: 15,
      offset: const Offset(0, 8),
    ),
  ];
}
