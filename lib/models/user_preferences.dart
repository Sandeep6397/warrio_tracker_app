import 'backup_frequency.dart';
import '../utils/sentinel.dart';

/// User preferences model for app settings
class UserPreferences {
  final bool warrantyExpirationReminders;
  final bool criticalWarrantyAlerts;
  final bool weeklySummary;
  final int defaultWarrantyYears;
  final String dateFormat;
  final DateTime createdAt;
  final DateTime updatedAt;

  // Google Drive backup settings. The encryption passphrase itself is never
  // stored here - see PassphraseStorageService (flutter_secure_storage).
  final BackupFrequency driveBackupFrequency;
  final DateTime? driveLastBackupAt;

  /// When true, the recovery key has been removed from Drive escrow (see
  /// GoogleDriveBackupService.deleteEscrowedRecoveryKey) - restoring on a
  /// new device then requires the user to supply the key themselves.
  final bool driveRequireRecoveryKey;

  UserPreferences({
    this.warrantyExpirationReminders = true,
    this.criticalWarrantyAlerts = true,
    this.weeklySummary = false,
    this.defaultWarrantyYears = 1,
    this.dateFormat = 'MM/dd/yyyy',
    this.driveBackupFrequency = BackupFrequency.never,
    this.driveLastBackupAt,
    this.driveRequireRecoveryKey = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : createdAt = createdAt ?? DateTime.now(),
       updatedAt = updatedAt ?? DateTime.now();

  /// Convert to JSON
  Map<String, dynamic> toJson() {
    return {
      'warrantyExpirationReminders': warrantyExpirationReminders,
      'criticalWarrantyAlerts': criticalWarrantyAlerts,
      'weeklySummary': weeklySummary,
      'defaultWarrantyYears': defaultWarrantyYears,
      'dateFormat': dateFormat,
      'driveBackupFrequency': driveBackupFrequency.name,
      'driveLastBackupAt': driveLastBackupAt?.toIso8601String(),
      'driveRequireRecoveryKey': driveRequireRecoveryKey,
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  /// Create from JSON
  factory UserPreferences.fromJson(Map<String, dynamic> json) {
    return UserPreferences(
      warrantyExpirationReminders: json['warrantyExpirationReminders'] ?? true,
      criticalWarrantyAlerts: json['criticalWarrantyAlerts'] ?? true,
      weeklySummary: json['weeklySummary'] ?? false,
      defaultWarrantyYears: json['defaultWarrantyYears'] ?? 1,
      dateFormat: json['dateFormat'] ?? 'MM/dd/yyyy',
      driveBackupFrequency: _parseBackupFrequency(json),
      driveLastBackupAt: json['driveLastBackupAt'] != null
          ? DateTime.tryParse(json['driveLastBackupAt'] as String)
          : null,
      driveRequireRecoveryKey: json['driveRequireRecoveryKey'] ?? false,
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'])
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.parse(json['updatedAt'])
          : null,
    );
  }

  /// Reads the new `driveBackupFrequency` field, falling back to migrating
  /// the old `driveAutoBackupEnabled` boolean (daily if it was on) for
  /// preferences saved before this field existed.
  static BackupFrequency _parseBackupFrequency(Map<String, dynamic> json) {
    final stored = json['driveBackupFrequency'] as String?;
    if (stored != null) {
      return BackupFrequency.values.firstWhere(
        (f) => f.name == stored,
        orElse: () => BackupFrequency.never,
      );
    }
    final legacyEnabled = json['driveAutoBackupEnabled'] == true;
    return legacyEnabled ? BackupFrequency.daily : BackupFrequency.never;
  }

  /// Copy with modified fields
  UserPreferences copyWith({
    bool? warrantyExpirationReminders,
    bool? criticalWarrantyAlerts,
    bool? weeklySummary,
    int? defaultWarrantyYears,
    String? dateFormat,
    BackupFrequency? driveBackupFrequency,
    Object? driveLastBackupAt = unset,
    bool? driveRequireRecoveryKey,
  }) {
    return UserPreferences(
      warrantyExpirationReminders:
          warrantyExpirationReminders ?? this.warrantyExpirationReminders,
      criticalWarrantyAlerts:
          criticalWarrantyAlerts ?? this.criticalWarrantyAlerts,
      weeklySummary: weeklySummary ?? this.weeklySummary,
      defaultWarrantyYears: defaultWarrantyYears ?? this.defaultWarrantyYears,
      dateFormat: dateFormat ?? this.dateFormat,
      driveBackupFrequency: driveBackupFrequency ?? this.driveBackupFrequency,
      driveLastBackupAt: driveLastBackupAt == unset
          ? this.driveLastBackupAt
          : driveLastBackupAt as DateTime?,
      driveRequireRecoveryKey:
          driveRequireRecoveryKey ?? this.driveRequireRecoveryKey,
      createdAt: createdAt,
    );
  }
}
