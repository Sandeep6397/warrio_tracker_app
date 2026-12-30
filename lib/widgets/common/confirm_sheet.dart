import 'package:flutter/material.dart';
import '../../models/product_model.dart';
import '../../utils/app_colors.dart';

/// Small record shown inside a confirmation (e.g. the warranty being deleted).
class ConfirmSummary {
  final String title;
  final String? subtitle;
  final String? badge;
  final Color? badgeColor;

  const ConfirmSummary({
    required this.title,
    this.subtitle,
    this.badge,
    this.badgeColor,
  });
}

const productDeleteConsequences = [
  'All warranty timelines and notes will be erased.',
  'Product photo and receipts saved on this device cannot be recovered.',
  'Scheduled expiry reminders will be cancelled.',
];

/// e.g. "Sony WH-1000XM5 · 2 Warranties · 1 Receipt"
String productDeleteSummary(Product product) {
  final w = product.warranties.length;
  final r = product.warranties
      .where((x) => (x.receiptImageUrl ?? '').isNotEmpty)
      .length;
  return '${product.name} · $w Warrant${w == 1 ? 'y' : 'ies'}'
      ' · $r Receipt${r == 1 ? '' : 's'}';
}

/// Bottom-sheet confirmation used for every yes/no prompt in the app.
/// Resolves to true only when the confirm button is tapped.
///
/// [permanent] switches to the high-friction layout: a floating card with a
/// "Permanent Action" pill, close button, [chipText] and [consequences].
Future<bool> showConfirmSheet(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  IconData icon = Icons.help_outline_rounded,
  bool destructive = false,
  Color? accent,
  bool stacked = false,
  bool dismissible = true,
  ConfirmSummary? summary,
  List<String> consequences = const [],
  bool permanent = false,
  String? chipText,
  IconData? chipIcon,
}) async {
  final result = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    isDismissible: dismissible,
    enableDrag: dismissible,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0xFF0F172A).withValues(alpha: 0.55),
    builder: (context) => ConfirmSheet(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      icon: icon,
      color: accent ?? (destructive ? AppColors.error : AppColors.primary),
      stacked: stacked,
      summary: summary,
      consequences: consequences,
      permanent: permanent,
      chipText: chipText,
      chipIcon: chipIcon,
    ),
  );
  return result == true;
}

enum ConfirmChoice { cancel, primary, secondary }

/// Same sheet with an extra option, for prompts with two distinct actions.
Future<ConfirmChoice> showConfirmChoiceSheet(
  BuildContext context, {
  required String title,
  required String message,
  required String primaryLabel,
  required String secondaryLabel,
  String cancelLabel = 'Cancel',
  IconData icon = Icons.help_outline_rounded,
  bool primaryDestructive = false,
}) async {
  final result = await showModalBottomSheet<Object>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0xFF0F172A).withValues(alpha: 0.55),
    builder: (context) => ConfirmSheet(
      title: title,
      message: message,
      confirmLabel: primaryLabel,
      cancelLabel: cancelLabel,
      secondaryLabel: secondaryLabel,
      icon: icon,
      color: primaryDestructive ? AppColors.error : AppColors.primary,
      stacked: true,
    ),
  );
  if (result == true) return ConfirmChoice.primary;
  if (result == ConfirmChoice.secondary) return ConfirmChoice.secondary;
  return ConfirmChoice.cancel;
}

class ConfirmSheet extends StatelessWidget {
  final String title;
  final String message;
  final String confirmLabel;
  final String cancelLabel;
  final IconData icon;
  final Color color;
  final bool stacked;
  final String? secondaryLabel;
  final ConfirmSummary? summary;
  final List<String> consequences;
  final bool permanent;
  final String? chipText;
  final IconData? chipIcon;

  const ConfirmSheet({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.icon,
    required this.color,
    this.stacked = false,
    this.secondaryLabel,
    this.summary,
    this.consequences = const [],
    this.permanent = false,
    this.chipText,
    this.chipIcon,
  });

