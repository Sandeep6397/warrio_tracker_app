import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:path/path.dart' as p;

import '../models/drive_backup_info.dart';
import '../models/product_model.dart';
import '../models/warranty_model.dart';
import '../utils/warranty_types.dart';
import '../utils/app_logger.dart';
import 'backup_encryption_service.dart';
import 'google_drive_auth_service.dart';
import 'local_image_service.dart';
import 'storage_manager.dart';

/// No usable network connection was available for a Drive operation.
class NoConnectivityException implements Exception {
  const NoConnectivityException();
  @override
  String toString() =>
      'No internet connection. Please check your connection and try again.';
}

/// A backup or restore is already running; refuse to start a second one
/// concurrently (would race on the same Drive folder / local data).
class BackupOperationInProgressException implements Exception {
  final String operation;
  const BackupOperationInProgressException(this.operation);
  @override
  String toString() => 'A $operation is already in progress.';
}

/// The signed-in Google account's Drive storage is full.
class DriveQuotaExceededException implements Exception {
  const DriveQuotaExceededException();
  @override
  String toString() =>
      'Your Google Drive is full. Free up space and try again.';
}

/// The access token could not be refreshed (revoked, or the user removed
/// the app's access from their Google account). Caller should prompt the
/// user to sign in again.
class DriveReauthRequiredException implements Exception {
  const DriveReauthRequiredException();
  @override
  String toString() =>
      'Your Google Drive session expired. Please sign in '
      'again to continue.';
}

/// The connected Google Cloud project hasn't enabled the Drive API yet
/// (or enabled it in the last few minutes, before propagation finished).
/// This is a one-time developer/project setup issue, not something the
/// end user can fix from within the app - see GOOGLE_DRIVE_BACKUP_SETUP.md.
class DriveApiNotEnabledException implements Exception {
  const DriveApiNotEnabledException();
  @override
  String toString() =>
      'Google Drive API is not enabled for this app\'s Google Cloud '
      'project. Enable the Drive API in Google Cloud Console, wait a '
      'couple of minutes, then try again.';
}

/// Generic catch-all for Drive API failures that don't fall into a more
/// specific category above (rate limiting, transient 5xx, malformed
/// response, etc.).
class DriveOperationFailedException implements Exception {
  final String message;
  const DriveOperationFailedException(this.message);
  @override
  String toString() => message;
}

/// The downloaded+decrypted bytes didn't contain a valid backup archive
/// (missing manifest, unreadable zip, etc.) - distinct from
/// [WrongPassphraseOrCorruptedDataException], which is raised earlier, at
/// the decryption step itself.
class InvalidBackupArchiveException implements Exception {
  final String message;
  const InvalidBackupArchiveException(this.message);
  @override
  String toString() => message;
}

class BackupResult {
  final String fileId;
  final String fileName;
  final int sizeBytes;
  final int productCount;
  final int imageCount;
  final int skippedMissingImages;

  const BackupResult({
    required this.fileId,
    required this.fileName,
    required this.sizeBytes,
    required this.productCount,
    required this.imageCount,
    required this.skippedMissingImages,
  });
}

class RestoreResult {
  final int productsRestored;
  final int productsSkippedDuplicate;
  final int productsFailed;
  final int imagesRestored;
  final List<String> warnings;

  const RestoreResult({
    required this.productsRestored,
    required this.productsSkippedDuplicate,
    required this.productsFailed,
    required this.imagesRestored,
    required this.warnings,
  });
}

/// The signed-in Google account's overall storage usage, shared across
/// Drive, Gmail and Photos (not specific to this app's backups).
class DriveStorageInfo {
  final int usedBytes;
  final int limitBytes;

  const DriveStorageInfo({required this.usedBytes, required this.limitBytes});

  int get freeBytes => (limitBytes - usedBytes).clamp(0, limitBytes);

  double get usedFraction =>
      limitBytes == 0 ? 0 : (usedBytes / limitBytes).clamp(0, 1);
}

