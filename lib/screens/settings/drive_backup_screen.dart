import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/backup_frequency.dart';
import '../../models/drive_backup_info.dart';
import '../../models/user_preferences.dart';
import '../../services/backup_encryption_service.dart';
import '../../services/google_drive_auth_service.dart';
import '../../services/google_drive_backup_service.dart';
import '../../services/passphrase_storage_service.dart';
import '../../services/recovery_key_service.dart';
import '../../services/storage_manager.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_logger.dart';
import '../../utils/app_text_styles.dart';
import '../../utils/snackbar_utils.dart';
import '../../widgets/common/confirm_sheet.dart';
import '../../widgets/common/google_drive_logo.dart';

/// Theme-aware body text styles: [AppTextStyles.bodyMedium]/[bodySmall] are
/// hardcoded to light-mode colors, so they are nearly invisible on dark
/// surfaces. Use these instead of the raw styles anywhere this screen (and
/// its dialogs) renders text without already overriding the color.
TextStyle _themedBodyMedium(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return isDark ? AppTextStyles.bodyMediumDark : AppTextStyles.bodyMedium;
}

TextStyle _themedBodySmall(BuildContext context) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return isDark ? AppTextStyles.bodySmallDark : AppTextStyles.bodySmall;
}

/// Settings screen for connecting Google Drive and managing encrypted
/// backups. All encryption/decryption happens on-device before anything is
/// uploaded; Google never has access to the passphrase or the plaintext
/// data (see BackupEncryptionService).
class DriveBackupScreen extends StatefulWidget {
  const DriveBackupScreen({super.key});

  @override
  State<DriveBackupScreen> createState() => _DriveBackupScreenState();
}

class _DriveBackupScreenState extends State<DriveBackupScreen> {
  late final GoogleDriveAuthService _authService;
  late final GoogleDriveBackupService _backupService;
  final PassphraseStorageService _passphraseStorage =
      PassphraseStorageService();

  GoogleSignInAccount? _account;
  bool _isLoadingAccount = true;
  bool _isBusy = false;
  List<DriveBackupInfo>? _backups;

  /// Human-readable total size of all backups currently stored on Drive,
  /// or null while backups haven't loaded yet / there are none.
  String? get _totalBackupSizeLabel {
    final backups = _backups;
    if (backups == null || backups.isEmpty) return null;
    final totalBytes = backups.fold<int>(0, (sum, b) => sum + b.sizeBytes);
    return DriveBackupInfo(
      id: '',
      name: '',
      updatedTime: DateTime.now(),
      sizeBytes: totalBytes,
    ).displaySize;
  }

  DateTime? _lastBackupAt;
  DriveStorageInfo? _storageInfo;

  /// The "last backup" time to display. Prefers the time actually read
  /// from the backup file on Drive (fetched by [_refreshBackups]) over the
  /// locally cached [_lastBackupAt], since the latter can go stale when a
  /// backup is created by [AutoBackupService] in the background (e.g. the
  /// "after every change" mode) without this screen's knowledge.
  DateTime? get _effectiveLastBackupAt {
    final backups = _backups;
    if (backups != null && backups.isNotEmpty) {
      return backups
          .map((b) => b.updatedTime)
          .reduce((a, b) => a.isAfter(b) ? a : b);
    }
    return _lastBackupAt;
  }

  @override
  void initState() {
    super.initState();
    _authService = GoogleDriveAuthService();
    final storageManager = Provider.of<StorageManager>(context, listen: false);
    _backupService = GoogleDriveBackupService(
      authService: _authService,
      storageManager: storageManager,
    );
    _lastBackupAt = storageManager.loadPreferences().driveLastBackupAt;
    _restoreSession();
  }

  Future<void> _restoreSession() async {
    final account = await _authService.signInSilently();
    if (!mounted) return;
    setState(() {
      _account = account;
      _isLoadingAccount = false;
    });
    if (account != null) {
      if (account.photoUrl != null) {
        unawaited(_storageManager.saveGooglePhotoUrl(account.photoUrl));
      }
      unawaited(_refreshBackups());
      unawaited(_maybeRunAutoBackup());
      unawaited(_refreshStorageInfo());
    }
  }

  Future<void> _refreshStorageInfo() async {
    final info = await _backupService.getStorageInfo();
    if (!mounted) return;
    setState(() => _storageInfo = info);
  }

