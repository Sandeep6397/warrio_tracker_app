import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../utils/app_colors.dart';
import '../../models/product_model.dart';
import '../app_image.dart';

/// Compact product row used on the "All Products" tab.
class ProductListCard extends StatelessWidget {
  final Product product;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool selectMode;
  final bool selected;

  const ProductListCard({
    super.key,
    required this.product,
    this.onTap,
    this.onLongPress,
    this.selectMode = false,
    this.selected = false,
  });

  static const _expiredColor = Color(0xFFE11D48);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final warranty = product.primaryWarranty;
    final status = product.warrantyStatus;
    final isActive = warranty != null && !warranty.isExpired;
    final muted = scheme.onSurface.withValues(alpha: 0.55);
    final dateFormat = DateFormat('MMM d, y');

    double progress = 0;
    int totalDays = 1;
    if (isActive) {
      final s = warranty.startDate;
      final e = warranty.endDate;
      totalDays = DateTime(
        e.year,
        e.month,
        e.day,
      ).difference(DateTime(s.year, s.month, s.day)).inDays;
      if (totalDays <= 0) totalDays = 1;
      progress = (warranty.daysRemaining / totalDays).clamp(0.0, 1.0);
    }

    Widget trailing;
    Widget bottom;
    if (isActive) {
      final info = warranty.timeRemaining;
      final value = info['value'] as int;
      final unit = info['unit'] as String;
      final pct = (progress * 100).toInt();
      trailing = Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '$value'),
            if (unit == 'days')
              TextSpan(
                text: '/$totalDays',
                style: TextStyle(color: muted),
              ),
            TextSpan(text: ' $unit'),
          ],
        ),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: scheme.onSurface,
        ),
      );
      bottom = Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.only(top: 8),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: scheme.outline.withValues(alpha: 0.12)),
          ),
        ),
        child: Column(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 6,
                backgroundColor: scheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation(status.colorOf(context)),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  'Warranty $pct%',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: status.colorOf(context),
                  ),
                ),
                const Spacer(),
                Text(
                  'Expires ${dateFormat.format(warranty.endDate)}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: muted,
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    } else if (warranty != null) {
      trailing = _iconBadge(
        Icons.event_busy_outlined,
        _expiredColor,
        _expiredColor.withValues(alpha: 0.08),
        border: _expiredColor.withValues(alpha: 0.25),
      );
      bottom = _strip(
        context,
        'WARRANTY EXPIRED',
        color: _expiredColor,
        trailingText: dateFormat.format(warranty.endDate),
      );
    } else {
      trailing = _iconBadge(
        Icons.shield_outlined,
        muted,
        scheme.onSurface.withValues(alpha: 0.06),
      );
      bottom = _strip(context, 'NO WARRANTY ADDED', color: muted);
    }

    // Same status-coloured border/glow as the Warranties tab cards.
    final borderColor = selected
        ? AppColors.primary
        : warranty != null
        ? status.colorOf(context).withValues(alpha: 0.5)
        : scheme.outline.withValues(alpha: 0.18);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected
                ? Color.alphaBlend(
                    AppColors.primary.withValues(alpha: 0.05),
                    Theme.of(context).cardColor,
                  )
                : Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: borderColor,
              width: selected || warranty != null ? 1.5 : 1,
            ),
            boxShadow: [
              if (selected)
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.15),
                  spreadRadius: 2,
                )
              else if (warranty != null)
                BoxShadow(
                  color: status.colorOf(context).withValues(alpha: 0.16),
                  blurRadius: 22,
                  spreadRadius: -4,
                  offset: const Offset(0, 6),
                )
              else
                BoxShadow(
                  color: Theme.of(context).shadowColor.withValues(alpha: 0.04),
                  blurRadius: 3,
                  offset: const Offset(0, 1),
                ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  _thumbnail(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          product.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: scheme.onSurface,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          product.brand ?? product.category.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  trailing,
                  if (selectMode) ...[const SizedBox(width: 8), _tick(context)],
                ],
              ),
              bottom,
            ],
          ),
        ),
      ),
    );
  }

  Widget _thumbnail() {
    final fallback = Container(
      color: product.category.color.withValues(alpha: 0.14),
      alignment: Alignment.center,
      child: Icon(
        product.category.icon,
        size: 22,
        color: product.category.color,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: 48,
        height: 48,
        child: product.productImageUrl != null
            ? AppImage(
                imageUrl: product.productImageUrl!,
                width: 48,
                height: 48,
                fit: BoxFit.cover,
                placeholder: (_, __) => fallback,
                errorWidget: (_, __, ___) => fallback,
              )
            : fallback,
      ),
    );
  }

  Widget _iconBadge(IconData icon, Color fg, Color bg, {Color? border}) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9),
        border: border != null ? Border.all(color: border) : null,
      ),
      child: Icon(icon, size: 16, color: fg),
    );
  }

  Widget _strip(
    BuildContext context,
    String label, {
    required Color color,
    String? trailingText,
  }) {
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1,
              color: color,
            ),
          ),
          const Spacer(),
          if (trailingText != null)
            Text(
              trailingText,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: color.withValues(alpha: 0.8),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tick(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: selected ? AppColors.primary : Theme.of(context).cardColor,
        border: Border.all(
          color: selected
              ? AppColors.primary
              : Theme.of(context).colorScheme.outline.withValues(alpha: 0.4),
          width: 2,
        ),
      ),
      child: selected
          ? const Icon(Icons.check_rounded, size: 14, color: Colors.white)
          : null,
    );
  }
}
