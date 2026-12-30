import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'app_colors.dart';
import 'snackbar_utils.dart';
import 'app_logger.dart';

/// Utility class for handling image picking with camera/gallery options
class ImagePickerUtils {
  /// Maximum file size in bytes (1MB)
  static const int maxFileSizeBytes = 1 * 1024 * 1024; // 1MB

  /// Request permission for camera or gallery
  /// Shows OS native permission dialog (like notification permissions)
  static Future<bool> _requestPermission(
    BuildContext context,
    ImageSource source,
  ) async {
    if (source == ImageSource.gallery) {
      // Gallery access is handled by image_picker itself, not here: on
      // iOS 14+ it uses PHPickerViewController, which needs no photo
      // library permission at all, and on Android 13+/14+ it uses the
      // system Photo Picker (or requests READ_MEDIA_IMAGES itself when
      // it can't). Pre-empting that with our own permission_handler
      // request() call races against image_picker's own activity-result
      // handling - after the user chooses "Limited access"/"Select
      // photos" here first, image_picker's follow-up gallery intent can
      // end up with its result silently dropped, discarding the photo
      // the user just picked. So we only *read* (never request) the
      // status, purely to show a clearer message when access has
      // already been permanently denied.
      final status = await Permission.photos.status;
      AppLogger.info('[ImagePicker] Photos permission status: $status');

      if (status.isPermanentlyDenied) {
        AppLogger.warning(
          '[ImagePicker] ⚠️ Photos permission permanently denied',
        );
        if (context.mounted) {
          SnackBarUtils.showError(
            context,
            'Photos access denied. Open Settings to allow access.',
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: 'Settings',
              textColor: Colors.white,
              onPressed: () {
                openAppSettings();
              },
            ),
          );
        }
        return false;
      }

      // Granted, limited, or not-yet-asked: let image_picker request
      // and/or present the gallery UI itself.
      return true;
    }

    const permission = Permission.camera;
    const permissionName = 'Camera';

    AppLogger.info('[ImagePicker] Checking $permissionName permission...');

    // First check current status
    final status = await permission.status;
    AppLogger.info('[ImagePicker] $permissionName permission status: $status');

    // If already granted, return true
    if (status.isGranted) {
      AppLogger.info(
        '[ImagePicker] ✅ $permissionName permission already granted',
      );
      return true;
    }

