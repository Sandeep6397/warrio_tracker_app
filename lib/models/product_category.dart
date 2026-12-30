import 'package:flutter/material.dart';
import '../utils/app_colors.dart';

/// Product categories for organizing warranties
enum ProductCategory {
  electronics,
  appliances,
  furniture,
  automotive,
  homeGarden,
  fashion,
  sports,
  other;

  /// Display name for the category
  String get displayName {
    switch (this) {
      case ProductCategory.electronics:
        return 'Electronics';
      case ProductCategory.appliances:
        return 'Appliances';
      case ProductCategory.furniture:
        return 'Furniture';
      case ProductCategory.automotive:
        return 'Automotive';
      case ProductCategory.homeGarden:
        return 'Home & Garden';
      case ProductCategory.fashion:
        return 'Fashion';
      case ProductCategory.sports:
        return 'Sports';
      case ProductCategory.other:
        return 'Other';
    }
  }

  /// Icon for the category
  IconData get icon {
    switch (this) {
      case ProductCategory.electronics:
        return Icons.phone_android;
      case ProductCategory.appliances:
        return Icons.kitchen;
      case ProductCategory.furniture:
        return Icons.chair;
      case ProductCategory.automotive:
        return Icons.directions_car;
      case ProductCategory.homeGarden:
        return Icons.grass;
      case ProductCategory.fashion:
        return Icons.checkroom;
      case ProductCategory.sports:
        return Icons.sports_soccer;
      case ProductCategory.other:
        return Icons.category;
    }
  }

  /// Color for the category
  Color get color {
    switch (this) {
      case ProductCategory.electronics:
        return AppColors.primary;
      case ProductCategory.appliances:
        return AppColors.secondary;
      case ProductCategory.furniture:
        return AppColors.accent;
      case ProductCategory.automotive:
        return AppColors.error;
      case ProductCategory.homeGarden:
        return AppColors.success;
      case ProductCategory.fashion:
        return AppColors.warning;
      case ProductCategory.sports:
        return const Color(0xFF3B82F6); // Blue
      case ProductCategory.other:
        return AppColors.textSecondary;
    }
  }

  /// Convert from string for storage
  static ProductCategory fromString(String value) {
    return ProductCategory.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ProductCategory.other,
    );
  }

  /// Convert to string for storage
  String toJson() => name;
}
