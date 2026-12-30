import 'dart:io';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/feedback_service.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_logger.dart';
import '../../utils/snackbar_utils.dart';
import '../../widgets/common/confirm_sheet.dart';
import '../../widgets/common/subpage_header.dart';

/// Screen for users to send feedback (opens the email app pre-filled).
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _Option {
  final String id;
  final String emoji;
  final String label;
  const _Option(this.id, this.emoji, this.label);
}

const _moods = [
  _Option('Needs work', '😕', 'Needs work'),
  _Option('Good', '🙂', 'Good'),
  _Option('Love it', '🤩', 'Love it'),
];

const _topics = [
  _Option('Bug Report', '🐞', 'Bug Report'),
  _Option('Feature Request', '💡', 'Feature Idea'),
  _Option('Backup & Sync', '☁️', 'Drive Backup'),
  _Option('General', '💬', 'General'),
];

class _FeedbackScreenState extends State<FeedbackScreen> {
  static const _maxLength = 500;

  final _formKey = GlobalKey<FormState>();
  final _messageController = TextEditingController();
  bool _isSending = false;
  bool _sent = false;
  String _mood = 'Love it';
  String _topic = 'Feature Request';
  bool _includeDiagnostics = true;
  String? _versionLabel;

  @override
  void initState() {
    super.initState();
    _messageController.addListener(() => setState(() {}));
    PackageInfo.fromPlatform().then((info) {
      if (!mounted) return;
      setState(() {
        _versionLabel = info.buildNumber.isEmpty
            ? 'v${info.version}'
            : 'v${info.version} (Build ${info.buildNumber})';
      });
    });
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  String get _platform => Platform.isAndroid ? 'Android' : 'iOS';

  /// Sends feedback from the user's Gmail via the Gmail API. Falls back to
  /// opening the email app if permission is declined or sending fails.
  Future<void> _sendFeedback() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSending = true);

    final subject = 'Warrio Tracker Feedback - $_topic';
    String? body;
    try {
      body = await _buildBody();
      await FeedbackService().send(subject: subject, body: body);
      AppLogger.info('[Feedback] Sent via Gmail API');
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      AppLogger.error(
        '[Feedback] In-app send failed',
        data: {'error': e.toString()},
      );
      if (!mounted) return;
      setState(() => _isSending = false);
      final openApp = await showConfirmSheet(
        context,
        icon: Icons.mail_outline_rounded,
        title: "Couldn't send feedback",
        message: e is FeedbackPermissionDeniedException
            ? 'Permission to send email from your Google account was not '
                  'granted. Open your email app to send it instead?'
            : 'Something went wrong while sending. Open your email app to '
                  'send it instead?',
        confirmLabel: 'Open email app',
      );
      if (openApp == true && mounted) {
        await _openEmailApp(subject, body ?? await _buildBody());
      }
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  Future<String> _buildBody() async {
    final buffer = StringBuffer()
      ..writeln('Topic: $_topic')
      ..writeln('Experience: $_mood')
      ..writeln()
      ..writeln(_messageController.text.trim());

    if (_includeDiagnostics) {
      final packageInfo = await PackageInfo.fromPlatform();
      buffer
        ..writeln()
        ..writeln('---')
        ..writeln(
          'App Version: ${packageInfo.version} (${packageInfo.buildNumber})',
        )
        ..writeln('Platform: $_platform')
        ..writeln('OS Version: ${Platform.operatingSystemVersion}');
    }
    return buffer.toString();
  }

  Future<void> _openEmailApp(String subject, String body) async {
    final mailtoUrl = Uri.parse(
      'mailto:${FeedbackService.recipient}'
      '?subject=${Uri.encodeComponent(subject)}'
      '&body=${Uri.encodeComponent(body)}',
    );
    bool launched = false;
    try {
      launched = await launchUrl(
        mailtoUrl,
        mode: LaunchMode.externalApplication,
      );
    } catch (e) {
      AppLogger.error('[Feedback] launchUrl failed: $e');
    }
    if (!mounted) return;
    if (launched) {
      Navigator.pop(context);
    } else {
      SnackBarUtils.showError(
        context,
        'Unable to open email app. Please make sure you have an email app installed.',
      );
    }
  }

  // --- Styling helpers -----------------------------------------------------

  bool get _isDark => Theme.of(context).brightness == Brightness.dark;
  Color get _brand => _isDark ? AppColors.primaryOnDark : AppColors.primary;
  Color get _accent => _isDark ? AppColors.accentOnDark : AppColors.primary;
  Color get _accentBg => _accent.withValues(alpha: _isDark ? 0.16 : 0.08);
  Color get _sub =>
      _isDark ? AppColors.textSecondaryDark : AppColors.textSecondary;

  Widget _card({required Widget child, EdgeInsets? padding}) {
    return Container(
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: child,
    );
  }

  Widget _label(String text) => Text(
    text.toUpperCase(),
    style: const TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.8,
      color: AppColors.textMuted,
    ),
  );