    // If permanently denied, can't request - must open settings
    if (status.isPermanentlyDenied) {
      AppLogger.warning(
        '[ImagePicker] ⚠️ $permissionName permission permanently denied',
      );

      if (context.mounted) {
        SnackBarUtils.showError(
          context,
          '$permissionName access denied. Open Settings to allow access.',
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'Settings',
            textColor: Colors.white,
            onPressed: () {
              openAppSettings();
            },
          ),
        );
      }
      return false;
    }

    // Request permission - shows OS native dialog
    AppLogger.info('[ImagePicker] Requesting $permissionName permission...');
    final result = await permission.request();
    AppLogger.info('[ImagePicker] $permissionName permission result: $result');

    if (result.isGranted) {
      AppLogger.info('[ImagePicker] ✅ $permissionName permission granted');
      return true;
    }

    // Permission denied
    AppLogger.warning('[ImagePicker] ⚠️ $permissionName permission denied');

    if (context.mounted) {
      SnackBarUtils.showError(context, '$permissionName access denied.');
    }

    return false;
  }

  /// Show bottom sheet to choose between camera and gallery
  static Future<XFile?> pickImage(
    BuildContext context, {
    double maxWidth = 1200,
    double maxHeight = 1200,
    int imageQuality = 85,
    bool validateSize = true,
  }) async {
    final ImageSource? source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (BuildContext context) => const _UploadImageDrawer(),
    );

    if (source == null) return null;

    // Check and request permission before accessing camera/gallery
    // This shows OS native permission dialog
    final hasPermission = await _requestPermission(context, source);

    if (!hasPermission) {
      return null;
    }

    try {
      final ImagePicker picker = ImagePicker();
      final XFile? pickedImage = await picker.pickImage(
        source: source,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        imageQuality: imageQuality,
      );

      if (pickedImage != null && validateSize) {
        // Check file size
        final File imageFile = File(pickedImage.path);
        final int fileSizeBytes = await imageFile.length();

        if (fileSizeBytes > maxFileSizeBytes) {
          final double fileSizeMB = fileSizeBytes / (1024 * 1024);
          if (context.mounted) {
            SnackBarUtils.showError(
              context,
              'Image size (${fileSizeMB.toStringAsFixed(2)} MB) exceeds 1 MB limit. Please choose a smaller image.',
            );
          }
          return null;
        }
      }

      return pickedImage;
    } catch (e) {
      AppLogger.error('[ImagePicker] Error picking image', error: e);
      return null;
    }
  }

  /// Pick image from specific source (camera or gallery) with permission handling
  static Future<XFile?> pickImageFromSource(
    BuildContext context,
    ImageSource source, {
    double maxWidth = 1200,
    double maxHeight = 1200,
    int imageQuality = 85,
    bool validateSize = true,
  }) async {
    // Check and request permission before accessing camera/gallery
    // This shows OS native permission dialog
    final hasPermission = await _requestPermission(context, source);

    if (!hasPermission) {
      return null;
    }

    try {
      final ImagePicker picker = ImagePicker();
      final XFile? pickedImage = await picker.pickImage(
        source: source,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
        imageQuality: imageQuality,
      );

      if (pickedImage != null && validateSize) {
        // Check file size
        final File imageFile = File(pickedImage.path);
        final int fileSizeBytes = await imageFile.length();

        if (fileSizeBytes > maxFileSizeBytes) {
          final double fileSizeMB = fileSizeBytes / (1024 * 1024);
          if (context.mounted) {
            SnackBarUtils.showError(
              context,
              'Image size (${fileSizeMB.toStringAsFixed(2)} MB) exceeds 1 MB limit. Please choose a smaller image.',
            );
          }
          return null;
        }
      }

      return pickedImage;
    } catch (e) {
      AppLogger.error(
        '[ImagePicker] Error picking image from source',
        error: e,
      );
      return null;
    }
  }
}

/// Bottom-sheet drawer offering "Take Photo" / "Choose from Gallery", with
/// a large tappable card per option (icon avatar, title, subtitle, chevron).
class _UploadImageDrawer extends StatelessWidget {
  const _UploadImageDrawer();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mutedColor = scheme.onSurface.withValues(alpha: 0.55);

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: scheme.onSurface.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Header
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Upload Image',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Choose how you want to add your photo',
                        style: TextStyle(fontSize: 12, color: mutedColor),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  onTap: () => Navigator.pop(context),
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: scheme.onSurface.withValues(alpha: 0.06),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: mutedColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _UploadOptionTile(
              icon: Icons.camera_alt_rounded,
              iconColor: AppColors.primary,
              title: 'Take Photo',
              subtitle: 'Open camera to snap product or receipt',
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            const SizedBox(height: 10),
            _UploadOptionTile(
              icon: Icons.photo_library_rounded,
              iconColor: AppColors.success,
              title: 'Choose from Gallery',
              subtitle: 'Select an existing photo from your device',
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.verified_user_outlined, size: 14, color: mutedColor),
                const SizedBox(width: 6),
                Text(
                  'Supports JPG, PNG, HEIC · Max 1 MB',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: mutedColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                style: TextButton.styleFrom(
                  backgroundColor: scheme.onSurface.withValues(alpha: 0.06),
                  foregroundColor: scheme.onSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: const Text(
                  'Cancel',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A single large, tappable card option within [_UploadImageDrawer].
class _UploadOptionTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _UploadOptionTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mutedColor = scheme.onSurface.withValues(alpha: 0.55);

    return Material(
      color: scheme.onSurface.withValues(alpha: 0.04),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: iconColor,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: iconColor.withValues(alpha: 0.3),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: Icon(icon, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: mutedColor),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: scheme.onSurface.withValues(alpha: 0.04),
                  border: Border.all(
                    color: scheme.onSurface.withValues(alpha: 0.08),
                  ),
                ),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: mutedColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
