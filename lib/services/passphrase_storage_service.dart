import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../utils/app_logger.dart';

/// Optional, user-opt-in convenience cache for the Drive backup passphrase.
///
/// Stored in the platform secure keystore (Android Keystore / iOS Keychain)
/// via `flutter_secure_storage` - never in SharedPreferences, never
/// uploaded anywhere.
///
/// This is a *convenience*, not the source of truth: the passphrase itself
/// is what protects the backup, so:
/// - A fresh install / new device will never have this cached and must
///   always prompt the user for the passphrase to restore.
/// - Clearing app data / uninstalling wipes this cache (expected - it lives
///   in app-scoped secure storage, same lifecycle as everything else local).
/// - If the user disables "remember on this device" or disconnects Drive,
///   the cached value is wiped immediately.
class PassphraseStorageService {
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  static const String _legacyKey = 'drive_backup_passphrase';

  /// Storage partition of the active account, set by `StorageManager`.
  /// Each account remembers its own passphrase.
  static String? scope;

  static String get _key => scope == null ? _legacyKey : '${_legacyKey}_$scope';

  /// Moves a passphrase remembered before per-account storage into
  /// [targetScope].
  static Future<void> migrateLegacyTo(String targetScope) async {
    try {
      final legacy = await _storage.read(key: _legacyKey);
      if (legacy == null) return;
      final targetKey = '${_legacyKey}_$targetScope';
      if (await _storage.read(key: targetKey) == null) {
        await _storage.write(key: targetKey, value: legacy);
      }
      await _storage.delete(key: _legacyKey);
    } catch (e) {
      AppLogger.warning('[PassphraseStorage] Legacy migration failed: $e');
    }
  }

  Future<void> savePassphrase(String passphrase) async {
    try {
      await _storage.write(key: _key, value: passphrase);
    } catch (e, stackTrace) {
      // Secure storage can fail on rooted/corrupted devices or keystore
      // resets. Treat as "could not remember it" rather than crash the
      // backup flow - the passphrase prompt will just show up again later.
      AppLogger.error(
        '[PassphraseStorage] Failed to save passphrase',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  Future<String?> readPassphrase() async {
    try {
      return await _storage.read(key: _key);
    } catch (e, stackTrace) {
      AppLogger.error(
        '[PassphraseStorage] Failed to read passphrase',
        error: e,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  Future<void> clear() async {
    try {
      await _storage.delete(key: _key);
    } catch (e, stackTrace) {
      AppLogger.error(
        '[PassphraseStorage] Failed to clear passphrase',
        error: e,
        stackTrace: stackTrace,
      );
    }
  }

  Future<bool> hasSavedPassphrase() async {
    final value = await readPassphrase();
    return value != null && value.isNotEmpty;
  }
}