  static const _buttonText = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w700,
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final mutedFill = scheme.onSurface.withValues(alpha: isDark ? 0.08 : 0.05);
    final hairline = scheme.outline.withValues(alpha: 0.18);

    Widget button({
      required String label,
      required Object result,
      required Color background,
      required Color foreground,
    }) {
      return SizedBox(
        height: 46,
        child: TextButton(
          onPressed: () => Navigator.pop(context, result),
          style: TextButton.styleFrom(
            backgroundColor: background,
            foregroundColor: foreground,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            textStyle: _buttonText,
          ),
          child: Text(label, textAlign: TextAlign.center),
        ),
      );
    }

    final confirm = button(
      label: confirmLabel,
      result: true,
      background: color,
      foreground: Colors.white,
    );
    final cancel = button(
      label: cancelLabel,
      result: false,
      background: scheme.onSurface.withValues(alpha: isDark ? 0.1 : 0.07),
      foreground: scheme.onSurface,
    );
    final secondary = secondaryLabel == null
        ? null
        : button(
            label: secondaryLabel!,
            result: ConfirmChoice.secondary,
            background: AppColors.error.withValues(alpha: 0.1),
            foreground: AppColors.error,
          );

    final titleStyle = TextStyle(
      fontSize: 16,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.2,
      color: scheme.onSurface,
    );
    final messageStyle = TextStyle(
      fontSize: 13,
      height: 1.45,
      color: scheme.onSurfaceVariant,
    );

    final header = permanent
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _Pill(
                    icon: Icons.warning_amber_rounded,
                    label: 'PERMANENT ACTION',
                    color: color,
                  ),
                  const Spacer(),
                  InkResponse(
                    onTap: () => Navigator.pop(context, false),
                    radius: 20,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: mutedFill,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(title, style: titleStyle),
              if (chipText != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: mutedFill,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: hairline),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        chipIcon ?? icon,
                        size: 15,
                        color: AppColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          chipText!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (message.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(message, style: messageStyle),
              ],
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: color.withValues(alpha: 0.18)),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 2),
                    Text(title, style: titleStyle),
                    const SizedBox(height: 4),
                    Text(message, style: messageStyle),
                  ],
                ),
              ),
            ],
          );

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!permanent) ...[
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outline.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
          const SizedBox(height: 18),
        ],
        header,
        if (summary != null) ...[
          const SizedBox(height: 16),
          _SummaryCard(summary: summary!, fill: mutedFill, border: hairline),
        ],
        if (consequences.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.12 : 0.06),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withValues(alpha: 0.15)),
            ),
            child: Column(
              children: [
                for (var i = 0; i < consequences.length; i++)
                  Padding(
                    padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Icon(
                            Icons.cancel_outlined,
                            size: 15,
                            color: color,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            consequences[i],
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.4,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        if (stacked) ...[
          confirm,
          const SizedBox(height: 8),
          if (secondary != null) ...[secondary, const SizedBox(height: 8)],
          cancel,
        ] else
          Row(
            children: [
              Expanded(child: cancel),
              const SizedBox(width: 10),
              Expanded(child: confirm),
            ],
          ),
      ],
    );

    if (permanent) {
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(30),
              border: Border.all(color: hairline),
            ),
            child: body,
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border(top: BorderSide(color: hairline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: body,
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _Pill({required this.icon, required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final ConfirmSummary summary;
  final Color fill;
  final Color border;

  const _SummaryCard({
    required this.summary,
    required this.fill,
    required this.border,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final badgeColor = summary.badgeColor ?? AppColors.success;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  summary.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
                if (summary.subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    summary.subtitle!,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (summary.badge != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: badgeColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: badgeColor.withValues(alpha: 0.3)),
              ),
              child: Text(
                summary.badge!,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: badgeColor,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
