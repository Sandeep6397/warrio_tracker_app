/// How often the app should opportunistically create an encrypted Google
/// Drive backup on the user's behalf.
///
/// Backups are never scheduled in the background (there's no OS-level
/// scheduler here) - they're checked for staleness whenever the app is
/// opened / the Drive Backup screen loads, and for [afterEveryChange],
/// opportunistically a few seconds after any product data changes while
/// the app is running.
enum BackupFrequency {
  never,
  afterEveryChange,
  daily,
  weekly,
  monthly;

  String get label {
    switch (this) {
      case BackupFrequency.never:
        return 'Never';
      case BackupFrequency.afterEveryChange:
        return 'After every change';
      case BackupFrequency.daily:
        return 'Daily';
      case BackupFrequency.weekly:
        return 'Weekly';
      case BackupFrequency.monthly:
        return 'Monthly';
    }
  }

  /// How stale the last backup must be before a daily/weekly/monthly
  /// backup is due. `null` for [never] and [afterEveryChange], which don't
  /// use a staleness window.
  Duration? get stalenessThreshold {
    switch (this) {
      case BackupFrequency.daily:
        return const Duration(hours: 24);
      case BackupFrequency.weekly:
        return const Duration(days: 7);
      case BackupFrequency.monthly:
        return const Duration(days: 30);
      case BackupFrequency.never:
      case BackupFrequency.afterEveryChange:
        return null;
    }
  }
}
