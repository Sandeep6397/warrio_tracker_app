import 'dart:async';

import 'package:flutter/widgets.dart';

import '../models/backup_frequency.dart';
import '../models/product_model.dart';
import '../utils/app_logger.dart';
import 'google_drive_auth_service.dart';
import 'google_drive_backup_service.dart';
import 'passphrase_storage_service.dart';
import 'product_service_v2.dart';
import 'storage_manager.dart';

/// Watches the product data stream and opportunistically creates an
/// encrypted Google Drive backup when the user has chosen the "After every
/// change" automatic backup frequency.
///
/// This is a best-effort background convenience, not a guaranteed
/// scheduler: there's no OS-level background task here, so it only runs
/// while the app process is alive. Daily/weekly/monthly staleness checks
/// are handled separately, opportunistically, when the Drive Backup screen
/// opens (see [DriveBackupScreen]). Failures here are only ever logged -
/// the user can always back up manually.
///
/// Edits are debounced for a few seconds so rapid successive changes (e.g.
/// filling out a form) coalesce into one backup. If the app is backgrounded
/// while a debounced backup is still pending, that timer may never fire -
/// Android is free to kill the process at any point once it's not in the
/// foreground, and on relaunch the pending change is indistinguishable from
/// the stream's normal initial-snapshot replay (which is intentionally
/// skipped). To avoid silently losing that backup, this service also
/// watches app lifecycle changes and flushes any pending debounce
/// immediately when the app is about to go to the background.
class AutoBackupService with WidgetsBindingObserver {
  final StorageManager _storageManager;
  final ProductServiceV2 _productService;
  final GoogleDriveAuthService _authService = GoogleDriveAuthService();
  final PassphraseStorageService _passphraseStorage =
      PassphraseStorageService();
  late final GoogleDriveBackupService _backupService;

  StreamSubscription<List<Product>>? _subscription;
  Timer? _debounce;
  bool _isBackingUp = false;
  bool _started = false;

  AutoBackupService({
    required StorageManager storageManager,
    required ProductServiceV2 productService,
  }) : _storageManager = storageManager,
       _productService = productService {
    _backupService = GoogleDriveBackupService(
      authService: _authService,
      storageManager: _storageManager,
    );
  }

  /// Begins watching for product changes. Safe to call more than once;
  /// only the first call subscribes.
  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);

    var isFirstEmission = true;
    _subscription = _productService.getProducts().listen((_) {
      // The products stream always replays the current snapshot to new
      // subscribers first; that's not a "change" worth backing up.
      if (isFirstEmission) {
        isFirstEmission = false;
        return;
      }
      _onProductsChanged();
    });
  }

  /// Flushes a pending debounced backup immediately instead of waiting out
  /// the rest of the debounce window, which may never elapse once the app
  /// leaves the foreground (the OS can kill the process at any time).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.paused &&
        state != AppLifecycleState.detached) {
      return;
    }
    if (_debounce == null || !_debounce!.isActive) return;
    _debounce!.cancel();
    unawaited(_runBackup());
  }

  void _onProductsChanged() {
    final prefs = _storageManager.loadPreferences();
    if (prefs.driveBackupFrequency != BackupFrequency.afterEveryChange) {
      return;
    }

    // Coalesce rapid successive edits (e.g. filling out a new product
    // form) into a single backup instead of one per keystroke/save.
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 5), _runBackup);
  }

  Future<void> _runBackup() async {
    if (_isBackingUp) return;
    _isBackingUp = true;
    try {
      final account = await _authService.signInSilently();
      if (account == null) return;
      // Never upload one account's data into another account's Drive.
      if (StorageManager.accountIdFor(account.email) !=
          _storageManager.userId) {
        return;
      }

      final passphrase = await _passphraseStorage.readPassphrase();
      if (passphrase == null) return; // Can't auto-backup without one saved.

      AppLogger.info('[AutoBackupService] Running after-change auto-backup');
      await _backupService.backupNow(passphrase: passphrase);
      final prefs = _storageManager.loadPreferences();
      await _storageManager.savePreferences(
        prefs.copyWith(driveLastBackupAt: DateTime.now()),
      );
    } catch (e) {
      AppLogger.warning(
        '[AutoBackupService] After-change auto-backup skipped: $e',
      );
    } finally {
      _isBackingUp = false;
    }
  }

  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _debounce?.cancel();
    unawaited(_subscription?.cancel());
  }
}
