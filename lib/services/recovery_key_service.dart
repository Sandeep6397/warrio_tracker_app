import 'dart:math';

/// Generates and formats the high-entropy "recovery key" that protects a
/// Drive backup.
///
/// Functionally this is just the encryption passphrase handed to
/// [BackupEncryptionService] - but instead of asking the user to invent
/// and remember one, the app generates a strong random key for them and
/// shows it once to save, the same pattern used by Google/WhatsApp-style
/// backup recovery codes.
class RecoveryKeyService {
  static const int _keyBytes = 32; // 256-bit key -> 64 hex chars.
  static const int _groupSize = 4;

  /// Generates a new recovery key as a space-grouped uppercase hex string,
  /// e.g. "7D61 5AD4 0D05 E03A ...".
  static String generate() {
    final random = Random.secure();
    final bytes = List<int>.generate(_keyBytes, (_) => random.nextInt(256));
    final hex = bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
    return _group(hex);
  }

  static String _group(String hex) {
    final buffer = StringBuffer();
    for (var i = 0; i < hex.length; i += _groupSize) {
      if (i > 0) buffer.write(' ');
      buffer.write(hex.substring(i, min(i + _groupSize, hex.length)));
    }
    return buffer.toString();
  }
}
