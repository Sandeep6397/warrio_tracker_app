import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/drive_backup_info.dart';
import '../../services/google_drive_auth_service.dart';
import '../../services/google_drive_backup_service.dart';
import '../../services/passphrase_storage_service.dart';
import '../../services/product_service_v2.dart';
import '../../services/storage_manager.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_logger.dart';
import '../../utils/app_text_styles.dart';
import '../../utils/snackbar_utils.dart';
import '../dashboard/dashboard_screen.dart';
import '../policies/privacy_policy_screen.dart';
import '../policies/terms_of_service_screen.dart';
import '../settings/drive_backup_screen.dart';
import 'welcome_screen.dart';
import '../../widgets/common/confirm_sheet.dart';

/// Key used to remember that the one-time [WelcomeScreen] has already been
/// shown on this device, so it never appears again on later sign-ins.
const _welcomeShownPrefKey = 'has_shown_welcome_screen';

/// Mandatory Google Sign-In gate shown once onboarding is complete.
///
/// A Google account is required to use the app, so that every user's data
/// can be encrypted and backed up to their own Drive. If the signed-in
/// account already has a prior backup (e.g. a reinstall or a new device),
/// the latest one is offered for restore right here, before the user ever
/// sees the dashboard. The very first successful sign-in on this device
/// routes through [WelcomeScreen] exactly once; every sign-in after that
/// goes straight to the dashboard.
class GoogleSignInGateScreen extends StatefulWidget {
  const GoogleSignInGateScreen({super.key});

  @override
  State<GoogleSignInGateScreen> createState() => _GoogleSignInGateScreenState();
}

class _GoogleSignInGateScreenState extends State<GoogleSignInGateScreen> {
  late final GoogleDriveAuthService _authService;
  late final GoogleDriveBackupService _backupService;
  final PassphraseStorageService _passphraseStorage =
      PassphraseStorageService();

  bool _checkingSilentSignIn = true;
  bool _isBusy = false;
  String? _statusMessage;
  String? _errorMessage;

  /// Hides the native launch splash preserved in `main()`. Called as soon
  /// as this screen has something to show (sign-in UI, a progress message
  /// or a dialog) or has navigated away. A no-op once already removed.
  void _dismissSplash() => FlutterNativeSplash.remove();

  @override
  void initState() {
    super.initState();
    _authService = GoogleDriveAuthService();
    final storageManager = Provider.of<StorageManager>(context, listen: false);
    _backupService = GoogleDriveBackupService(
      authService: _authService,
      storageManager: storageManager,
    );
    _tryResumeExistingSession();
  }

  Future<void> _tryResumeExistingSession() async {
    try {
      final account = await _authService.signInSilently();
      if (account != null) {
        await _afterSignedIn(account);
        return;
      }
    } catch (e) {
      // Silent resume failing just means the user needs to sign in
      // interactively below - not a fatal error.
      AppLogger.warning('[SignInGate] Silent sign-in failed: $e');
    }
    if (!mounted) return;
    setState(() => _checkingSilentSignIn = false);
    _dismissSplash();
  }

