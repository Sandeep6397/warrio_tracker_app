import 'package:flutter/material.dart';
import '../utils/app_colors.dart';
import '../utils/constants.dart';

/// Warranty status based on days remaining
enum WarrantyStatus {
  active,
  expiring,
  critical,
  expired;

  /// Display name for the status
  String get displayName {
    switch (this) {
      case WarrantyStatus.active:
        return 'Active';
      case WarrantyStatus.expiring:
        return 'Expiring Soon';
      case WarrantyStatus.critical:
        return 'Critical';
      case WarrantyStatus.expired:
        return 'Expired';
    }
  }

  /// Color for the status
  Color get color {
    switch (this) {
      case WarrantyStatus.active:
        return AppColors.success;
      case WarrantyStatus.expiring:
        return AppColors.warning;
      case WarrantyStatus.critical:
        return AppColors.error;
      case WarrantyStatus.expired:
        return AppColors.textTertiary;
    }
  }

  /// Status color tuned for the current theme brightness.
  Color colorOf(BuildContext context) {
    if (Theme.of(context).brightness != Brightness.dark) return color;
    switch (this) {
      case WarrantyStatus.active:
        return AppColors.successDark;
      case WarrantyStatus.expiring:
        return AppColors.warningDark;
      case WarrantyStatus.critical:
        return AppColors.errorDark;
      case WarrantyStatus.expired:
        return AppColors.textSecondaryDark;
    }
  }

  /// Icon for the status
  IconData get icon {
    switch (this) {
      case WarrantyStatus.active:
        return Icons.check_circle;
      case WarrantyStatus.expiring:
        return Icons.warning_amber;
      case WarrantyStatus.critical:
        return Icons.error;
      case WarrantyStatus.expired:
        return Icons.event_busy_outlined;
    }
  }

  /// Calculate warranty status from days remaining
  static WarrantyStatus fromDaysRemaining(int daysRemaining) {
    if (daysRemaining <= 0) {
      return WarrantyStatus.expired;
    } else if (daysRemaining <= AppConstants.warrantyCriticalThreshold) {
      return WarrantyStatus.critical;
    } else if (daysRemaining <= AppConstants.warrantyWarningThreshold) {
      return WarrantyStatus.expiring;
    } else {
      return WarrantyStatus.active;
    }
  }

  /// Get status message with days remaining
  String getStatusMessage(int daysRemaining) {
    if (daysRemaining < 0) {
      final expiredDays = daysRemaining.abs();
      return 'Expired $expiredDays ${expiredDays == 1 ? 'day' : 'days'} ago';
    } else if (daysRemaining == 0) {
      return 'Expired today';
    } else if (daysRemaining == 1) {
      return 'Expires tomorrow';
    } else {
      return '$daysRemaining days remaining';
    }
  }
}
