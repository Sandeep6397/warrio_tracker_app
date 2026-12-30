import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'dart:io';

import '../../models/user_preferences.dart';
import '../../providers/theme_provider.dart';
import '../../services/google_drive_auth_service.dart';
import '../../services/storage_manager.dart';
import '../../services/notification_service.dart';
import '../../services/rating_service.dart';
import '../../services/product_service_v2.dart';
import '../../utils/app_colors.dart';
import '../../utils/image_picker_utils.dart';
import '../../utils/snackbar_utils.dart';
import '../../utils/app_logger.dart';
import '../auth/google_signin_gate_screen.dart';
import 'about_screen.dart';
import 'feedback_screen.dart';
import 'drive_backup_screen.dart';
import 'export_data_screen.dart';
import 'import_data_screen.dart';
import '../../widgets/common/confirm_sheet.dart';
import '../../widgets/common/google_drive_logo.dart';

/// Settings screen for app configuration and account management
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen>
    with WidgetsBindingObserver {
  UserPreferences _preferences = UserPreferences();
  bool _isClosing = false;

  final GoogleDriveAuthService _authService = GoogleDriveAuthService();
  late StorageManager _storageManager;
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  String? _profilePhotoPath;
  bool _isSavingProfile = false;
  bool _permissionGranted = true;
  bool _permissionDenied = false;
  bool _isSavingPreferences = false;

  GoogleSignInAccount? get _account => _authService.currentAccount;

  @override
  void initState() {
    super.initState();

    _storageManager = Provider.of<StorageManager>(context, listen: false);
    _preferences = _storageManager.loadPreferences();
    _loadProfile();
    _resolveGoogleAccount();
    WidgetsBinding.instance.addObserver(this);
    _refreshNotificationPermission();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Pick up permission changes made in the system settings app.
    if (state == AppLifecycleState.resumed) _refreshNotificationPermission();
  }

  /// A fresh [GoogleDriveAuthService] doesn't share `currentUser` state with
  /// the instance that originally signed the user in, so it must resolve
  /// the session itself before the account's email/display name are
  /// available for pre-filling the profile fields below.
  Future<void> _resolveGoogleAccount() async {
    try {
      await _authService.signInSilently();
    } catch (e) {
      AppLogger.warning('[Settings] Could not resolve Google account: $e');
    }
    // Keep the cached Google avatar URL fresh in case it changed since the
    // last sign-in (it's used as a fallback wherever the profile photo
    // shows, including on the home screen, without needing a fresh sign-in).
    if (_account?.photoUrl != null) {
      await _storageManager.saveGooglePhotoUrl(_account!.photoUrl);
    }
    if (!mounted) return;
    setState(_loadProfile);
  }

  /// Populates the name fields from what's saved locally, falling back to
  /// the Google account's display name (or, failing that, a name guessed
  /// from the email address) the very first time, so the fields aren't
  /// empty on a fresh install.
  void _loadProfile() {
    final savedFirst = _storageManager.profileFirstName;
    final savedLast = _storageManager.profileLastName;
    if (savedFirst != null || savedLast != null) {
      _firstNameController.text = savedFirst ?? '';
      _lastNameController.text = savedLast ?? '';
    } else {
      var nameParts = (_account?.displayName ?? '')
          .trim()
          .split(RegExp(r'\s+'))
          .where((p) => p.isNotEmpty)
          .toList();
      if (nameParts.isEmpty) {
        nameParts = _guessNameFromEmail(_account?.email ?? '');
      }
      _firstNameController.text = nameParts.isNotEmpty ? nameParts.first : '';
      _lastNameController.text = nameParts.length > 1
          ? nameParts.sublist(1).join(' ')
          : '';
    }
    _profilePhotoPath = _storageManager.profilePhotoPath;
  }

  /// Best-effort name guess from the local part of an email address, e.g.
  /// `john.doe@gmail.com` -> `[John, Doe]`, `wick@gmail.com` -> `[Wick]`.
  List<String> _guessNameFromEmail(String email) {
    final localPart = email.split('@').first;
    if (localPart.isEmpty) return const [];
    return localPart
        .split(RegExp(r'[._\-+0-9]+'))
        .where((p) => p.isNotEmpty)
        .map((p) => p[0].toUpperCase() + p.substring(1))
        .toList();
  }

  Future<void> _pickProfilePhoto() async {
    final image = await ImagePickerUtils.pickImage(
      context,
      maxWidth: 800,
      maxHeight: 800,
    );
    if (image == null || !mounted) return;

    try {
      final imageService = _storageManager.imageService;
      final savedPath = await imageService.saveProfileImage(
        userId: _storageManager.userId,
        imageFile: File(image.path),
        previousPath: _profilePhotoPath,
      );
      await _storageManager.saveProfilePhotoPath(savedPath);
      if (!mounted) return;
      setState(() => _profilePhotoPath = savedPath);
    } catch (e) {
      AppLogger.error('[Settings] Failed to save profile photo', error: e);
      if (!mounted) return;
      SnackBarUtils.showError(context, 'Failed to update photo: $e');
    }
  }

  Future<void> _saveProfileName() async {
    setState(() => _isSavingProfile = true);
    try {
      await _storageManager.saveProfileName(
        firstName: _firstNameController.text.trim(),
        lastName: _lastNameController.text.trim(),
      );
      if (!mounted) return;
      SnackBarUtils.showSuccess(context, 'Profile updated');
    } catch (e) {
      AppLogger.error('[Settings] Failed to save profile name', error: e);
      if (!mounted) return;
      SnackBarUtils.showError(context, 'Failed to save changes: $e');
    } finally {
      if (mounted) setState(() => _isSavingProfile = false);
    }
  }

  Future<void> _confirmLogout() async {
    final confirmed = await showConfirmSheet(
      context,
      icon: Icons.logout_rounded,
      title: 'Log out?',
      message:
          'You can sign back in with the same Google account anytime. '
          'Your data stays safely on this device.',
      confirmLabel: 'Log out',
      destructive: true,
    );
    if (confirmed != true || !mounted) return;

    try {
      await _authService.signOut();
    } catch (e) {
      AppLogger.error('[Settings] Sign out failed', error: e);
    }
    // Hide this account's data and reminders from whoever signs in next.
    await NotificationService.instance.cancelAll();
    await _storageManager.deactivateAccount();
    if (!mounted) return;
    _isClosing = true;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const GoogleSignInGateScreen()),
      (route) => false,
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _firstNameController.dispose();
    _lastNameController.dispose();
    super.dispose();
  }

  Future<void> _refreshNotificationPermission() async {
    final notifications = NotificationService.instance;
    final granted = await notifications.isPermissionGranted();
    // Already asked once and still off: the OS will not prompt again
    final denied = await notifications.isPermissionDenied();
    if (!mounted || _isClosing) return;
    setState(() {
      _permissionGranted = granted;
      _permissionDenied = denied;
    });
  }

  Future<void> _requestNotificationPermission() async {
    AppLogger.info('[Settings] Requesting notification permissions...');
    final granted = await NotificationService.instance.requestPermission();
    await _refreshNotificationPermission();
    if (!mounted) return;
    if (granted) {
      AppLogger.info('[Settings] Notification permissions granted');
      await Provider.of<ProductServiceV2>(
        context,
        listen: false,
      ).rescheduleReminders();
      if (!mounted) return;
      SnackBarUtils.showSuccess(context, 'Notifications enabled successfully!');
    } else {
      AppLogger.warning('[Settings] Notification permissions denied');
    }
  }

  /// Saves a notification preference change immediately and re-schedules
  /// local reminders; reverts the toggle if saving fails.
  Future<void> _updatePreferences(UserPreferences updated) async {
    if (_isSavingPreferences) return;
    final previous = _preferences;
    setState(() {
      _preferences = updated;
      _isSavingPreferences = true;
    });
    final productService = Provider.of<ProductServiceV2>(
      context,
      listen: false,
    );
    try {
      AppLogger.info('[Settings] Saving notification preferences');
      await _storageManager.savePreferences(updated);
      await productService.rescheduleReminders();
    } catch (e) {
      if (!mounted) return;
      setState(() => _preferences = previous);
      SnackBarUtils.showError(context, 'Failed to save settings: $e');
    } finally {
      if (mounted) setState(() => _isSavingPreferences = false);
    }
  }

  void _handleBackPressed() {
    if (_isClosing) return;
    _isClosing = true;
    Navigator.pop(context);
  }

  void _showAboutDialog() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const AboutScreen()),
    );
  }

  /// Handle "Rate Our App" button tap
  Future<void> _handleRateApp() async {
    try {
      final ratingService = RatingService();

      // Open Play Store page directly (bypasses conditions for manual rating)
      await ratingService.openStorePage();
    } catch (e) {
      AppLogger.error('[Settings] Failed to open rating page', error: e);

      // Show error message only if there's an actual error
      if (mounted) {
        SnackBarUtils.showError(
          context,
          'Could not open Play Store. Please try again.',
        );
      }
    }
  }

  /// Navigate to feedback screen
  void _sendFeedback() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const FeedbackScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PopScope(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) {
          _isClosing = true;
        }
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Material(
                  color: scheme.onSurface.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: _handleBackPressed,
                    child: SizedBox(
                      width: 40,
                      height: 40,
                      child: Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 18,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Settings',
                      style: TextStyle(
                        fontSize: 30,
                        height: 1.1,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Profile, alerts, encrypted backup & account controls',
                      style: TextStyle(fontSize: 12, color: _subColor),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _buildProfileSection(),
              const SizedBox(height: 16),
              _buildAppSettingsSection(),
              const SizedBox(height: 16),
              _buildDataSection(),
              const SizedBox(height: 16),
              _sectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionTitle('Account'),
                    const SizedBox(height: 12),
                    _tintedButton(
                      label: 'Logout',
                      icon: Icons.logout_rounded,
                      color: AppColors.error,
                      onTap: _confirmLogout,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color get _subColor =>
      Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55);

  Widget _sectionCard({required Widget child}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: scheme.onSurface.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _sectionTitle(String text) => Text(
    text,
    style: TextStyle(
      fontSize: 15,
      fontWeight: FontWeight.w800,
      color: Theme.of(context).colorScheme.onSurface,
    ),
  );

  Widget _fieldLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.45),
      ),
    ),
  );

  Widget _pill(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: color),
    ),
  );

  InputDecoration _fieldDecoration({Widget? suffixIcon}) {
    final scheme = Theme.of(context).colorScheme;
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );
    return InputDecoration(
      isDense: true,
      filled: true,
      fillColor: scheme.onSurface.withValues(alpha: 0.04),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      suffixIcon: suffixIcon,
      border: border(scheme.onSurface.withValues(alpha: 0.1)),
      enabledBorder: border(scheme.onSurface.withValues(alpha: 0.1)),
      disabledBorder: border(scheme.onSurface.withValues(alpha: 0.06)),
      focusedBorder: border(AppColors.primary, 1.5),
    );
  }

  Widget _tintedButton({
    required String label,
    required Color color,
    required VoidCallback? onTap,
    IconData? icon,
  }) {
    return Material(
      color: color.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: color.withValues(alpha: 0.3)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 8),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _smallButton({
    required String label,
    required VoidCallback onTap,
    Color? background,
    Color? foreground,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: background ?? scheme.onSurface.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: foreground ?? scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  Widget _rowDivider() => Divider(
    height: 1,
    thickness: 1,
    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.06),
  );

  Widget _settingRow({
    required String title,
    String? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
    Color? titleColor,
    EdgeInsets padding = const EdgeInsets.symmetric(vertical: 12),
  }) {
    final scheme = Theme.of(context).colorScheme;
    final content = Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: titleColor ?? scheme.onSurface,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 11.5, color: _subColor),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          trailing ??
              Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: scheme.onSurface.withValues(alpha: 0.35),
              ),
        ],
      ),
    );
    if (onTap == null) return content;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: content,
    );
  }

  Widget _switch(bool value, ValueChanged<bool>? onChanged) => Switch(
    value: value,
    onChanged: onChanged,
    activeColor: Colors.white,
    activeTrackColor: AppColors.primary,
  );

  /// Avatar (with change-photo button) + email + editable First/Last Name
  /// card. The email itself is locked since it comes from the signed-in
  /// Google account.
  Widget _buildProfileSection() {
    final scheme = Theme.of(context).colorScheme;
    final email = _account?.email ?? '';
    final first = _firstNameController.text.trim();
    final last = _lastNameController.text.trim();
    final initials = [
      first,
      last,
    ].where((n) => n.isNotEmpty).map((n) => n[0].toUpperCase()).join();
    final fallbackInitial = initials.isNotEmpty
        ? initials
        : (email.isNotEmpty ? email[0].toUpperCase() : '?');
    final displayName = [first, last].where((n) => n.isNotEmpty).join(' ');
    final hasLocalPhoto =
        _profilePhotoPath != null && File(_profilePhotoPath!).existsSync();
    final googlePhotoUrl = _storageManager.googlePhotoUrl;
    // Prefer a custom/Drive-restored photo; fall back to the signed-in
    // Google account's own avatar; only show initials if neither exists.
    final ImageProvider? avatarImage = hasLocalPhoto
        ? FileImage(File(_profilePhotoPath!))
        : (googlePhotoUrl != null && googlePhotoUrl.isNotEmpty
              ? NetworkImage(googlePhotoUrl)
              : null);
    final hasPhoto = avatarImage != null;

    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: _pickProfilePhoto,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.25),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                        image: hasPhoto
                            ? DecorationImage(
                                image: avatarImage,
                                fit: BoxFit.cover,
                              )
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: hasPhoto
                          ? null
                          : Text(
                              fallbackInitial,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: Tooltip(
                        message: 'Change photo',
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: AppColors.success,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Theme.of(context).cardColor,
                              width: 2,
                            ),
                          ),
                          child: const Icon(
                            Icons.camera_alt_rounded,
                            size: 11,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _sectionTitle('My Profile'),
                    if (displayName.isNotEmpty || email.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        displayName.isNotEmpty ? displayName : email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: _subColor),
                      ),
                    ],
                  ],
                ),
              ),
              if (email.isNotEmpty) _pill('Google Linked', AppColors.primary),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel('First Name'),
                    TextField(
                      controller: _firstNameController,
                      onChanged: (_) => setState(() {}),
                      textCapitalization: TextCapitalization.words,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                      decoration: _fieldDecoration(),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _fieldLabel('Last Name'),
                    TextField(
                      controller: _lastNameController,
                      onChanged: (_) => setState(() {}),
                      textCapitalization: TextCapitalization.words,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                      decoration: _fieldDecoration(),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _fieldLabel('Email Address'),
          TextField(
            enabled: false,
            controller: TextEditingController(text: email),
            style: TextStyle(fontSize: 13, color: _subColor),
            decoration: _fieldDecoration(
              suffixIcon: Icon(
                Icons.lock_outline_rounded,
                size: 16,
                color: _subColor,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'From your Google account',
            style: TextStyle(fontSize: 11, color: _subColor),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isSavingProfile ? null : _saveProfileName,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: _isSavingProfile
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                      ),
                    )
                  : const Text(
                      'Save Changes',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationBanner() {
    final anyEnabled =
        _preferences.warrantyExpirationReminders ||
        _preferences.criticalWarrantyAlerts ||
        _preferences.weeklySummary;

    if (_permissionGranted) {
      if (anyEnabled) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: _banner(
          color: AppColors.warning,
          title: 'All reminders are turned off',
          message: 'Enable at least one to receive alerts.',
        ),
      );
    }

    final steps = Platform.isIOS
        ? '1. Open Settings app\n2. Scroll down and tap "Warrior Tracker"\n3. Tap "Notifications"\n4. Enable "Allow Notifications"'
        : '1. Open Settings app\n2. Tap "Apps" or "Applications"\n3. Find and tap "Warrior Tracker"\n4. Tap "Notifications"\n5. Enable notifications';

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: _banner(
        color: AppColors.error,
        title: 'Notifications are disabled',
        message: _permissionDenied
            ? 'Notifications are disabled in your device settings. '
                  'Enable to receive the Push notifications.\n\n$steps'
            : 'Enable alerts so you never miss a warranty deadline.',
        action: _permissionDenied
            ? null
            : _smallButton(
                label: 'Enable',
                background: AppColors.error,
                foreground: Colors.white,
                onTap: _requestNotificationPermission,
              ),
      ),
    );
  }

  Widget _banner({
    required Color color,
    required String title,
    required String message,
    Widget? action,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
          if (action != null) ...[const SizedBox(width: 10), action],
        ],
      ),
    );
  }

  Widget _buildAppSettingsSection() {
    final onChanged = _isSavingPreferences ? null : true;
    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionTitle('App Settings'),
          _buildNotificationBanner(),
          const SizedBox(height: 4),
          _settingRow(
            title: 'Warranty Reminders',
            subtitle: '30 days before expiration',
            trailing: _switch(
              _preferences.warrantyExpirationReminders,
              onChanged == null
                  ? null
                  : (v) => _updatePreferences(
                      _preferences.copyWith(warrantyExpirationReminders: v),
                    ),
            ),
          ),
          _rowDivider(),
          _settingRow(
            title: 'Critical Alerts',
            subtitle: '3 days or less remaining',
            trailing: _switch(
              _preferences.criticalWarrantyAlerts,
              onChanged == null
                  ? null
                  : (v) => _updatePreferences(
                      _preferences.copyWith(criticalWarrantyAlerts: v),
                    ),
            ),
          ),
          _rowDivider(),
          _settingRow(
            title: 'Weekly Summary',
            subtitle: 'Receive weekly warranty reports',
            trailing: _switch(
              _preferences.weeklySummary,
              onChanged == null
                  ? null
                  : (v) => _updatePreferences(
                      _preferences.copyWith(weeklySummary: v),
                    ),
            ),
          ),
          _rowDivider(),
          Consumer<ThemeProvider>(
            builder: (context, themeProvider, child) => _settingRow(
              title: 'Dark Mode',
              subtitle: 'Low-glare appearance for the app',
              trailing: _switch(themeProvider.isDarkMode, (value) async {
                await themeProvider.toggleTheme();
              }),
            ),
          ),
          _rowDivider(),
          _settingRow(
            title: 'Send Feedback',
            subtitle: 'Share your thoughts with us',
            onTap: _sendFeedback,
          ),
          _rowDivider(),
          _settingRow(
            title: 'Rate Our App',
            subtitle: 'Enjoying Warrio Tracker? Leave us a review!',
            onTap: _handleRateApp,
            trailing: const Icon(
              Icons.star_rounded,
              size: 20,
              color: Colors.amber,
            ),
          ),
          _rowDivider(),
          _settingRow(
            title: 'About Application',
            subtitle: 'Warrio Tracker',
            onTap: _showAboutDialog,
            padding: const EdgeInsets.only(top: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildDataSection() {
    final scheme = Theme.of(context).colorScheme;
    return _sectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _sectionTitle('Data')),
              _pill('🔒 Encrypted backup', AppColors.success),
            ],
          ),
          const SizedBox(height: 14),
          Material(
            color: scheme.onSurface.withValues(alpha: 0.04),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: scheme.onSurface.withValues(alpha: 0.08)),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: _openDriveBackup,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Theme.of(context).cardColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: const GoogleDriveLogo(size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Google Drive Backup',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: scheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Encrypted backup & restore',
                            style: TextStyle(fontSize: 11.5, color: _subColor),
                          ),
                        ],
                      ),
                    ),
                    _smallButton(
                      label: 'Manage',
                      background: AppColors.primary,
                      foreground: Colors.white,
                      onTap: _openDriveBackup,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          _settingRow(
            title: 'Import My Data',
            subtitle: 'Import from ZIP or JSON backup file',
            onTap: _showImportDataDialog,
          ),
          _rowDivider(),
          _settingRow(
            title: 'Export My Data',
            subtitle: 'ZIP with photos, JSON, CSV or Text',
            onTap: _showExportDataDialog,
          ),
          _rowDivider(),
          _settingRow(
            title: 'Delete All Data',
            subtitle: 'Permanently erase all data on this device',
            titleColor: AppColors.error,
            padding: const EdgeInsets.only(top: 12),
            trailing: _smallButton(
              label: 'Erase All',
              background: AppColors.error,
              foreground: Colors.white,
              onTap: _confirmDeleteAllData,
            ),
          ),
        ],
      ),
    );
  }

  void _openDriveBackup() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const DriveBackupScreen()),
    ).then((_) {
      // A Drive restore on that screen may have just written a profile
      // name/photo that was previously backed up (e.g. on a fresh
      // install) - this screen's own fields were loaded before that
      // happened, so refresh them now that we're back.
      if (mounted) setState(_loadProfile);
    });
  }

  Future<void> _confirmDeleteAllData() async {
    final productService = Provider.of<ProductServiceV2>(
      context,
      listen: false,
    );
    final confirmed = await showConfirmSheet(
      context,
      permanent: true,
      icon: Icons.delete_forever_outlined,
      title: 'Delete All Data?',
      message: '',
      chipIcon: Icons.phone_android_rounded,
      chipText: 'Everything stored on this device',
      consequences: const [
        'All products, warranties and notes will be erased.',
        'Product photos and receipts cannot be recovered.',
        'Scheduled expiry reminders will be cancelled.',
      ],
      confirmLabel: 'Delete Everything',
      destructive: true,
    );
    if (confirmed != true) return;
    try {
      await productService.deleteAllData();
      if (!mounted) return;
      SnackBarUtils.showSuccess(context, 'All data deleted');
    } catch (e) {
      if (!mounted) return;
      SnackBarUtils.showError(context, 'Failed to delete data: $e');
    }
  }

  void _showExportDataDialog() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ExportDataScreen()),
    );
  }

  void _showImportDataDialog() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ImportDataScreen()),
    );
  }
}