  Future<void> _signIn() async {
    setState(() {
      _isBusy = true;
      _errorMessage = null;
    });
    try {
      final account = await _authService.signIn();
      await _afterSignedIn(account);
    } on SignInCancelledException {
      // User backed out of the account picker - stay on this screen so
      // they can try again; there is no way to use the app without this.
    } catch (e) {
      if (mounted) setState(() => _errorMessage = _friendlyError(e));
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  String _friendlyError(Object e) {
    final text = e.toString();
    return text.isEmpty ? 'Sign-in failed. Please try again.' : text;
  }

  /// Runs after any successful sign-in (silent or interactive). Switches
  /// storage to this account's own partition, so data from other accounts
  /// on this device is never shown. If the account has no data here yet,
  /// its latest Drive backup (if any) is restored automatically. Then the
  /// user proceeds to the welcome screen (first ever sign-in on this device)
  /// or straight to the dashboard.
  Future<void> _afterSignedIn(GoogleSignInAccount account) async {
    if (!mounted) return;
    final storageManager = Provider.of<StorageManager>(context, listen: false);
    final productService = Provider.of<ProductServiceV2>(
      context,
      listen: false,
    );
    await storageManager.activateAccount(account.email);
    await storageManager.saveGooglePhotoUrl(account.photoUrl);

    final legacyCount = storageManager.unclaimedLegacyProductCount;
    if (legacyCount > 0 && await _isLocalDataEmpty(storageManager)) {
      if (await _askToClaimLegacyData(account.email, legacyCount)) {
        await storageManager.claimLegacyData();
      }
    }

    if (await _isLocalDataEmpty(storageManager)) {
      _dismissSplash();
      if (mounted) {
        setState(() {
          _isBusy = true;
          _statusMessage = 'Checking for existing backups...';
        });
      }
      try {
        final backups = await _backupService.listBackups();
        if (backups.isNotEmpty) {
          await _restoreLatest(backups.first);
        }
      } catch (e) {
        // Listing can legitimately fail (offline, Drive API hiccup, etc).
        // This must never block the user out of their own app - they can
        // always restore later from Settings > Google Drive Backup.
        AppLogger.warning('[SignInGate] Could not check for backups: $e');
      }
    }

    unawaited(productService.rescheduleReminders());

    final prefs = await SharedPreferences.getInstance();
    final welcomeAlreadyShown = prefs.getBool(_welcomeShownPrefKey) ?? false;
    if (!welcomeAlreadyShown) {
      await prefs.setBool(_welcomeShownPrefKey, true);
      _goToWelcome(account);
    } else {
      _goToDashboard();
    }
  }

  Future<bool> _isLocalDataEmpty(StorageManager storageManager) async {
    final products = await storageManager.productRepo
        .getProducts(storageManager.userId)
        .first;
    return products.isEmpty;
  }

  /// Data saved before per-account storage isn't tied to any account, so
  /// the first account to sign in after the update is asked whether it's
  /// theirs. Declining leaves it for the next account to claim.
  Future<bool> _askToClaimLegacyData(String email, int count) async {
    _dismissSplash();
    if (!mounted) return false;
    return showConfirmSheet(
      context,
      icon: Icons.inventory_2_outlined,
      title: 'Existing data found',
      message:
          'This device has $count product${count == 1 ? '' : 's'} saved '
          'from an earlier sign-in. Does this data belong to $email?\n\n'
          'If not, it stays hidden and $email starts with its own data.',
      confirmLabel: 'Yes, it\'s mine',
      cancelLabel: 'Not mine',
      dismissible: false,
    );
  }

  Future<void> _restoreLatest(DriveBackupInfo latest) async {
    final cached = await _passphraseStorage.readPassphrase();
    String? passphrase = cached;
    if (passphrase == null || passphrase.isEmpty) {
      // No local copy (new device) - try the Drive-escrowed recovery key
      // before asking the user to type/paste anything.
      final escrowed = await _backupService.fetchEscrowedRecoveryKey();
      if (escrowed != null && escrowed.isNotEmpty) {
        await _passphraseStorage.savePassphrase(escrowed);
        passphrase = escrowed;
      }
    }
    if (passphrase == null || passphrase.isEmpty) {
      if (!mounted) return;
      final result = await showDialog<PassphraseEntryResult>(
        context: context,
        barrierDismissible: false,
        builder: (context) => const PassphraseDialog(),
      );
      if (result == null) return; // Cancelled - restore later from Settings.
      if (result.remember) {
        await _passphraseStorage.savePassphrase(result.passphrase);
      }
      passphrase = result.passphrase;
    }

    if (!mounted) return;
    setState(() {
      _isBusy = true;
      _statusMessage = 'Restoring your data...';
    });
    try {
      final result = await _backupService.restoreBackup(
        backup: latest,
        passphrase: passphrase,
        replaceExisting: false,
      );
      if (!mounted) return;
      SnackBarUtils.showSuccess(
        context,
        'Restored ${result.productsRestored} product(s).',
      );
    } catch (e) {
      if (!mounted) return;
      // Don't block app entry over a failed restore - surface it and let
      // the user retry from Settings whenever they're ready.
      SnackBarUtils.showError(
        context,
        'Restore skipped: ${_friendlyError(e)}. You can try again later '
        'from Settings > Google Drive Backup.',
      );
    }
  }

  void _goToDashboard() => _replaceWith(const DashboardScreen());

  void _goToWelcome(GoogleSignInAccount account) =>
      _replaceWith(WelcomeScreen(account: account));

  /// Straight from the launch splash (silent sign-in) the next screen
  /// appears instantly; after an interactive sign-in it animates in.
  void _replaceWith(Widget screen) {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      _checkingSilentSignIn
          ? PageRouteBuilder(
              transitionDuration: Duration.zero,
              pageBuilder: (_, _, _) => screen,
            )
          : MaterialPageRoute(builder: (_) => screen),
    );
    _dismissSplash();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (_checkingSilentSignIn) {
      // Normally hidden behind the native splash; only seen while a
      // returning user's data is being looked up / restored.
      return Scaffold(
        backgroundColor: isDark
            ? AppColors.backgroundDark
            : AppColors.background,
        body: _statusMessage == null
            ? null
            : Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 16),
                    Text(
                      _statusMessage!,
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark
                            ? AppColors.textSecondaryDark
                            : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
      );
    }

    final scheme = Theme.of(context).colorScheme;
    final muted = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondary;
    final mutedStyle = TextStyle(fontSize: 12, color: muted, height: 1.4);

    return Scaffold(
      backgroundColor: isDark ? AppColors.backgroundDark : AppColors.background,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isDark
                ? [
                    AppColors.primary.withValues(alpha: 0.16),
                    AppColors.backgroundDark,
                    AppColors.backgroundDark,
                  ]
                : const [Color(0xFFEEF2FF), Colors.white, Color(0xFFF8FAFC)],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 28),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 52,
                ),
                child: IntrinsicHeight(
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF10B981,
                          ).withValues(alpha: isDark ? 0.18 : 0.14),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'PRIVATE & ENCRYPTED VAULT',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            color: isDark
                                ? const Color(0xFF6EE7B7)
                                : const Color(0xFF047857),
                          ),
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(height: 24),
                      const _FloatingAppIcon(),
                      const SizedBox(height: 30),
                      Text(
                        'Welcome to Warrio Tracker',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 28,
                          height: 1.2,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.6,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 300),
                        child: Text(
                          'Sign in to keep your warranties and receipts '
                          'securely backed up to your own Google Drive.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.55,
                            color: muted,
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isDark
                                ? Colors.white12
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.lock_outline_rounded,
                              size: 16,
                              color: Color(0xFF059669),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                'Stored locally on device · Encrypted Drive '
                                'backup',
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Spacer(),
                      if (_errorMessage != null) ...[
                        Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.error),
                        ),
                        const SizedBox(height: 14),
                      ],
                      _ContinueWithGoogleButton(
                        isDark: isDark,
                        isBusy: _isBusy,
                        busyLabel: _statusMessage,
                        onPressed: _signIn,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Warrio only accesses the encrypted backup files it '
                        'creates in your Google Drive.',
                        textAlign: TextAlign.center,
                        style: mutedStyle.copyWith(fontSize: 11),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          Text(
                            'By continuing, you agree to the ',
                            style: mutedStyle,
                          ),
                          _PolicyLink(
                            label: 'Terms and Conditions',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const TermsOfServiceScreen(),
                              ),
                            ),
                          ),
                          Text(' and acknowledge the ', style: mutedStyle),
                          _PolicyLink(
                            label: 'Privacy policy',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => const PrivacyPolicyScreen(),
                              ),
                            ),
                          ),
                          Text('.', style: mutedStyle),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PolicyLink extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _PolicyLink({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Text(
        label,
        style: AppTextStyles.linkText.copyWith(
          fontSize: 12,
          decoration: TextDecoration.underline,
        ),
      ),
    );
  }
}

