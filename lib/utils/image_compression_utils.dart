import 'dart:io';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'app_logger.dart';

/// Utility class for image compression
class ImageCompressionUtils {
  /// Default compression quality (0-100, higher = better quality but larger size)
  static const int defaultQuality = 80;

  /// Maximum dimension (width or height) for compressed images
  static const int maxDimension = 1920;

  /// Compress an image file and return the compressed file
  ///
  /// Parameters:
  /// - [file]: The original image file to compress
  /// - [quality]: Compression quality (0-100), default 80
  /// - [maxWidth]: Maximum width in pixels, default 1920
  /// - [maxHeight]: Maximum height in pixels, default 1920
  /// - [keepOriginalName]: If true, uses original filename, else generates new one
  ///
  /// Returns the compressed image file
  static Future<File?> compressImage(
    File file, {
    int quality = defaultQuality,
    int maxWidth = maxDimension,
    int maxHeight = maxDimension,
    bool keepOriginalName = false,
  }) async {
    try {
      final originalSize = await file.length();
      AppLogger.info('[ImageCompression] Starting compression...');
      AppLogger.info(
        '[ImageCompression] Original size: ${(originalSize / 1024).toStringAsFixed(2)} KB',
      );

      // Get temporary directory
      final tempDir = await getTemporaryDirectory();

      // Generate target path
      final String targetFileName = keepOriginalName
          ? path.basename(file.path)
          : 'compressed_${DateTime.now().millisecondsSinceEpoch}${path.extension(file.path)}';

      final String targetPath = path.join(tempDir.path, targetFileName);

      // Compress the image
      final compressedFile = await FlutterImageCompress.compressAndGetFile(
        file.absolute.path,
        targetPath,
        quality: quality,
        minWidth: maxWidth,
        minHeight: maxHeight,
        format: _getCompressionFormat(file.path),
      );

      if (compressedFile == null) {
        AppLogger.warning(
          '[ImageCompression] Compression returned null, using original',
        );
        return file;
      }

      final compressedSize = await File(compressedFile.path).length();
      final compressionRatio = ((1 - (compressedSize / originalSize)) * 100);

      AppLogger.info(
        '[ImageCompression] Compressed size: ${(compressedSize / 1024).toStringAsFixed(2)} KB',
      );
      AppLogger.info(
        '[ImageCompression] Compression ratio: ${compressionRatio.toStringAsFixed(1)}%',
      );

      // If compressed file is larger than original (can happen with small PNGs), use original
      if (compressedSize >= originalSize) {
        AppLogger.info(
          '[ImageCompression] Compressed size not smaller, using original',
        );
        return file;
      }

      return File(compressedFile.path);
    } catch (e, stackTrace) {
      AppLogger.error(
        '[ImageCompression] Error compressing image',
        error: e,
        stackTrace: stackTrace,
      );
      // Return original file if compression fails
      return file;
    }
  }

  /// Compress multiple images at once
  static Future<List<File>> compressMultipleImages(
    List<File> files, {
    int quality = defaultQuality,
    int maxWidth = maxDimension,
    int maxHeight = maxDimension,
  }) async {
    final List<File> compressedFiles = [];

    for (final file in files) {
      final compressed = await compressImage(
        file,
        quality: quality,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      );
      if (compressed != null) {
        compressedFiles.add(compressed);
      }
    }

    return compressedFiles;
  }

  /// Get the appropriate compression format based on file extension
  static CompressFormat _getCompressionFormat(String filePath) {
    final ext = path.extension(filePath).toLowerCase();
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

  /// Compress image with preset quality levels
  static Future<File?> compressWithPreset(
    File file,
    CompressionPreset preset,
  ) async {
    switch (preset) {
      case CompressionPreset.low:
        // Low quality - smallest file size, good for thumbnails
        return compressImage(
          file,
          quality: 60,
          maxWidth: 1280,
          maxHeight: 1280,
        );

      case CompressionPreset.medium:
        // Medium quality - balanced size and quality
        return compressImage(
          file,
          quality: 75,
          maxWidth: 1920,
          maxHeight: 1920,
        );

      case CompressionPreset.high:
        // High quality - larger file, better quality
        return compressImage(
          file,
          quality: 85,
          maxWidth: 2560,
          maxHeight: 2560,
        );

      case CompressionPreset.original:
        // No compression
        return file;
    }
  }

  /// Get file size in a human-readable format
  static Future<String> getFileSizeString(File file) async {
    final bytes = await file.length();
    if (bytes < 1024) {
      return '$bytes B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(2)} KB';
    } else {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
  }
}

/// Compression quality presets
enum CompressionPreset {
  low, // 60% quality, 1280px max - smallest file
  medium, // 75% quality, 1920px max - balanced (default)
  high, // 85% quality, 2560px max - best quality
  original, // No compression
}