  StorageManager get _storageManager =>
      Provider.of<StorageManager>(context, listen: false);

  Future<void> _maybeRunAutoBackup() async {
    final prefs = _storageManager.loadPreferences();
    final threshold = prefs.driveBackupFrequency.stalenessThreshold;
    if (threshold == null) return; // never or afterEveryChange

    final last = prefs.driveLastBackupAt;
    final isStale = last == null || DateTime.now().difference(last) > threshold;
    if (!isStale) return;

    final passphrase = await _passphraseStorage.readPassphrase();
    if (passphrase == null) return; // Can't auto-backup without a passphrase.

    try {
      AppLogger.info('[DriveBackupScreen] Running opportunistic auto-backup');
      final result = await _backupService.backupNow(passphrase: passphrase);
      if (!mounted) return;
      setState(() => _lastBackupAt = DateTime.now());
      unawaited(_refreshBackups());
      AppLogger.info(
        '[DriveBackupScreen] Auto-backup completed: ${result.fileName}',
      );
    } catch (e) {
      // Silent by design - this is a background convenience, not a
      // user-initiated action. It will simply retry next time.
      AppLogger.warning('[DriveBackupScreen] Auto-backup skipped: $e');
    }
  }

  Future<void> _refreshBackups() async {
    try {
      final backups = await _backupService.listBackups();
      if (!mounted) return;
      setState(() => _backups = backups);
    } catch (e) {
      AppLogger.warning('[DriveBackupScreen] Could not list backups: $e');
    }
  }