/// Orchestrates encrypted Warrio Tracker backups on Google Drive.
///
/// Pipeline for backup:
///   products+notes+warranties (as JSON) + referenced images
///     -> zip (archive)
///     -> AES-256-GCM encrypt, key derived from the user's passphrase
///        (BackupEncryptionService)
///     -> upload to a dedicated "Warrio Tracker Backups" folder in the
///        user's Drive (drive.file scope: the app can only see files it
///        created)
///
/// Restore reverses the pipeline. Nothing is ever written to disk
/// unencrypted outside of this device's own app-private storage.
class GoogleDriveBackupService {
  static const String _backupFolderName = 'Warrio Tracker Backups';
  static const String _backupMimeType = 'application/octet-stream';
  static const String _manifestEntryName = 'manifest.json';
  static const String _imagesEntryPrefix = 'images/';
  static const String _profileEntryPrefix = 'profile/';
  static const int _manifestFormatVersion = 2;
  static const String _recoveryKeyFileName = '.recovery_key';

  /// Every backup is written to this single, fixed file name: a new
  /// backup updates this file's content in place rather than creating a
  /// new file, so Drive never accumulates multiple near-duplicate
  /// backups.
  static const String _backupFileName = 'warrio_backup.wtbk';

  final GoogleDriveAuthService _authService;
  final StorageManager _storageManager;
  final BackupEncryptionService _encryptionService;
  final Connectivity _connectivity;

  bool _isBackingUp = false;
  bool _isRestoring = false;
  String? _cachedFolderId;

  GoogleDriveBackupService({
    required GoogleDriveAuthService authService,
    required StorageManager storageManager,
    BackupEncryptionService? encryptionService,
    Connectivity? connectivity,
  }) : _authService = authService,
       _storageManager = storageManager,
       _encryptionService = encryptionService ?? BackupEncryptionService(),
       _connectivity = connectivity ?? Connectivity();

  LocalImageService get _imageService => _storageManager.imageService;

  Future<void> _requireConnectivity() async {
    final results = await _connectivity.checkConnectivity();
    if (results.isEmpty || results.every((r) => r == ConnectivityResult.none)) {
      throw const NoConnectivityException();
    }
  }

  Future<drive.DriveApi> _driveApi() async {
    try {
      final client = await _authService.getAuthenticatedClient();
      return drive.DriveApi(client);
    } on NotSignedInException {
      throw const DriveReauthRequiredException();
    }
  }

