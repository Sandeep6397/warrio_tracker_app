import 'warranty_status.dart';
import '../utils/sentinel.dart';

/// Warranty information for a product
class Warranty {
  final String id;
  final String productId;
  final String type; // standard, extended, accidental
  final DateTime startDate;
  final DateTime endDate;
  final String? provider;
  final String? receiptImageUrl;
  final String? notes;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  Warranty({
    required this.id,
    required this.productId,
    required this.type,
    required this.startDate,
    required this.endDate,
    this.provider,
    this.receiptImageUrl,
    this.notes,
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Calculate days remaining until expiry
  int get daysRemaining {
    final now = DateTime.now();
    // Normalize both dates to midnight for accurate day comparison
    final today = DateTime(now.year, now.month, now.day);
    final expiryDate = DateTime(endDate.year, endDate.month, endDate.day);
    final difference = expiryDate.difference(today);
    return difference.inDays;
  }

  /// Get time remaining with appropriate unit (days, hours, or minutes)
  /// Returns a map with 'value' and 'unit' keys
  Map<String, dynamic> get timeRemaining {
    final now = DateTime.now();

    // Normalize to midnight for accurate calendar-day count
    final today = DateTime(now.year, now.month, now.day);
    final expiryDay = DateTime(endDate.year, endDate.month, endDate.day);
    final daysDiff = expiryDay.difference(today).inDays;

    if (daysDiff > 0) {
      return {'value': daysDiff, 'unit': 'days'};
    }

    // Within the same calendar day — use exact time for hours/minutes
    final difference = endDate.difference(now);
    if (difference.inHours > 0) {
      return {'value': difference.inHours, 'unit': 'hours'};
    } else if (difference.inMinutes >= 0) {
      return {'value': difference.inMinutes, 'unit': 'minutes'};
    } else {
      // Already expired
      return {'value': 0, 'unit': 'expired'};
    }
  }

  /// Get formatted time remaining string (e.g., "5 hours left", "30 minutes left")
  String get timeRemainingText {
    final timeInfo = timeRemaining;
    final value = timeInfo['value'] as int;
    final unit = timeInfo['unit'] as String;

    // Use abbreviated forms for better space efficiency
    String abbreviatedUnit = unit;
    if (unit == 'hours') {
      abbreviatedUnit = 'hrs';
    } else if (unit == 'minutes') {
      abbreviatedUnit = 'min';
    }

    return '$value $abbreviatedUnit left';
  }

  /// Get warranty status based on days remaining
  WarrantyStatus get status {
    return WarrantyStatus.fromDaysRemaining(daysRemaining);
  }

  /// Check if warranty is expired (includes expiration date itself)
  bool get isExpired => daysRemaining <= 0;

  /// Check if warranty is expiring soon (within 90 days but not yet expired)
  bool get isExpiringSoon => daysRemaining > 0 && daysRemaining <= 90;

  /// Check if warranty is critical (within 30 days but not yet expired)
  bool get isCritical => daysRemaining > 0 && daysRemaining <= 30;

  /// Duration of warranty in days
  int get durationDays {
    return endDate.difference(startDate).inDays;
  }

  /// Create Warranty from JSON map
  factory Warranty.fromJson(Map<String, dynamic> json) {
    return Warranty(
      id: json['id'] ?? '',
      productId: json['productId'] ?? '',
      type: json['type'] ?? 'standard',
      startDate: _parseDate(json['startDate']),
      endDate: _parseDate(json['endDate']),
      provider: json['provider'],
      receiptImageUrl: json['receiptImageUrl'],
      notes: json['notes'],
      isActive: json['isActive'] ?? true,
      createdAt: _parseDate(json['createdAt']),
      updatedAt: _parseDate(json['updatedAt']),
    );
  }

  /// Parse date from an ISO string or DateTime
  static DateTime _parseDate(dynamic value) {
    if (value is String) {
      return DateTime.parse(value);
    } else if (value is DateTime) {
      return value;
    }
    throw ArgumentError('Invalid date format: $value');
  }

  /// Convert to JSON (dates stored as ISO strings)
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'productId': productId,
      'type': type,
      'startDate': startDate.toIso8601String(),
      'endDate': endDate.toIso8601String(),
      'provider': provider,
      'receiptImageUrl': receiptImageUrl,
      'notes': notes,
      'isActive': isActive,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  /// Create a copy with updated fields
  Warranty copyWith({
    String? id,
    String? productId,
    String? type,
    DateTime? startDate,
    DateTime? endDate,
    Object? provider = unset, // Use Object to support explicit null
    Object? receiptImageUrl = unset, // Use Object to support explicit null
    Object? notes = unset, // Use Object to support explicit null
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Warranty(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      type: type ?? this.type,
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      provider: provider is Unset ? this.provider : provider as String?,
      receiptImageUrl: receiptImageUrl is Unset
          ? this.receiptImageUrl
          : receiptImageUrl as String?,
      notes: notes is Unset ? this.notes : notes as String?,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