  Future<void> _connect() async {
    setState(() => _isBusy = true);
    try {
      final account = await _authService.signIn();
      if (!mounted) return;
      if (StorageManager.accountIdFor(account.email) !=
          _storageManager.userId) {
        // Data on screen belongs to the app's signed-in account; backing it
        // up to a different Drive would leak it.
        await _authService.signOut();
        if (mounted) {
          SnackBarUtils.showError(
            context,
            'Please connect the same Google account you signed in with. '
            'To use ${account.email}, log out from Settings first.',
          );
        }
        return;
      }
      setState(() => _account = account);
      if (account.photoUrl != null) {
        unawaited(_storageManager.saveGooglePhotoUrl(account.photoUrl));
      }
      await _refreshBackups();
      await _maybeRunAutoBackup();
    } on SignInCancelledException {
      // User backed out - nothing to do.
    } catch (e) {
      if (mounted) SnackBarUtils.showError(context, e.toString());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  /// Shows the dialog asking the user to type/paste their recovery key -
  /// the fallback when there's no copy remembered on this device and none
  /// escrowed on Drive either (or the Drive lookup failed).
  Future<PassphraseEntryResult?> _promptPassphrase() {
    return showDialog<PassphraseEntryResult>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const PassphraseDialog(),
    );
  }

  Future<String?> _resolvePassphrase({required bool isSetup}) async {
    if (isSetup) {
      return _createBackupKey();
    }

    final cached = await _passphraseStorage.readPassphrase();
    if (cached != null && cached.isNotEmpty) return cached;

    // No local copy (e.g. a new device) - try the Drive-escrowed copy
    // before asking the user to type/paste anything.
    final escrowed = await _backupService.fetchEscrowedRecoveryKey();
    if (escrowed != null && escrowed.isNotEmpty) {
      await _passphraseStorage.savePassphrase(escrowed);
      return escrowed;
    }

    final result = await _promptPassphrase();
    if (result == null) return null; // User cancelled.

    if (result.remember) {
      await _passphraseStorage.savePassphrase(result.passphrase);
    } else {
      await _passphraseStorage.clear();
    }
    return result.passphrase;
  }

  /// Creates the key that encrypts backups, remembers it on this device and
  /// keeps a copy in the user's Drive backup folder so a new phone can
  /// restore without asking for it.
  Future<String> _createBackupKey() async {
    final key = RecoveryKeyService.generate();
    await _passphraseStorage.savePassphrase(key);
    unawaited(_backupService.escrowRecoveryKey(key));
    return key;
  }

  Future<void> _backupNow() async {
    if (_backups == null) {
      await _refreshBackups();
    }
    final isSetup = (_backups ?? const []).isEmpty;

    final passphrase = await _resolvePassphrase(isSetup: isSetup);
    if (passphrase == null) return;

    setState(() => _isBusy = true);
    try {
      final result = await _backupService.backupNow(passphrase: passphrase);
      if (!mounted) return;
      setState(() => _lastBackupAt = DateTime.now());
      await _refreshBackups();
      unawaited(_refreshStorageInfo());

      var message =
          'Backed up ${result.productCount} product(s) and '
          '${result.imageCount} image(s).';
      if (result.skippedMissingImages > 0) {
        message +=
            ' ${result.skippedMissingImages} image reference(s) were '
            'missing locally and skipped.';
      }
      if (mounted) SnackBarUtils.showSuccess(context, message);
    } on WeakPassphraseException catch (e) {
      if (mounted) SnackBarUtils.showError(context, e.message);
    } on NoConnectivityException catch (e) {
      if (mounted) SnackBarUtils.showError(context, e.toString());
    } on DriveReauthRequiredException {
      if (mounted) {
        SnackBarUtils.showWarning(
          context,
          'Your Google Drive session expired. Please reconnect.',
        );
        setState(() => _account = null);
      }
    } on DriveQuotaExceededException catch (e) {
      if (mounted) SnackBarUtils.showError(context, e.toString());
    } on BackupOperationInProgressException catch (e) {
      if (mounted) SnackBarUtils.showWarning(context, e.toString());
    } catch (e) {
      if (mounted) SnackBarUtils.showError(context, 'Backup failed: $e');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  /// Turns auto-backup off and permanently deletes every backup file this
  /// app has created on Drive. Does not touch local product data or
  /// disconnect the Google account - the user can start backing up again
  /// any time from this same screen.
  Future<void> _turnOffAndDeleteBackup() async {
    final confirmed = await showConfirmSheet(
      context,
      icon: Icons.cloud_off_outlined,
      title: 'Turn off and delete backup?',
      message:
          'This turns off automatic backup and permanently deletes every '
          'backup this app has stored on Google Drive. Your products on '
          'this device are not affected. This cannot be undone.',
      confirmLabel: 'Turn off & delete',
      destructive: true,
    );
    if (confirmed != true) return;

    setState(() => _isBusy = true);
    try {
      await _backupService.deleteAllBackups();
      await _backupService.deleteEscrowedRecoveryKey();
      await _storageManager.savePreferences(
        _storageManager.loadPreferences().copyWith(
          driveBackupFrequency: BackupFrequency.never,
          driveLastBackupAt: null,
          driveRequireRecoveryKey: false,
        ),
      );
      if (!mounted) return;
      setState(() => _lastBackupAt = null);
      await _refreshBackups();
      unawaited(_refreshStorageInfo());
      if (mounted) {
        SnackBarUtils.showSuccess(context, 'Backup turned off and deleted.');
      }
    } catch (e) {
      if (mounted) {
        SnackBarUtils.showError(context, 'Could not delete backups: $e');
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _restore(DriveBackupInfo backup) async {
    final choice = await showConfirmChoiceSheet(
      context,
      icon: Icons.cloud_download_outlined,
      title: 'Restore backup',
      message:
          'Restoring "${backup.name}" (${backup.displaySize}, '
          '${DateFormat('MMM d, y - h:mm a').format(backup.updatedTime.toLocal())}).\n\n'
          'Choose how to combine it with what\'s already on this device:',
      primaryLabel: 'Merge (skip duplicates)',
      secondaryLabel: 'Replace all',
    );
    if (choice == ConfirmChoice.cancel || !mounted) return;
    final replaceExisting = choice == ConfirmChoice.secondary;

    if (replaceExisting) {
      final doubleConfirmed = await showConfirmSheet(
        context,
        icon: Icons.warning_amber_rounded,
        title: 'Replace all local data?',
        message:
            'Everything currently on this device (products, warranties, '
            'notes and images) will be permanently deleted before the '
            'backup is restored. This cannot be undone.',
        confirmLabel: 'Replace',
        destructive: true,
      );
      if (!doubleConfirmed) return;
    }

    await _restoreWithPassphrase(backup, replaceExisting: replaceExisting);
  }

  Future<void> _restoreWithPassphrase(
    DriveBackupInfo backup, {
    required bool replaceExisting,
    String? forcedPassphrase,
  }) async {
    final passphrase =
        forcedPassphrase ?? await _resolvePassphrase(isSetup: false);
    if (passphrase == null) return;

    setState(() => _isBusy = true);
    try {
      final result = await _backupService.restoreBackup(
        backup: backup,
        passphrase: passphrase,
        replaceExisting: replaceExisting,
      );
      if (!mounted) return;

      final summary = StringBuffer(
        'Restored ${result.productsRestored} product(s)',
      );
      if (result.productsSkippedDuplicate > 0) {
        summary.write(
          ', skipped ${result.productsSkippedDuplicate} already '
          'on this device',
        );
      }
      if (result.productsFailed > 0) {
        summary.write(', ${result.productsFailed} failed');
      }
      summary.write('.');

      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Restore complete'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(summary.toString()),
                if (result.warnings.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Warnings:',
                    style: _themedBodyMedium(
                      context,
                    ).copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  ...result.warnings
                      .take(10)
                      .map(
                        (w) => Text('• $w', style: _themedBodySmall(context)),
                      ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } on WrongPassphraseOrCorruptedDataException catch (e) {
      if (!mounted) return;
      // Give the user another chance - a mistyped passphrase is by far the
      // most common cause, and we must not reveal which of the two
      // (wrong passphrase vs. corrupted file) actually happened.
      final retry = await showConfirmSheet(
        context,
        icon: Icons.lock_outline_rounded,
        title: 'Could not unlock backup',
        message:
            '${e.message}\n\nWould you like to try a different '
            'passphrase?',
        confirmLabel: 'Try again',
      );
      if (retry == true) {
        // Clear any bad cached passphrase so the prompt re-appears.
        await _passphraseStorage.clear();
        await _restoreWithPassphrase(backup, replaceExisting: replaceExisting);
      }
      return;
    } on InvalidBackupFormatException catch (e) {
      if (mounted) SnackBarUtils.showError(context, e.message);
    } on InvalidBackupArchiveException catch (e) {
      if (mounted) SnackBarUtils.showError(context, e.toString());
    } on NoConnectivityException catch (e) {
      if (mounted) SnackBarUtils.showError(context, e.toString());
    } on DriveReauthRequiredException {
      if (mounted) {
        SnackBarUtils.showWarning(
          context,
          'Your Google Drive session expired. Please reconnect.',
        );
        setState(() => _account = null);
      }
    } on BackupOperationInProgressException catch (e) {
      if (mounted) SnackBarUtils.showWarning(context, e.toString());
    } catch (e) {
      if (mounted) SnackBarUtils.showError(context, 'Restore failed: $e');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  /// Makes sure the backup key is stored on this device so automatic
  /// backups can run: uses the copy escrowed on Drive, creates one when there
  /// are no backups yet, or (for older backups) asks for it once.
  Future<bool> _ensureAutoBackupKey() async {
    if (await _passphraseStorage.hasSavedPassphrase()) return true;
    if (_isBusy) return false;
    setState(() => _isBusy = true);
    try {
      final escrowed = await _backupService.fetchEscrowedRecoveryKey();
      if (escrowed != null && escrowed.isNotEmpty) {
        await _passphraseStorage.savePassphrase(escrowed);
        return true;
      }
      if (_backups == null) await _refreshBackups();
      if (_backups != null && _backups!.isEmpty) {
        await _createBackupKey();
        return true;
      }
    } catch (e) {
      AppLogger.warning('[DriveBackupScreen] Backup key lookup failed: $e');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
    if (!mounted || _backups == null || _backups!.isEmpty) return false;
    final passphrase = await _resolvePassphrase(isSetup: false);
    return passphrase != null && await _passphraseStorage.hasSavedPassphrase();
  }

  Future<void> _setBackupFrequency(BackupFrequency frequency) async {
    final prefs = _storageManager.loadPreferences();
    if (prefs.driveBackupFrequency == frequency) return;
    await _storageManager.savePreferences(
      prefs.copyWith(driveBackupFrequency: frequency),
    );
    setState(() {});
    if (frequency != BackupFrequency.never) {
      final ready = await _ensureAutoBackupKey();
      if (!mounted) return;
      if (!ready) {
        SnackBarUtils.showWarning(
          context,
          'Auto-backup is on but needs your backup key on this device. '
          'Tap "Back up now" once to set it up.',
        );
        return;
      }
      if (frequency != BackupFrequency.afterEveryChange) {
        unawaited(_maybeRunAutoBackup());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final prefs = _storageManager.loadPreferences();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: _isLoadingAccount
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 40),
                      children: [
                        _buildAccountCard(),
                        if (_account != null) ...[
                          const SizedBox(height: 14),
                          _buildBackupStatusCard(prefs),
                          if (_storageInfo != null) ...[
                            const SizedBox(height: 14),
                            _buildStorageCard(_storageInfo!),
                          ],
                          const SizedBox(height: 14),
                          _buildActionsRow(),
                          _buildTurnOffAndDeleteButton(prefs),
                          const SizedBox(height: 14),
                          _buildAutomaticBackupOptions(prefs),
                        ],
                        const SizedBox(height: 14),
                        _buildSecurityNotice(),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Palette helpers -----------------------------------------------------

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  Color get _brand => _isDark ? AppColors.primaryOnDark : AppColors.primary;
  Color get _accent => _isDark ? AppColors.accentOnDark : AppColors.primary;
  Color get _emerald => _isDark ? AppColors.successDark : AppColors.success;
  Color get _rose => _isDark ? AppColors.errorDark : AppColors.error;
  Color get _amber => _isDark ? AppColors.warningDark : AppColors.warning;
  Color get _sub =>
      _isDark ? AppColors.textSecondaryDark : AppColors.textSecondary;
  Color get _muted => AppColors.textMuted;

  BoxDecoration _cardDecoration({double radius = 24}) {
    return BoxDecoration(
      color: Theme.of(context).cardColor,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: _isDark ? 0.15 : 0.03),
          blurRadius: 4,
          offset: const Offset(0, 1),
        ),
      ],
    );
  }

  Widget _card({required Widget child}) => Container(
    padding: const EdgeInsets.all(16),
    decoration: _cardDecoration(),
    child: child,
  );

  Widget _tag(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.15),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 9,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.3,
        color: color,
      ),
    ),
  );

  Widget _iconTile(IconData icon, Color fg, Color bg, {double size = 40}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(size * 0.36),
      ),
      child: Icon(icon, size: size * 0.48, color: fg),
    );
  }

  TextStyle get _cardTitle => TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w800,
    color: Theme.of(context).colorScheme.onSurface,
  );

  TextStyle get _caption => TextStyle(fontSize: 11, height: 1.4, color: _sub);

  // --- Sections ------------------------------------------------------------

  Widget _buildHeader() {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Back to Settings',
            child: Material(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.maybePop(context),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Icon(
                    Icons.arrow_back_ios_new_rounded,
                    size: 16,
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Google Drive Backup',
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: _emerald.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: _emerald.withValues(alpha: 0.3)),
            ),
            child: Text(
              'E2E Encrypted',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: _emerald,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountCard() {
    final scheme = Theme.of(context).colorScheme;
    final account = _account;
    final connected = account != null;

    // `GoogleSignInAccount.photoUrl` is frequently null - either because the
    // session was restored via a silent sign-in (Play Services only
    // reliably populates it right after an interactive consent screen), or
    // because the Google account simply has no uploaded photo (a default
    // lettered avatar doesn't get a URL at all). Mirror the same avatar
    // priority used on the Settings/Dashboard screens so this card doesn't
    // regress to a bare placeholder while a photo is available elsewhere in
    // the app: a locally-set custom profile photo, then the last Google
    // photo URL cached from an interactive sign-in (see `_connect` and
    // `StorageManager.saveGooglePhotoUrl`).
    final localPhotoPath = _storageManager.profilePhotoPath;
    final hasLocalPhoto =
        localPhotoPath != null && File(localPhotoPath).existsSync();
    final googlePhotoUrl = account?.photoUrl ?? _storageManager.googlePhotoUrl;
    final ImageProvider? avatarImage = hasLocalPhoto
        ? FileImage(File(localPhotoPath))
        : (googlePhotoUrl != null && googlePhotoUrl.isNotEmpty
              ? NetworkImage(googlePhotoUrl)
              : null);

    final placeholder = _iconTile(
      Icons.person_outline_rounded,
      _muted,
      scheme.surfaceContainerHigh,
      size: 44,
    );

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (connected && avatarImage != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Image(
                    image: avatarImage,
                    width: 44,
                    height: 44,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => placeholder,
                  ),
                )
              else
                placeholder,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'GOOGLE ACCOUNT',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                            color: _muted,
                          ),
                        ),
                        const SizedBox(width: 6),
                        connected
                            ? _tag('CONNECTED', _emerald)
                            : _tag('NOT CONNECTED', _amber),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      connected ? account.email : 'Google Drive',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _cardTitle,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      connected
                          ? 'Linked to your signed-in Google account'
                          : 'Connect your Google account to start backing up.',
                      style: _caption,
                    ),
                  ],
                ),
              ),
              if (!connected) ...[
                const SizedBox(width: 10),
                _brandButton(
                  label: 'Connect',
                  onTap: _isBusy ? null : _connect,
                ),
              ],
            ],
          ),
          if (!connected) ...[
            const SizedBox(height: 12),
            Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 14, color: _accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'You can only connect the same Google account you '
                    'signed in with.',
                    style: TextStyle(fontSize: 11, color: _muted),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _brandButton({required String label, VoidCallback? onTap}) {
    return Opacity(
      opacity: onTap == null ? 0.45 : 1,
      child: Material(
        color: _brand,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBackupStatusCard(UserPreferences prefs) {
    final scheme = Theme.of(context).colorScheme;
    final isOn = prefs.driveBackupFrequency != BackupFrequency.never;
    final last = _effectiveLastBackupAt;

    return _card(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Opacity(
              opacity: isOn ? 1 : 0.45,
              child: const GoogleDriveLogo(size: 22),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isOn ? 'Backup is on' : 'Backup is off',
                  style: _cardTitle,
                ),
                const SizedBox(height: 2),
                if (isOn)
                  Text.rich(
                    TextSpan(
                      text: 'Last backup: ',
                      children: [
                        TextSpan(
                          text: last != null
                              ? DateFormat(
                                  'MMM d, y - h:mm a',
                                ).format(last.toLocal())
                              : 'not yet run',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                      ],
                    ),
                    style: _caption,
                  )
                else
                  Text(
                    'Your products are only backed up when you tap '
                    '"Back up now"',
                    style: _caption,
                  ),
              ],
            ),
          ),
          if (_totalBackupSizeLabel != null) ...[
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  'SIZE ON DRIVE',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: _muted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _totalBackupSizeLabel!,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStorageCard(DriveStorageInfo info) {
    final scheme = Theme.of(context).colorScheme;
    const gb = 1024 * 1024 * 1024;
    final usedGb = info.usedBytes / gb;
    final limitGb = info.limitBytes / gb;
    final freeGb = info.freeBytes / gb;
    final percentUsed = (info.usedFraction * 100).round();

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Google storage', style: _cardTitle)),
              Text(
                '${usedGb.toStringAsFixed(1)} GB of '
                '${limitGb.toStringAsFixed(0)} GB used',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _sub,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: info.usedFraction,
              minHeight: 8,
              backgroundColor: scheme.surfaceContainerHigh,
              valueColor: AlwaysStoppedAnimation<Color>(
                percentUsed > 85 ? _amber : _brand,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '${freeGb.toStringAsFixed(1)} GB free ($percentUsed% used). '
            'Storage is shared across Google Drive, Gmail and Google Photos.',
            style: TextStyle(fontSize: 11, height: 1.4, color: _muted),
          ),
        ],
      ),
    );
  }

  Widget _buildActionsRow() {
    final scheme = Theme.of(context).colorScheme;
    final hasBackups = (_backups ?? const []).isNotEmpty;
    final restoreEnabled = !_isBusy && hasBackups;

    return Row(
      children: [
        Expanded(
          child: Opacity(
            opacity: _isBusy ? 0.6 : 1,
            child: Material(
              color: _brand,
              borderRadius: BorderRadius.circular(16),
              elevation: 0,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _isBusy ? null : _backupNow,
                child: SizedBox(
                  height: 50,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _isBusy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.cloud_upload_outlined,
                              size: 18,
                              color: Colors.white,
                            ),
                      const SizedBox(width: 8),
                      const Text(
                        'Back up now',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Opacity(
            opacity: restoreEnabled ? 1 : 0.45,
            child: Material(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: restoreEnabled ? () => _restore(_backups!.first) : null,
                child: Container(
                  height: 50,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.cloud_download_outlined,
                        size: 18,
                        color: _accent,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Restore from Drive',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTurnOffAndDeleteButton(UserPreferences prefs) {
    if (prefs.driveBackupFrequency == BackupFrequency.never &&
        (_backups == null || _backups!.isEmpty)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Opacity(
        opacity: _isBusy ? 0.45 : 1,
        child: Material(
          color: _rose.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: _isBusy ? null : _turnOffAndDeleteBackup,
            child: Container(
              height: 46,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _rose.withValues(alpha: 0.3)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.delete_outline_rounded, size: 18, color: _rose),
                  const SizedBox(width: 8),
                  Text(
                    'Turn off and delete backup',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _rose,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _frequencyDescription(BackupFrequency f) {
    switch (f) {
      case BackupFrequency.never:
        return 'Manual backups only';
      case BackupFrequency.afterEveryChange:
        return 'Uploads after adding or editing items';
      case BackupFrequency.daily:
        return 'Once per day when app is opened';
      case BackupFrequency.weekly:
        return 'Once every 7 days';
      case BackupFrequency.monthly:
        return 'Once every 30 days';
    }
  }

  Widget _buildAutomaticBackupOptions(UserPreferences prefs) {
    final scheme = Theme.of(context).colorScheme;
    final frequency = prefs.driveBackupFrequency;

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Automatic backup', style: _cardTitle),
          const SizedBox(height: 2),
          Text(
            'Backups only run while the app is open, not in the background.',
            style: _caption,
          ),
          const SizedBox(height: 12),
          for (final option in BackupFrequency.values) ...[
            if (option != BackupFrequency.values.first)
              const SizedBox(height: 6),
            Builder(
              builder: (context) {
                final selected = option == frequency;
                return Semantics(
                  inMutuallyExclusiveGroup: true,
                  checked: selected,
                  child: Opacity(
                    opacity: _isBusy ? 0.45 : 1,
                    child: Material(
                      color: selected
                          ? _accent.withValues(alpha: _isDark ? 0.16 : 0.08)
                          : scheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: _isBusy
                            ? null
                            : () => _setBackupFrequency(option),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: selected ? _brand : Colors.transparent,
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      option.label,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: selected
                                            ? _accent
                                            : scheme.onSurface,
                                      ),
                                    ),
                                    Text(
                                      _frequencyDescription(option),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: selected
                                            ? _accent.withValues(alpha: 0.85)
                                            : _muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: selected ? _brand : null,
                                  border: selected
                                      ? null
                                      : Border.all(
                                          color: _muted.withValues(alpha: 0.5),
                                        ),
                                ),
                                child: selected
                                    ? const Icon(
                                        Icons.check_rounded,
                                        size: 13,
                                        color: Colors.white,
                                      )
                                    : null,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSecurityNotice() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _iconTile(
            Icons.verified_user_outlined,
            _accent,
            _brand.withValues(alpha: 0.15),
            size: 36,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'End-to-end encrypted on your phone',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Backups are encrypted on this device before upload '
                  '(AES-256-GCM) and stored in a private app folder in your '
                  'Google Drive. Signing in with the same Google account on a '
                  'new phone restores them automatically.',
                  style: _caption,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PassphraseEntryResult {
  final String passphrase;
  final bool remember;
  const PassphraseEntryResult(this.passphrase, this.remember);
}

class PassphraseDialog extends StatefulWidget {
  const PassphraseDialog({super.key});

  @override
  State<PassphraseDialog> createState() => PassphraseDialogState();
}

class PassphraseDialogState extends State<PassphraseDialog> {
  final _passphraseController = TextEditingController();
  bool _remember = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _passphraseController.dispose();
    super.dispose();
  }

  void _submit() {
    final passphrase = _passphraseController.text;
    if (passphrase.isEmpty) {
      setState(() => _error = 'Enter your recovery key.');
      return;
    }
    Navigator.pop(context, PassphraseEntryResult(passphrase, _remember));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Enter your recovery key'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'We couldn\'t find your recovery key on this device or in '
                'your Google Drive. Paste it in to continue.',
                style: _themedBodySmall(context),
              ),
            ),
            TextField(
              controller: _passphraseController,
              obscureText: _obscure,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Recovery key',
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscure ? Icons.visibility : Icons.visibility_off,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
              onChanged: (_) => setState(() => _error = null),
              onSubmitted: (_) => _submit(),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _remember,
              onChanged: (v) => setState(() => _remember = v ?? false),
              title: const Text('Remember on this device'),
              subtitle: const Text(
                'Stored securely; still required again on other devices',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: AppColors.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(onPressed: _submit, child: const Text('Continue')),
      ],
    );
  }
}
