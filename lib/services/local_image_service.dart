import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:flutter_image_compress/flutter_image_compress.dart';
import '../utils/app_logger.dart';

/// Local-only image service for FREE users
///
/// Stores images permanently on device without Firebase upload
class LocalImageService {
  static const String _imagesFolder = 'product_images';

  /// Directory where this user's images live on disk, creating it if
  /// necessary. Exposed so other services (e.g. Drive backup/restore) can
  /// read/write the same files without duplicating the folder layout.
  Future<Directory> getImagesDirectory(String userId) async {
    final appDir = await getApplicationDocumentsDirectory();
    final imageDir = Directory(path.join(appDir.path, _imagesFolder, userId));
    if (!await imageDir.exists()) {
      await imageDir.create(recursive: true);
    }
    return imageDir;
  }

  /// Writes raw [bytes] as a named file inside the user's image directory,
  /// returning the absolute path. Used when restoring images from a backup.
  Future<String> writeImageBytes({
    required String userId,
    required String fileName,
    required List<int> bytes,
  }) async {
    final imageDir = await getImagesDirectory(userId);
    final targetPath = path.join(imageDir.path, fileName);
    final file = File(targetPath);
    await file.writeAsBytes(bytes, flush: true);
    return targetPath;
  }

  /// Writes raw [bytes] as a named file inside the user's *profile* image
  /// directory (distinct from [writeImageBytes]'s product image
  /// directory), returning the absolute path. Used when restoring a
  /// profile photo from a backup.
  Future<String> writeProfileImageBytes({
    required String userId,
    required String fileName,
    required List<int> bytes,
  }) async {
    final appDir = await getApplicationDocumentsDirectory();
    final imageDir = Directory(
      path.join(appDir.path, 'profile_images', userId),
    );
    if (!await imageDir.exists()) {
      await imageDir.create(recursive: true);
    }
    final targetPath = path.join(imageDir.path, fileName);
    final file = File(targetPath);
    await file.writeAsBytes(bytes, flush: true);
    return targetPath;
  }

  /// Save product image to local storage (no upload)
  Future<String> saveProductImage({
    required String userId,
    required String productId,
    required File imageFile,
    bool compress = true,
    int compressionQuality = 80,
  }) async {
    try {
      // Get app directory for permanent storage
      final appDir = await getApplicationDocumentsDirectory();
      final imageDir = Directory(path.join(appDir.path, _imagesFolder, userId));

      // Create directory if doesn't exist
      if (!await imageDir.exists()) {
        await imageDir.create(recursive: true);
      }

      // Generate filename
      final extension = path.extension(imageFile.path);
      final filename =
          'product_${productId}_${DateTime.now().millisecondsSinceEpoch}$extension';
      final targetPath = path.join(imageDir.path, filename);

      if (compress &&
          (extension == '.jpg' ||
              extension == '.jpeg' ||
              extension == '.png')) {
        // Compress image
        AppLogger.info('[LocalImageService] Compressing product image...');
        final compressedFile = await FlutterImageCompress.compressAndGetFile(
          imageFile.absolute.path,
          targetPath,
          quality: compressionQuality,
          format: _getCompressionFormat(extension),
        );

        if (compressedFile != null) {
          AppLogger.info(
            '[LocalImageService] Product image compressed and saved locally: $targetPath',
          );
          return targetPath;
        }
      }

      // No compression or compression failed - copy original
      await imageFile.copy(targetPath);
      AppLogger.info(
        '[LocalImageService] Product image saved locally: $targetPath',
      );
      return targetPath;
    } catch (e, stackTrace) {
      AppLogger.error(
        '[LocalImageService] Failed to save product image locally',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Save profile photo to local storage (no upload), replacing any
  /// previous photo at [previousPath] once the new one is safely written.
  Future<String> saveProfileImage({
    required String userId,
    required File imageFile,
    String? previousPath,
    bool compress = true,
    int compressionQuality = 85,
  }) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final imageDir = Directory(
        path.join(appDir.path, 'profile_images', userId),
      );

      if (!await imageDir.exists()) {
        await imageDir.create(recursive: true);
      }

      final extension = path.extension(imageFile.path);
      final filename =
          'profile_${DateTime.now().millisecondsSinceEpoch}$extension';
      final targetPath = path.join(imageDir.path, filename);

      String savedPath = targetPath;
      if (compress &&
          (extension == '.jpg' ||
              extension == '.jpeg' ||
              extension == '.png')) {
        AppLogger.info('[LocalImageService] Compressing profile image...');
        final compressedFile = await FlutterImageCompress.compressAndGetFile(
          imageFile.absolute.path,
          targetPath,
          quality: compressionQuality,
          format: _getCompressionFormat(extension),
        );
        if (compressedFile == null) {
          await imageFile.copy(targetPath);
        }
      } else {
        await imageFile.copy(targetPath);
      }

      if (previousPath != null && previousPath != savedPath) {
        await deleteImage(previousPath);
      }

      AppLogger.info(
        '[LocalImageService] Profile image saved locally: $savedPath',
      );
      return savedPath;
    } catch (e, stackTrace) {
      AppLogger.error(
        '[LocalImageService] Failed to save profile image locally',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Save receipt image to local storage (no upload)
  Future<String> saveReceiptImage({
    required String userId,
    required String productId,
    required String warrantyId,
    required File imageFile,
    bool compress = true,
    int compressionQuality = 80,
  }) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final imageDir = Directory(path.join(appDir.path, _imagesFolder, userId));

      if (!await imageDir.exists()) {
        await imageDir.create(recursive: true);
      }

      final extension = path.extension(imageFile.path);
      final filename =
          'receipt_${productId}_${warrantyId}_${DateTime.now().millisecondsSinceEpoch}$extension';
      final targetPath = path.join(imageDir.path, filename);

      if (compress &&
          (extension == '.jpg' ||
              extension == '.jpeg' ||
              extension == '.png')) {
        AppLogger.info('[LocalImageService] Compressing receipt image...');
        final compressedFile = await FlutterImageCompress.compressAndGetFile(
          imageFile.absolute.path,
          targetPath,
          quality: compressionQuality,
          format: _getCompressionFormat(extension),
        );

        if (compressedFile != null) {
          AppLogger.info(
            '[LocalImageService] Receipt image compressed and saved locally: $targetPath',
          );
          return targetPath;
        }
      }

      await imageFile.copy(targetPath);
      AppLogger.info(
        '[LocalImageService] Receipt image saved locally: $targetPath',
      );
      return targetPath;
    } catch (e, stackTrace) {
      AppLogger.error(
        '[LocalImageService] Failed to save receipt image locally',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Delete image from local storage
  Future<void> deleteImage(String imagePath) async {
    try {
      final file = File(imagePath);
      if (await file.exists()) {
        await file.delete();
        AppLogger.info('[LocalImageService] Deleted local image: $imagePath');
      }
    } catch (e, stackTrace) {
      AppLogger.error(
        '[LocalImageService] Failed to delete local image',
        error: e,
        stackTrace: stackTrace,
      );
      // Don't rethrow - deletion failure shouldn't break the app
    }
  }

  /// Get the appropriate compression format based on file extension
  CompressFormat _getCompressionFormat(String extension) {
    final ext = extension.toLowerCase();
    switch (ext) {
      case '.png':
        return CompressFormat.png;
      case '.jpg':
      case '.jpeg':
        return CompressFormat.jpeg;
      case '.webp':
        return CompressFormat.webp;
      case '.heic':
        return CompressFormat.heic;
      default:
        return CompressFormat.jpeg; // Default to JPEG
    }
  }
}