/// The Warrio Tracker app icon, gently bobbing up and down.
class _FloatingAppIcon extends StatefulWidget {
  const _FloatingAppIcon();

  @override
  State<_FloatingAppIcon> createState() => _FloatingAppIconState();
}

class _FloatingAppIconState extends State<_FloatingAppIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3500),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The icon PNG (432px) has a dark ring around its white rounded tile
    // (x 47-384, y 43-388); show only the tile.
    const scale = 112 / 338;
    final tile = Container(
      width: 112,
      height: 346 * scale,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.22),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: OverflowBox(
          alignment: Alignment.topLeft,
          minWidth: 0,
          minHeight: 0,
          maxWidth: double.infinity,
          maxHeight: double.infinity,
          child: Transform.translate(
            offset: const Offset(-47 * scale, -43 * scale),
            child: Image.asset(
              'assets/images/warrio_logo.png',
              width: 432 * scale,
              height: 432 * scale,
            ),
          ),
        ),
      ),
    );
    return AnimatedBuilder(
      animation: _controller,
      child: tile,
      builder: (context, child) => Transform.translate(
        offset: Offset(
          0,
          -4 * (0.5 - 0.5 * math.cos(_controller.value * 2 * math.pi)),
        ),
        child: child,
      ),
    );
  }
}

/// White rounded "Continue with Google" button with the four-colour
/// Google "G" mark.
class _ContinueWithGoogleButton extends StatelessWidget {
  final bool isDark;
  final bool isBusy;

  /// Progress text shown in place of the label while busy, so status
  /// updates never change the layout above the button.
  final String? busyLabel;
  final VoidCallback onPressed;

  const _ContinueWithGoogleButton({
    required this.isDark,
    required this.isBusy,
    this.busyLabel,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFFE2E8F0).withValues(alpha: 0.9),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      child: Material(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: isBusy ? null : onPressed,
          child: Container(
            height: 54,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (isBusy)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CustomPaint(painter: _GoogleMarkPainter()),
                  ),
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    isBusy
                        ? (busyLabel ?? 'Signing in with Google...')
                        : 'Continue with Google',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF1E293B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints the Google "G" from four coloured arcs plus the blue crossbar,
/// avoiding the need for an SVG dependency or bundled asset.
class _GoogleMarkPainter extends CustomPainter {
  const _GoogleMarkPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = size.width * 0.2;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: (size.width - stroke) / 2,
    );
    Paint arc(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    double rad(double deg) => deg * math.pi / 180;

    canvas.drawArc(rect, rad(0), rad(45), false, arc(const Color(0xFF4285F4)));
    canvas.drawArc(rect, rad(45), rad(95), false, arc(const Color(0xFF34A853)));
    canvas.drawArc(
      rect,
      rad(140),
      rad(80),
      false,
      arc(const Color(0xFFFBBC05)),
    );
    canvas.drawArc(
      rect,
      rad(220),
      rad(95),
      false,
      arc(const Color(0xFFEA4335)),
    );
    canvas.drawRect(
      Rect.fromLTWH(
        size.width / 2,
        size.height / 2 - stroke / 2,
        size.width / 2,
        stroke,
      ),
      Paint()..color = const Color(0xFF4285F4),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
