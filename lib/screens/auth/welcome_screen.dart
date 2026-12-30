import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../main.dart' show navigatorKey;
import '../../utils/app_colors.dart';
import '../dashboard/dashboard_screen.dart';
import '../onboarding/onboarding_screen.dart';

const _emerald = Color(0xFF059669);

/// Shown exactly once, right after the very first successful Google
/// sign-in on this device (tracked by [GoogleSignInGateScreen] via a
/// `has_shown_welcome_screen` flag in SharedPreferences). Never shown
/// again afterwards, even across sign-outs/sign-ins with other accounts.
class WelcomeScreen extends StatelessWidget {
  final GoogleSignInAccount account;

  const WelcomeScreen({super.key, required this.account});

  void _getStarted() {
    // Uses the app-wide navigatorKey (rather than this screen's own
    // context) so the follow-up navigation inside onComplete below still
    // works correctly after this screen has already been replaced.
    navigatorKey.currentState?.pushReplacement(
      MaterialPageRoute(
        builder: (_) => OnboardingScreen(
          onComplete: () {
            navigatorKey.currentState?.pushReplacement(
              MaterialPageRoute(builder: (_) => const DashboardScreen()),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final scheme = Theme.of(context).colorScheme;
    final muted = isDark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondary;
    final name = account.displayName?.split(' ').first ?? 'there';

    return Scaffold(
      backgroundColor: isDark ? AppColors.backgroundDark : Colors.white,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(28, 20, 28, 28),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: constraints.maxHeight - 48,
              ),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Spacer(),
                    Center(child: _buildAvatar(isDark)),
                    const SizedBox(height: 24),
                    Text(
                      'Welcome, $name!',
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
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: "You're signed in as "),
                          TextSpan(
                            text: account.email,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                          const TextSpan(
                            text:
                                '. Your warranties and receipts will now be '
                                'encrypted and backed up to your own Google '
                                'Drive.',
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.55,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 28),
                    _buildBackupCard(isDark),
                    const SizedBox(height: 24),
                    const Spacer(),
                    _PrimaryButton(
                      label: 'Get Started',
                      onPressed: _getStarted,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(bool isDark) {
    final photoUrl = account.photoUrl;
    if (photoUrl == null) {
      return Container(
        width: 96,
        height: 96,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _emerald.withValues(alpha: isDark ? 0.18 : 0.08),
          border: Border.all(color: _emerald.withValues(alpha: 0.2), width: 4),
        ),
        child: const Icon(Icons.check_rounded, size: 44, color: _emerald),
      );
    }
    return SizedBox(
      width: 96,
      height: 96,
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.15),
                width: 4,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: CircleAvatar(
              radius: 44,
              backgroundColor: AppColors.primary.withValues(alpha: 0.15),
              backgroundImage: NetworkImage(photoUrl),
            ),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF10B981),
                border: Border.all(
                  color: isDark ? AppColors.backgroundDark : Colors.white,
                  width: 2,
                ),
              ),
              child: const Icon(
                Icons.check_rounded,
                size: 16,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBackupCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _emerald.withValues(alpha: isDark ? 0.14 : 0.06),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _emerald.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: _emerald,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              Icons.verified_user_outlined,
              size: 20,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Google Drive Backup Ready',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: isDark
                        ? const Color(0xFFA7F3D0)
                        : const Color(0xFF022C22),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'End-to-end encrypted vault initialized',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark
                        ? const Color(0xFF6EE7B7)
                        : const Color(0xFF065F46),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback onPressed;

  const _PrimaryButton({required this.label, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.25),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
