import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../utils/app_colors.dart';
import '../../utils/snackbar_utils.dart';
import '../../widgets/common/subpage_header.dart';
import '../policies/privacy_policy_screen.dart';
import '../policies/terms_of_service_screen.dart';

/// "About Application" screen opened from Settings.
class AboutScreen extends StatefulWidget {
  const AboutScreen({super.key});

  @override
  State<AboutScreen> createState() => _AboutScreenState();
}

class _AboutScreenState extends State<AboutScreen> {
  String? _version;

  @override
  void initState() {
    super.initState();
    PackageInfo.fromPlatform().then((info) {
      if (!mounted) return;
      setState(() {
        _version = info.buildNumber.isEmpty
            ? info.version
            : '${info.version} (Build ${info.buildNumber})';
      });
    });
  }

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  Color get _accent => _isDark ? AppColors.accentOnDark : AppColors.primary;
  Color get _accentBg => _accent.withValues(alpha: _isDark ? 0.16 : 0.08);
  Color get _emerald => _isDark ? AppColors.successDark : AppColors.success;
  Color get _sub =>
      _isDark ? AppColors.textSecondaryDark : AppColors.textSecondary;

  BoxDecoration get _cardDecoration => BoxDecoration(
    color: Theme.of(context).cardColor,
    borderRadius: BorderRadius.circular(24),
    border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
  );

  Future<void> _copyVersion() async {
    final version = _version;
    if (version == null) return;
    final text = 'Warrio Tracker v$version';
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) SnackBarUtils.showSuccess(context, 'Copied: $text');
  }

  void _open(Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            const SubpageHeader(title: 'About Application'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                children: [
                  _buildHero(),
                  const SizedBox(height: 14),
                  _buildHighlights(),
                  const SizedBox(height: 14),
                  _buildLinks(),
                  const SizedBox(height: 18),
                  Text(
                    'Crafted with care for effortless warranty tracking · '
                    '© 2026 Warrio',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogo() {
    // The icon PNG (432px) has a dark ring around its white rounded tile
    // (x 47-384, y 43-388); show only the tile.
    const size = 84.0;
    const scale = size / 338;
    return Container(
      width: size,
      height: 346 * scale,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.22),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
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
  }

  Widget _buildHero() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: _cardDecoration,
      child: Column(
        children: [
          _buildLogo(),
          const SizedBox(height: 16),
          Text(
            'Warrio Tracker',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Private warranty vault, receipt organizer & expiry reminder '
            'companion.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, height: 1.45, color: _sub),
          ),
          const SizedBox(height: 16),
          Semantics(
            button: true,
            label: 'Copy version info',
            child: Material(
              color: _accentBg,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: _copyVersion,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Version ${_version ?? '...'}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: _accent,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.copy_rounded,
                        size: 14,
                        color: _accent.withValues(alpha: 0.8),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _highlight({
    required IconData icon,
    required Color color,
    required String title,
    required String body,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, size: 17, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                body,
                style: TextStyle(fontSize: 11, height: 1.45, color: _sub),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHighlights() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'HOW WARRIO PROTECTS YOUR DATA',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 12),
          _highlight(
            icon: Icons.lock_outline_rounded,
            color: _emerald,
            title: 'Local-First & Zero-Knowledge Backup',
            body:
                'Your products and receipts live locally on your phone and '
                'are encrypted on-device before backing up to your personal '
                'Google Drive.',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          _highlight(
            icon: Icons.block_rounded,
            color: _accent,
            title: 'No Ads · No Data Selling',
            body:
                'Warrio never scans your receipts for advertising or shares '
                'purchase history with third parties.',
          ),
        ],
      ),
    );
  }

  Widget _buildLinks() {
    final scheme = Theme.of(context).colorScheme;
    final divider = Divider(
      height: 1,
      color: scheme.outlineVariant.withValues(alpha: 0.6),
    );

    Widget row(String label, {Widget? trailing, VoidCallback? onTap}) {
      return InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: onTap != null
                        ? FontWeight.w700
                        : FontWeight.w600,
                    color: onTap != null ? scheme.onSurface : _sub,
                  ),
                ),
              ),
              trailing ??
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: AppColors.textMuted,
                  ),
            ],
          ),
        ),
      );
    }

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: _cardDecoration,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            row(
              'Encryption Standard',
              trailing: Text(
                'AES-256-GCM',
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
            ),
            divider,
            row(
              'Privacy Policy',
              onTap: () => _open(const PrivacyPolicyScreen()),
            ),
            divider,
            row(
              'Terms of Service',
              onTap: () => _open(const TermsOfServiceScreen()),
            ),
          ],
        ),
      ),
    );
  }
}
