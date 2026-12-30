/// Metadata for a single encrypted backup file listed on Google Drive.
///
/// Mirrors a (small) subset of a `drive.File` resource so the rest of the
/// app never has to depend on `googleapis` types directly.
class DriveBackupInfo {
  final String id;
  final String name;

  /// When this backup's content was last written on Drive. The backup
  /// file is updated in place on every backup rather than recreated, so
  /// this reflects Drive's `modifiedTime`, not the file's original
  /// creation time.
  final DateTime updatedTime;
  final int sizeBytes;

  const DriveBackupInfo({
    required this.id,
    required this.name,
    required this.updatedTime,
    required this.sizeBytes,
  });

  String get displaySize {
    if (sizeBytes < 1024) return '$sizeBytes B';
    if (sizeBytes < 1024 * 1024) {
      return '${(sizeBytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}