  Widget _choice({
    required bool selected,
    required VoidCallback onTap,
    required Widget child,
    EdgeInsets padding = const EdgeInsets.symmetric(
      horizontal: 12,
      vertical: 10,
    ),
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? _accentBg : scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: selected ? _brand : Colors.transparent),
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  InputDecoration _inputDecoration(String hint) {
    final scheme = Theme.of(context).colorScheme;
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: c, width: w),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 12, color: AppColors.textTertiary),
      filled: true,
      fillColor: scheme.surfaceContainer,
      contentPadding: const EdgeInsets.all(14),
      counterText: '',
      border: border(scheme.outlineVariant),
      enabledBorder: border(scheme.outlineVariant),
      focusedBorder: border(_brand, 2),
      errorBorder: border(AppColors.error),
      focusedErrorBorder: border(AppColors.error, 2),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            const SubpageHeader(title: 'Send Feedback'),
            if (_sent)
              Expanded(child: _buildSuccess(scheme))
            else
              Expanded(
                child: GestureDetector(
                  onTap: () => FocusScope.of(context).unfocus(),
                  child: Form(
                    key: _formKey,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                      children: [
                        _buildIntro(scheme),
                        const SizedBox(height: 14),
                        _buildMood(),
                        const SizedBox(height: 14),
                        _buildTopic(scheme),
                        const SizedBox(height: 14),
                        _buildMessage(scheme),
                        const SizedBox(height: 14),
                        _buildDiagnostics(scheme),
                        const SizedBox(height: 18),
                        _buildSubmit(),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSuccess(ColorScheme scheme) {
    final emerald = _isDark ? AppColors.successDark : AppColors.success;
    final topicLabel = _topics.firstWhere((t) => t.id == _topic).label;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 40, 20, 32),
      children: [
        Center(
          child: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: emerald.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Icon(Icons.check_rounded, size: 42, color: emerald),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Feedback Sent!',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Thank you for helping improve Warrio Tracker. We read every note '
          'and use your feedback to prioritize updates.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, height: 1.5, color: _sub),
        ),
        const SizedBox(height: 24),
        _card(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _label('Submission summary'),
              const SizedBox(height: 4),
              Text(
                topicLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '"${_messageController.text.trim()}"',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11, color: _sub),
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Material(
          color: _brand,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() {
              _sent = false;
              _messageController.clear();
            }),
            child: const SizedBox(
              height: 52,
              child: Center(
                child: Text(
                  'Send Another Message',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIntro(ColorScheme scheme) {
    return _card(
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: _accentBg,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(
              Icons.chat_bubble_outline_rounded,
              size: 20,
              color: _accent,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Help shape Warrio',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Spotted an issue or have an idea? Send a note directly to '
                  'our team.',
                  style: TextStyle(fontSize: 11, height: 1.35, color: _sub),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMood() {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label("How's your experience so far?"),
          const SizedBox(height: 10),
          Row(
            children: [
              for (final m in _moods) ...[
                if (m != _moods.first) const SizedBox(width: 8),
                Expanded(
                  child: _choice(
                    selected: _mood == m.id,
                    onTap: () => setState(() => _mood = m.id),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      children: [
                        Text(m.emoji, style: const TextStyle(fontSize: 22)),
                        const SizedBox(height: 4),
                        Text(
                          m.label,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _mood == m.id ? _accent : _sub,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTopic(ColorScheme scheme) {
    Widget tile(_Option t) {
      final selected = _topic == t.id;
      return _choice(
        selected: selected,
        onTap: () => setState(() => _topic = t.id),
        child: Row(
          children: [
            Text(t.emoji, style: const TextStyle(fontSize: 14)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? _accent : scheme.onSurface,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('Topic'),
          const SizedBox(height: 10),
          for (var i = 0; i < _topics.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: tile(_topics[i])),
                const SizedBox(width: 8),
                Expanded(child: tile(_topics[i + 1])),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMessage(ColorScheme scheme) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _label('Your message')),
              Text(
                '${_messageController.text.length}/$_maxLength',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _messageController,
            minLines: 4,
            maxLines: 8,
            maxLength: _maxLength,
            textCapitalization: TextCapitalization.sentences,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: scheme.onSurface,
            ),
            decoration: _inputDecoration(
              'Tell us what happened, steps to reproduce, or what feature '
              'would make tracking warranties easier...',
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Please enter your feedback';
              }
              if (value.trim().length < 10) {
                return 'Please provide at least 10 characters';
              }
              return null;
            },
          ),
        ],
      ),
    );
  }

  Widget _buildDiagnostics(ColorScheme scheme) {
    final details = [?_versionLabel, _platform].join(' · ');
    return _card(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => setState(() => _includeDiagnostics = !_includeDiagnostics),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Include app & device diagnostics',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$details · No personal warranty data is ever shared',
                    style: TextStyle(fontSize: 11, height: 1.35, color: _sub),
                  ),
                ],
              ),
            ),
            Checkbox(
              value: _includeDiagnostics,
              activeColor: _brand,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
              onChanged: (v) => setState(() => _includeDiagnostics = v ?? true),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubmit() {
    return Opacity(
      opacity: _isSending ? 0.7 : 1,
      child: Material(
        color: _brand,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: _isSending ? null : _sendFeedback,
          child: SizedBox(
            height: 52,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _isSending
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(
                        Icons.send_rounded,
                        size: 18,
                        color: Colors.white,
                      ),
                const SizedBox(width: 8),
                Text(
                  _isSending ? 'Sending...' : 'Send Feedback',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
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
