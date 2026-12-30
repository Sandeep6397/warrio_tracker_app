import 'package:flutter/material.dart';

/// App-wide constants for spacing, sizing, and other design tokens
class AppConstants {
  // Spacing Scale (8pt grid system)
  static const double spacing4 = 4.0;
  static const double spacing8 = 8.0;
  static const double spacing12 = 12.0;
  static const double spacing16 = 16.0;
  static const double spacing20 = 20.0;
  static const double spacing24 = 24.0;
  static const double spacing32 = 32.0;
  static const double spacing40 = 40.0;
  static const double spacing48 = 48.0;
  static const double spacing64 = 64.0;

  // Border Radius
  static const double radiusSmall = 8.0;
  static const double radiusMedium = 12.0;
  static const double radiusLarge = 16.0;
  static const double radiusXLarge = 20.0;
  static const double radiusXXLarge = 24.0;
  static const double radiusRound = 999.0;

  // Icon Sizes
  static const double iconSmall = 16.0;
  static const double iconMedium = 24.0;
  static const double iconLarge = 32.0;
  static const double iconXLarge = 48.0;

  // Button Heights
  static const double buttonHeightSmall = 40.0;
  static const double buttonHeightMedium = 48.0;
  static const double buttonHeightLarge = 56.0;

  // Input Field Heights
  static const double inputHeight = 56.0;

  // Card Elevation
  static const double elevationLow = 2.0;
  static const double elevationMedium = 4.0;
  static const double elevationHigh = 8.0;

  // Animation Durations
  static const Duration animationFast = Duration(milliseconds: 150);
  static const Duration animationNormal = Duration(milliseconds: 300);
  static const Duration animationSlow = Duration(milliseconds: 500);

  // Breakpoints (Responsive)
  static const double mobileBreakpoint = 600;
  static const double tabletBreakpoint = 900;
  static const double desktopBreakpoint = 1200;

  // Maximum Content Width
  static const double maxContentWidth = 1200;

  // Screen Padding
  static const EdgeInsets screenPadding = EdgeInsets.all(spacing24);
  static const EdgeInsets screenPaddingHorizontal = EdgeInsets.symmetric(
    horizontal: spacing24,
  );
  static const EdgeInsets screenPaddingVertical = EdgeInsets.symmetric(
    vertical: spacing24,
  );

  // App Bar
  static const double appBarHeight = 56.0;

  // Bottom Navigation Bar
  static const double bottomNavHeight = 70.0;

  // Image Aspect Ratios
  static const double productImageAspectRatio = 1.0; // Square
  static const double receiptImageAspectRatio = 0.7; // Portrait

  // Warranty Status Thresholds (in days)
  static const int warrantyCriticalThreshold = 30;
  static const int warrantyWarningThreshold = 90;

  // Error Messages
  static const String errorGeneric = 'Something went wrong. Please try again.';
}