  /// Wraps a Drive API call, translating low-level errors into the
  /// exceptions this service's callers are expected to handle.
  Future<T> _runDriveCall<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on drive.DetailedApiRequestError catch (e) {
      AppLogger.error('[DriveBackup] Drive API error', error: e);
      if (e.status == 401) {
        throw const DriveReauthRequiredException();
      }
      if (e.status == 403 &&
          (e.message?.toLowerCase().contains('quota') ?? false)) {
        throw const DriveQuotaExceededException();
      }
      if (e.status == 403 &&
          ((e.message?.toLowerCase().contains('has not been used') ?? false) ||
              (e.message?.toLowerCase().contains('it is disabled') ?? false))) {
        throw const DriveApiNotEnabledException();
      }
      throw DriveOperationFailedException(
        e.message ?? 'Google Drive request failed (HTTP ${e.status}).',
      );
    } on SocketException {
      throw const NoConnectivityException();
    } on TimeoutException {
      throw const DriveOperationFailedException(
        'Google Drive request timed out. Please try again.',
      );
    } on NoConnectivityException {
      rethrow;
    } on DriveReauthRequiredException {
      rethrow;
    } on DriveQuotaExceededException {
      rethrow;
    } catch (e, stackTrace) {
      AppLogger.error(
        '[DriveBackup] Unexpected Drive error',
        error: e,
        stackTrace: stackTrace,
      );
      throw DriveOperationFailedException('Google Drive request failed: $e');
    }
  }

  Future<String> _ensureBackupFolder(drive.DriveApi api) async {
    if (_cachedFolderId != null) return _cachedFolderId!;

    return _runDriveCall(() async {
      final existing = await api.files.list(
        q:
            "mimeType = 'application/vnd.google-apps.folder' "
            "and name = '$_backupFolderName' and trashed = false",
        spaces: 'drive',
        $fields: 'files(id, name)',
      );

      if (existing.files != null && existing.files!.isNotEmpty) {
        _cachedFolderId = existing.files!.first.id;
        return _cachedFolderId!;
      }

      final folder = drive.File()
        ..name = _backupFolderName
        ..mimeType = 'application/vnd.google-apps.folder';
      final created = await api.files.create(folder);
      _cachedFolderId = created.id;
      AppLogger.info(
        '[DriveBackup] Created Drive backup folder: $_cachedFolderId',
      );
      return _cachedFolderId!;
    });
  }

  /// Lists every non-recovery-key file in the backup folder, newest first.
  /// Normally there is at most one (the single rolling backup file), but
  /// older versions of this app kept a rolling history of up to 5
  /// timestamped backups - any leftovers from that are surfaced here so
  /// they can be cleaned up and Drive converges on a single file.
  Future<List<drive.File>> _listRawBackupFiles(
    drive.DriveApi api,
    String folderId,
  ) async {
    final result = await api.files.list(
      q:
          "'$folderId' in parents and trashed = false "
          "and name != '$_recoveryKeyFileName'",
      spaces: 'drive',
      orderBy: 'modifiedTime desc',
      $fields: 'files(id, name, modifiedTime)',
    );
    return result.files ?? const [];
  }

  /// Uploads a backup into the backup folder, updating the existing
  /// backup file's content in place rather than creating a new one each
  /// time - so Drive never accumulates multiple near-duplicate backups.
  /// Also self-heals if the folder was deleted directly from Drive after
  /// this service instance already cached its id in memory: on a "parent
  /// not found" style failure, the cache is dropped, the folder is
  /// recreated, and the upload is retried exactly once.
  Future<drive.File> _uploadWithFolderRecovery(
    drive.DriveApi api,
    List<int> bytes,
  ) async {
    Future<drive.File> upload(String folderId) {
      return _runDriveCall(() async {
        final media = drive.Media(
          Stream.value(bytes),
          bytes.length,
          contentType: _backupMimeType,
        );

        final existingFiles = await _listRawBackupFiles(api, folderId);
        if (existingFiles.isNotEmpty) {
          // Update the most recent file's content in place. Any other
          // files are leftovers from the old multi-backup history
          // behavior (or a previous failed cleanup) - remove them so only
          // a single backup remains.
          final target = existingFiles.first;
          for (final stale in existingFiles.skip(1)) {
            try {
              await api.files.delete(stale.id!);
              AppLogger.info('[DriveBackup] Removed old backup ${stale.name}');
            } catch (e) {
              AppLogger.warning(
                '[DriveBackup] Failed to remove old backup ${stale.name}: $e',
              );
            }
          }
          final metadata = drive.File()..name = _backupFileName;
          return api.files.update(metadata, target.id!, uploadMedia: media);
        }

        final metadata = drive.File()
          ..name = _backupFileName
          ..parents = [folderId];
        return api.files.create(metadata, uploadMedia: media);
      });
    }

    final folderId = await _ensureBackupFolder(api);
    try {
      return await upload(folderId);
    } on DriveOperationFailedException catch (e) {
      final looksLikeMissingParent =
          e.message.toLowerCase().contains('not found') ||
          e.message.toLowerCase().contains('parents');
      if (!looksLikeMissingParent) rethrow;

      AppLogger.warning(
        '[DriveBackup] Backup folder appears to have been deleted from '
        'Drive; recreating it and retrying the upload once.',
      );
      _cachedFolderId = null;
      final freshFolderId = await _ensureBackupFolder(api);
      return upload(freshFolderId);
    }
  }

  // ---------------------------------------------------------------------
  // Backup
  // ---------------------------------------------------------------------

  /// Builds an encrypted backup archive and uploads it to Drive.
  ///
  /// Throws [BackupOperationInProgressException] if a backup/restore is
  /// already running, [NoConnectivityException] if offline,
  /// [WeakPassphraseException] if the passphrase is too short, and
  /// [DriveReauthRequiredException]/[DriveQuotaExceededException]/
  /// [DriveOperationFailedException] for Drive-side failures.
  Future<BackupResult> backupNow({required String passphrase}) async {
    if (_isBackingUp) {
      throw const BackupOperationInProgressException('backup');
    }
    if (_isRestoring) {
      throw const BackupOperationInProgressException('restore');
    }
    _isBackingUp = true;

    try {
      await _requireConnectivity();

      // Validate the passphrase up front so we fail fast before doing any
      // expensive work (reading files, zipping, Drive calls).
      BackupEncryptionService.validatePassphraseOrThrow(passphrase);

      final userId = _storageManager.userId;
      final products = await _storageManager.productRepo
          .getProducts(userId)
          .first;

      final archive = Archive();
      var imageCount = 0;
      var skippedMissingImages = 0;
      final addedBasenames = <String>{};

      Future<void> addImageIfExists(String? imagePath) async {
        if (imagePath == null || imagePath.isEmpty) return;
        final basename = p.basename(imagePath);
        if (addedBasenames.contains(basename)) return;

        final file = File(imagePath);
        if (!await file.exists()) {
          // The product/warranty references an image that no longer exists
          // on disk (e.g. manually cleared cache). Don't fail the whole
          // backup for this - just skip it and let restore leave that
          // field blank.
          AppLogger.warning(
            '[DriveBackup] Referenced image missing on disk, skipping: '
            '$imagePath',
          );
          skippedMissingImages++;
          return;
        }

        final bytes = await file.readAsBytes();
        archive.addFile(
          ArchiveFile('$_imagesEntryPrefix$basename', bytes.length, bytes),
        );
        addedBasenames.add(basename);
        imageCount++;
      }

      for (final product in products) {
        await addImageIfExists(product.productImageUrl);
        for (final warranty in product.warranties) {
          await addImageIfExists(warranty.receiptImageUrl);
        }
      }

      // The display name/photo set on the "My Profile" section of
      // Settings lives only in local SharedPreferences (it's not part of
      // the product data, nor shared by any device-independent service),
      // so without including it here it would silently disappear on
      // reinstall/restore even though the same Google account signs back
      // in.
      String? profilePhotoBasename;
      final profilePhotoPath = _storageManager.profilePhotoPath;
      if (profilePhotoPath != null && profilePhotoPath.isNotEmpty) {
        final photoFile = File(profilePhotoPath);
        if (await photoFile.exists()) {
          final basename = p.basename(profilePhotoPath);
          final bytes = await photoFile.readAsBytes();
          archive.addFile(
            ArchiveFile('$_profileEntryPrefix$basename', bytes.length, bytes),
          );
          profilePhotoBasename = basename;
        } else {
          AppLogger.warning(
            '[DriveBackup] Profile photo missing on disk, skipping: '
            '$profilePhotoPath',
          );
        }
      }

      final manifest = {
        'formatVersion': _manifestFormatVersion,
        'exportedAt': DateTime.now().toIso8601String(),
        'products': products.map((p) => p.toJson()).toList(),
        'profile': {
          'firstName': _storageManager.profileFirstName,
          'lastName': _storageManager.profileLastName,
          'photoBasename': profilePhotoBasename,
        },
        // Custom warranty types (added via "+ Add new type") live only in
        // local SharedPreferences, same as the profile above - without
        // backing them up they'd vanish on reinstall/restore.
        'customWarrantyTypes': _storageManager.customWarrantyTypes
            .map((t) => t.toJson())
            .toList(),
      };
      final manifestBytes = utf8.encode(jsonEncode(manifest));
      archive.addFile(
        ArchiveFile(_manifestEntryName, manifestBytes.length, manifestBytes),
      );

      final zipBytes = ZipEncoder().encode(archive);
      if (zipBytes == null) {
        throw const DriveOperationFailedException(
          'Failed to package backup data.',
        );
      }

      final encryptedBytes = await _encryptionService.encryptBytes(
        plainBytes: Uint8List.fromList(zipBytes),
        passphrase: passphrase,
      );

      final api = await _driveApi();

      final uploaded = await _uploadWithFolderRecovery(api, encryptedBytes);

      AppLogger.info(
        '[DriveBackup] Uploaded backup (${encryptedBytes.length} bytes, '
        '${products.length} products, $imageCount images)',
      );

      await _storageManager.savePreferences(
        _storageManager.loadPreferences().copyWith(
          driveLastBackupAt: DateTime.now(),
        ),
      );

      return BackupResult(
        fileId: uploaded.id!,
        fileName: uploaded.name ?? _backupFileName,
        sizeBytes: encryptedBytes.length,
        productCount: products.length,
        imageCount: imageCount,
        skippedMissingImages: skippedMissingImages,
      );
    } finally {
      _isBackingUp = false;
    }
  }

  // ---------------------------------------------------------------------
  // Listing
  // ---------------------------------------------------------------------

  Future<List<DriveBackupInfo>> listBackups() async {
    await _requireConnectivity();
    final api = await _driveApi();
    final folderId = await _ensureBackupFolder(api);
    return _listBackupsInternal(api, folderId);
  }

  Future<List<DriveBackupInfo>> _listBackupsInternal(
    drive.DriveApi api,
    String folderId,
  ) async {
    final result = await _runDriveCall(() async {
      return api.files.list(
        // Excludes the escrowed recovery key file, which lives in this
        // same folder but is not itself a backup.
        q:
            "'$folderId' in parents and trashed = false "
            "and name != '$_recoveryKeyFileName'",
        spaces: 'drive',
        // Backups are updated in place rather than recreated, so
        // `modifiedTime` - not `createdTime` - is what reflects the most
        // recent backup.
        orderBy: 'modifiedTime desc',
        $fields: 'files(id, name, modifiedTime, size)',
      );
    });

    final files = result.files ?? const [];
    return files
        .where((f) => f.id != null && f.name != null)
        .map(
          (f) => DriveBackupInfo(
            id: f.id!,
            name: f.name!,
            updatedTime: f.modifiedTime ?? DateTime.now(),
            sizeBytes: int.tryParse(f.size ?? '0') ?? 0,
          ),
        )
        .toList();
  }

  Future<void> deleteBackup(String fileId) async {
    await _requireConnectivity();
    final api = await _driveApi();
    await _runDriveCall(() => api.files.delete(fileId));
  }

  /// Deletes every backup file this app has created, e.g. when the user
  /// turns auto-backup off and asks to also remove what's already on
  /// Drive. Best-effort per file - one failure doesn't stop the rest.
  Future<void> deleteAllBackups() async {
    await _requireConnectivity();
    final api = await _driveApi();
    final folderId = await _ensureBackupFolder(api);
    final backups = await _listBackupsInternal(api, folderId);
    for (final backup in backups) {
      try {
        await _runDriveCall(() => api.files.delete(backup.id));
      } catch (e) {
        AppLogger.warning(
          '[DriveBackup] Failed to delete backup ${backup.name}: $e',
        );
      }
    }
  }

  // ---------------------------------------------------------------------
  // Storage quota
  // ---------------------------------------------------------------------

  /// The signed-in account's overall Google storage usage (shared across
  /// Drive, Gmail and Photos), for display only. Returns `null` if the
  /// account has unlimited storage or the quota couldn't be read.
  Future<DriveStorageInfo?> getStorageInfo() async {
    try {
      await _requireConnectivity();
      final api = await _driveApi();
      final about = await _runDriveCall(
        () => api.about.get($fields: 'storageQuota'),
      );
      final quota = about.storageQuota;
      final limit = int.tryParse(quota?.limit ?? '');
      final usage = int.tryParse(quota?.usage ?? '');
      if (limit == null || usage == null) {
        return null; // Unlimited plan, or the API didn't return numbers.
      }
      return DriveStorageInfo(usedBytes: usage, limitBytes: limit);
    } catch (e) {
      AppLogger.warning('[DriveBackup] Could not read storage quota: $e');
      return null;
    }
  }

  // ---------------------------------------------------------------------
  // Recovery key escrow
  // ---------------------------------------------------------------------
  //
  // By default, the recovery key that protects a backup is also stored in
  // this app's own Drive backup folder (never anywhere Google-wide), so
  // signing into this Google account on a new phone can restore without
  // the user re-entering anything. Turning on "Require my recovery key"
  // deletes that convenience copy - after that, only the key the user
  // saved themselves can decrypt future restores.

  Future<String> _findOrCreateRecoveryKeyFileId(
    drive.DriveApi api,
    String folderId, {
    bool createIfMissing = false,
  }) async {
    final existing = await api.files.list(
      q:
          "'$folderId' in parents and name = '$_recoveryKeyFileName' "
          "and trashed = false",
      spaces: 'drive',
      $fields: 'files(id)',
    );
    final files = existing.files ?? const [];
    if (files.isNotEmpty && files.first.id != null) {
      return files.first.id!;
    }
    if (!createIfMissing) {
      throw StateError('recovery key file not found');
    }
    final metadata = drive.File()
      ..name = _recoveryKeyFileName
      ..parents = [folderId];
    final created = await api.files.create(metadata);
    return created.id!;
  }

  /// Uploads [key] to this app's Drive backup folder, overwriting any
  /// previously escrowed key. Best-effort: failures are logged, not thrown,
  /// so a flaky connection never blocks the backup flow that triggered it.
  Future<void> escrowRecoveryKey(String key) async {
    try {
      final api = await _driveApi();
      await _requireConnectivity();
      await _runDriveCall(() async {
        final folderId = await _ensureBackupFolder(api);
        final fileId = await _findOrCreateRecoveryKeyFileId(
          api,
          folderId,
          createIfMissing: true,
        );
        final bytes = utf8.encode(key);
        final media = drive.Media(
          Stream.value(bytes),
          bytes.length,
          contentType: 'text/plain',
        );
        await api.files.update(drive.File(), fileId, uploadMedia: media);
      });
    } catch (e) {
      AppLogger.warning('[DriveBackup] Could not escrow recovery key: $e');
    }
  }

  /// Returns the recovery key escrowed on Drive for this account, or null
  /// if none is escrowed (never set up, already removed via "Require my
  /// recovery key", or the lookup failed, e.g. offline).
  Future<String?> fetchEscrowedRecoveryKey() async {
    try {
      final api = await _driveApi();
      await _requireConnectivity();
      return await _runDriveCall(() async {
        final folderId = await _ensureBackupFolder(api);
        String fileId;
        try {
          fileId = await _findOrCreateRecoveryKeyFileId(api, folderId);
        } on StateError {
          return null;
        }
        final media =
            await api.files.get(
                  fileId,
                  downloadOptions: drive.DownloadOptions.fullMedia,
                )
                as drive.Media;
        final bytes = await media.stream.fold<List<int>>(
          <int>[],
          (prev, chunk) => prev..addAll(chunk),
        );
        final value = utf8.decode(bytes).trim();
        return value.isEmpty ? null : value;
      });
    } catch (e) {
      AppLogger.warning(
        '[DriveBackup] Could not fetch escrowed recovery key: $e',
      );
      return null;
    }
  }

  /// Deletes the escrowed recovery key from Drive, if any - used by
  /// "Require my recovery key". Best-effort, same reasoning as
  /// [escrowRecoveryKey].
  Future<void> deleteEscrowedRecoveryKey() async {
    try {
      final api = await _driveApi();
      await _runDriveCall(() async {
        final folderId = await _ensureBackupFolder(api);
        String fileId;
        try {
          fileId = await _findOrCreateRecoveryKeyFileId(api, folderId);
        } on StateError {
          return;
        }
        await api.files.delete(fileId);
      });
    } catch (e) {
      AppLogger.warning(
        '[DriveBackup] Could not delete escrowed recovery key: $e',
      );
    }
  }

  // ---------------------------------------------------------------------
  // Restore
  // ---------------------------------------------------------------------

  /// Downloads, decrypts, and restores [backup].
  ///
  /// If [replaceExisting] is true, all local data is wiped first (used for
  /// "restore onto a fresh install"). Otherwise products already present
  /// locally (matched by id, since this format preserves original ids) are
  /// skipped rather than duplicated.
  ///
  /// Throws [WrongPassphraseOrCorruptedDataException] if the passphrase is
  /// wrong or the file is corrupted, [InvalidBackupArchiveException] if the
  /// decrypted bytes aren't a valid backup archive, and the same
  /// connectivity/Drive exceptions as [backupNow].
  Future<RestoreResult> restoreBackup({
    required DriveBackupInfo backup,
    required String passphrase,
    required bool replaceExisting,
  }) async {
    if (_isRestoring) {
      throw const BackupOperationInProgressException('restore');
    }
    if (_isBackingUp) {
      throw const BackupOperationInProgressException('backup');
    }
    _isRestoring = true;

    try {
      await _requireConnectivity();

      final api = await _driveApi();
      final encryptedBytes = await _runDriveCall(() async {
        final media =
            await api.files.get(
                  backup.id,
                  downloadOptions: drive.DownloadOptions.fullMedia,
                )
                as drive.Media;
        final chunks = <int>[];
        await for (final chunk in media.stream) {
          chunks.addAll(chunk);
        }
        return Uint8List.fromList(chunks);
      });

      // Decryption failures (wrong passphrase / tampering) propagate as-is -
      // callers should show a single non-specific error for both.
      final zipBytes = await _encryptionService.decryptBytes(
        encryptedBytes: encryptedBytes,
        passphrase: passphrase,
      );

      final archive = ZipDecoder().decodeBytes(zipBytes);
      final manifestFile = archive.findFile(_manifestEntryName);
      if (manifestFile == null) {
        throw const InvalidBackupArchiveException(
          'This backup file is missing its data manifest and cannot be '
          'restored.',
        );
      }

      final Map<String, dynamic> manifest;
      try {
        manifest =
            jsonDecode(utf8.decode(manifestFile.content as List<int>))
                as Map<String, dynamic>;
      } catch (e) {
        throw InvalidBackupArchiveException(
          'This backup file is damaged and cannot be read: $e',
        );
      }

      final formatVersion = manifest['formatVersion'] as int? ?? 0;
      if (formatVersion > _manifestFormatVersion) {
        throw const InvalidBackupArchiveException(
          'This backup was created by a newer version of Warrio Tracker. '
          'Please update the app before restoring it.',
        );
      }

      final productsJson = manifest['products'] as List<dynamic>? ?? [];

      final userId = _storageManager.userId;
      if (replaceExisting) {
        await _wipeLocalData();
      }

      // Index image entries by basename so we can remap paths per-device.
      final imageEntriesByBasename = <String, ArchiveFile>{};
      for (final file in archive.files) {
        if (file.isFile && file.name.startsWith(_imagesEntryPrefix)) {
          imageEntriesByBasename[p.basename(file.name)] = file;
        }
      }

      var restored = 0;
      var skippedDuplicate = 0;
      var failed = 0;
      var imagesRestored = 0;
      final warnings = <String>[];
      final restoredImageBasenames = <String>{};

      Future<String?> restoreImage(String? originalPath) async {
        if (originalPath == null || originalPath.isEmpty) return null;
        final basename = p.basename(originalPath);
        final entry = imageEntriesByBasename[basename];
        if (entry == null) {
          warnings.add('Image "$basename" was not found in the backup.');
          return null;
        }
        final newPath = await _imageService.writeImageBytes(
          userId: userId,
          fileName: basename,
          bytes: entry.content as List<int>,
        );
        if (restoredImageBasenames.add(basename)) {
          imagesRestored++;
        }
        return newPath;
      }

      for (final rawProduct in productsJson) {
        try {
          final productJson = Map<String, dynamic>.from(
            rawProduct as Map<String, dynamic>,
          );
          // Backups may come from another device/partition; always file
          // restored products under the active account.
          var product = Product.fromJson(productJson).copyWith(userId: userId);

          if (!replaceExisting) {
            final existing = await _storageManager.productRepo.getProduct(
              userId,
              product.id,
            );
            if (existing != null) {
              skippedDuplicate++;
              continue;
            }
          }

          final newProductImagePath = await restoreImage(
            product.productImageUrl,
          );
          product = product.copyWith(productImageUrl: newProductImagePath);

          final remappedWarranties = <Warranty>[];
          for (final warranty in product.warranties) {
            final newReceiptPath = await restoreImage(warranty.receiptImageUrl);
            remappedWarranties.add(
              warranty.copyWith(receiptImageUrl: newReceiptPath),
            );
          }
          product = product.copyWith(warranties: remappedWarranties);

          await _storageManager.productRepo.addProduct(product);
          restored++;
        } catch (e, stackTrace) {
          failed++;
          warnings.add('Failed to restore a product: $e');
          AppLogger.error(
            '[DriveBackup] Failed to restore product',
            error: e,
            stackTrace: stackTrace,
          );
        }
      }

      // Restore the "My Profile" display name/photo saved in the backup.
      // Unlike products, this is a single record (not a list to merge or
      // de-duplicate), so the backed-up profile simply replaces whatever
      // is set locally - which is normally nothing yet, right after a
      // fresh install.
      final profileJson = manifest['profile'] as Map<String, dynamic>?;
      if (profileJson != null) {
        try {
          final firstName = profileJson['firstName'] as String? ?? '';
          final lastName = profileJson['lastName'] as String? ?? '';
          if (firstName.isNotEmpty || lastName.isNotEmpty) {
            await _storageManager.saveProfileName(
              firstName: firstName,
              lastName: lastName,
            );
          }

          final photoBasename = profileJson['photoBasename'] as String?;
          if (photoBasename != null && photoBasename.isNotEmpty) {
            final entry = archive.findFile(
              '$_profileEntryPrefix$photoBasename',
            );
            if (entry != null) {
              final newPhotoPath = await _imageService.writeProfileImageBytes(
                userId: userId,
                fileName: photoBasename,
                bytes: entry.content as List<int>,
              );
              await _storageManager.saveProfilePhotoPath(newPhotoPath);
            } else {
              warnings.add('Profile photo was not found in the backup.');
            }
          }
        } catch (e, stackTrace) {
          warnings.add('Failed to restore profile: $e');
          AppLogger.error(
            '[DriveBackup] Failed to restore profile',
            error: e,
            stackTrace: stackTrace,
          );
        }
      }

      // Restore custom warranty types (added via "+ Add new type" on
      // another device/install). Merged in rather than replacing, so types
      // added locally since the backup was made aren't lost. Supports both
      // the newer {name, icon, color} map entries and older plain-string
      // entries from backups made before the icon/color picker existed.
      final customTypesJson =
          manifest['customWarrantyTypes'] as List<dynamic>? ?? [];
      for (final rawType in customTypesJson) {
        String name = '';
        String icon = kDefaultWarrantyTypeIconKey;
        String color = kDefaultWarrantyTypeColorKey;
        if (rawType is Map) {
          name = (rawType['name'] as String? ?? '').trim();
          icon = (rawType['icon'] as String?) ?? icon;
          color = (rawType['color'] as String?) ?? color;
        } else if (rawType is String) {
          name = rawType.trim();
        }
        if (name.isEmpty) continue;
        try {
          await _storageManager.addCustomWarrantyType(
            name,
            icon: icon,
            color: color,
          );
        } catch (e, stackTrace) {
          warnings.add('Failed to restore warranty type "$name": $e');
          AppLogger.error(
            '[DriveBackup] Failed to restore custom warranty type',
            error: e,
            stackTrace: stackTrace,
          );
        }
      }

      AppLogger.info(
        '[DriveBackup] Restore complete: $restored restored, '
        '$skippedDuplicate skipped, $failed failed, $imagesRestored images',
      );

      return RestoreResult(
        productsRestored: restored,
        productsSkippedDuplicate: skippedDuplicate,
        productsFailed: failed,
        imagesRestored: imagesRestored,
        warnings: warnings,
      );
    } finally {
      _isRestoring = false;
    }
  }

  Future<void> _wipeLocalData() async {
    final userId = _storageManager.userId;
    final products = await _storageManager.productRepo
        .getProducts(userId)
        .first;
    for (final product in products) {
      final paths = <String?>[
        product.productImageUrl,
        ...product.warranties.map((w) => w.receiptImageUrl),
      ];
      for (final path in paths) {
        if (path != null && path.isNotEmpty) {
          await _imageService.deleteImage(path);
        }
      }
    }
    await _storageManager.productRepo.clearAll(userId);
  }
}
