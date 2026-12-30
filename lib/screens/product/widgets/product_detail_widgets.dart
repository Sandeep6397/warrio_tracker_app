import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/product_model.dart';
import '../../../models/warranty_model.dart';
import '../../../models/warranty_status.dart';
import '../../../utils/app_colors.dart';
import '../../../widgets/app_image.dart';

final DateFormat _dateFmt = DateFormat('MMM d, y');

BoxDecoration detailCardDecoration(BuildContext context, {Color? border}) {
  final scheme = Theme.of(context).colorScheme;
  return BoxDecoration(
    color: Theme.of(context).cardColor,
    borderRadius: BorderRadius.circular(24),
    border: Border.all(color: border ?? scheme.outline.withValues(alpha: 0.14)),
    boxShadow: [
      BoxShadow(
        color: Colors.black.withValues(alpha: 0.04),
        blurRadius: 10,
        offset: const Offset(0, 2),
      ),
    ],
  );
}

/// Rounded-square button for the top bar. Shows a label when [label] is set.
class NavSquareButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final String tooltip;
  final String? label;
  final Color? foreground;
  final Color? background;

  const NavSquareButton({
    super.key,
    required this.icon,
    required this.onPressed,
    required this.tooltip,
    this.label,
    this.foreground,
    this.background,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = foreground ?? scheme.onSurface;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: background ?? scheme.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onPressed,
          child: Container(
            height: 38,
            constraints: const BoxConstraints(minWidth: 38),
            padding: EdgeInsets.symmetric(horizontal: label != null ? 10 : 0),
            alignment: Alignment.center,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: label != null ? 15 : 19, color: fg),
                if (label != null) ...[
                  const SizedBox(width: 4),
                  Text(
                    label!,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A viewable file shown in the product card's attachment grid.
class DetailAttachment {
  final String label;
  final String url;
  final bool isPhoto;

  const DetailAttachment({
    required this.label,
    required this.url,
    this.isPhoto = false,
  });

  bool get isPdf => url.toLowerCase().split('?').first.endsWith('.pdf');
}

/// Product summary card: photo, brand/category badge, name, store and
/// purchase date, model/serial strip, description and attachments.
class ProductHeroCard extends StatelessWidget {
  final Product product;
  final List<DetailAttachment> attachments;
  final ValueChanged<String> onOpenFile;

  const ProductHeroCard({
    super.key,
    required this.product,
    required this.attachments,
    required this.onOpenFile,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final category = product.category;
    final hasImage = product.productImageUrl != null;
    final badge = [
      if (product.brand != null && product.brand!.isNotEmpty) product.brand!,
      category.displayName,
    ].join(' • ');
    final hasSeller = product.seller != null && product.seller!.isNotEmpty;

    Widget fallbackIcon() => Container(
      color: category.color.withValues(alpha: 0.12),
      alignment: Alignment.center,
      child: Icon(category.icon, size: 34, color: category.color),
    );

    final idRows = <(String, String)>[
      if (product.model != null && product.model!.isNotEmpty)
        ('Model', product.model!),
      if (product.serialNumber != null && product.serialNumber!.isNotEmpty)
        ('Serial', product.serialNumber!),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: detailCardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: hasImage
                    ? () => onOpenFile(product.productImageUrl!)
                    : null,
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: scheme.outline.withValues(alpha: 0.15),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (hasImage)
                        AppImage(
                          imageUrl: product.productImageUrl!,
                          width: 80,
                          height: 80,
                          fit: BoxFit.cover,
                          placeholder: (_, __) => fallbackIcon(),
                          errorWidget: (_, __, ___) => fallbackIcon(),
                        )
                      else
                        fallbackIcon(),
                      if (hasImage)
                        Positioned(
                          right: 4,
                          bottom: 4,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Icon(
                              Icons.open_in_full_rounded,
                              size: 11,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Text(
                        badge.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? AppColors.primaryLight
                              : AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Icon(
                          hasSeller
                              ? Icons.storefront_rounded
                              : Icons.calendar_today_rounded,
                          size: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            [
                              if (hasSeller) product.seller!,
                              _dateFmt.format(product.purchaseDate),
                            ].join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),

          for (final (label, value) in idRows) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: scheme.onSurface.withValues(alpha: 0.035),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: scheme.outline.withValues(alpha: 0.12),
                ),
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 52,
                    child: Text(
                      label.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: SelectableText(
                      value,
                      maxLines: 1,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if (product.description != null &&
              product.description!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              product.description!.trim(),
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],

          if (attachments.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              'ATTACHMENTS & RECEIPTS',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, c) {
                final w = (c.maxWidth - 8) / 2;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final a in attachments)
                      SizedBox(
                        width: w,
                        child: _AttachmentTile(
                          attachment: a,
                          onTap: () => onOpenFile(a.url),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _AttachmentTile extends StatelessWidget {
  final DetailAttachment attachment;
  final VoidCallback onTap;

  const _AttachmentTile({required this.attachment, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final Color tint;
    final IconData icon;
    final String tag;
    if (attachment.isPhoto) {
      tint = AppColors.primary;
      icon = Icons.image_outlined;
      tag = 'PHOTO';
    } else if (attachment.isPdf) {
      tint = AppColors.error;
      icon = Icons.picture_as_pdf_outlined;
      tag = 'PDF';
    } else {
      tint = AppColors.success;
      icon = Icons.receipt_long_outlined;
      tag = 'IMAGE';
    }

    return Material(
      color: scheme.onSurface.withValues(alpha: 0.03),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: scheme.outline.withValues(alpha: 0.15)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 17, color: tint),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      attachment.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: tint.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        tag,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: tint,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.open_in_full_rounded,
                size: 14,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Section title with an optional count badge and trailing action.
class DetailSectionHeader extends StatelessWidget {
  final String title;
  final int? count;
  final Widget? trailing;
  final IconData? icon;

  const DetailSectionHeader({
    super.key,
    required this.title,
    this.count,
    this.trailing,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        if (icon != null) ...[
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: AppColors.primary),
          ),
          const SizedBox(width: 8),
        ],
        Text(
          title,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: scheme.onSurface,
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: scheme.onSurface.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
        const Spacer(),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Solid high-contrast pill button (e.g. "+ Add Warranty").
class SolidPillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  const SolidPillButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.onSurface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: AppColors.success),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.surface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Soft tinted pill button (e.g. "+ Add Note").
class TintPillButton extends StatelessWidget {
  final IconData? icon;
  final String label;
  final VoidCallback onPressed;
  final Color color;
  final bool filled;

  const TintPillButton({
    super.key,
    this.icon,
    required this.label,
    required this.onPressed,
    required this.color,
    this.filled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: filled ? color.withValues(alpha: 0.10) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 14, color: color),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Placeholder card shown when a product has no warranties.
class EmptyWarrantyCard extends StatelessWidget {
  final VoidCallback onAdd;

  const EmptyWarrantyCard({super.key, required this.onAdd});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: detailCardDecoration(
        context,
        border: scheme.outline.withValues(alpha: 0.3),
      ),
      child: Column(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: scheme.onSurface.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              Icons.gpp_maybe_outlined,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'No warranties attached yet',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Add a manufacturer or extended warranty to track expiration.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          SolidPillButton(
            icon: Icons.add_rounded,
            label: 'Add First Warranty',
            onPressed: onAdd,
          ),
        ],
      ),
    );
  }
}

/// Warranty card: title/provider + status pill, countdown, coverage timeline,
/// contextual banner, extend shortcut, note and a 4-action toolbar.
class WarrantyDetailCard extends StatelessWidget {
  final Warranty warranty;
  final VoidCallback? onViewReceipt;
  final VoidCallback onExport;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onExtend;

  const WarrantyDetailCard({
    super.key,
    required this.warranty,
    required this.onViewReceipt,
    required this.onExport,
    required this.onEdit,
    required this.onDelete,
    required this.onExtend,
  });

  String get _statusLabel {
    switch (warranty.status) {
      case WarrantyStatus.active:
        return 'Active';
      case WarrantyStatus.expiring:
        return 'Expiring Soon';
      case WarrantyStatus.critical:
        return 'Expiring Very Soon';
      case WarrantyStatus.expired:
        return 'Expired';
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final status = warranty.status;
    final expired = warranty.isExpired;
    final days = warranty.daysRemaining;
    final color = expired ? AppColors.error : status.colorOf(context);
    final barColor = expired
        ? scheme.onSurfaceVariant
        : status.colorOf(context);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final start = DateTime(
      warranty.startDate.year,
      warranty.startDate.month,
      warranty.startDate.day,
    );
    final end = DateTime(
      warranty.endDate.year,
      warranty.endDate.month,
      warranty.endDate.day,
    );
    final totalDays = end.difference(start).inDays;
    final double elapsed = expired
        ? 1.0
        : totalDays <= 0
        ? 0.0
        : (today.difference(start).inDays / totalDays).clamp(0.0, 1.0);

    final String daysText;
    if (expired) {
      daysText = days == 0 ? 'Expires today' : 'Expired ${-days}d ago';
    } else {
      daysText = '$days Day${days == 1 ? '' : 's'} Left';
    }

    final cardBg = Theme.of(context).cardColor;
    final warn = warranty.isCritical;
    final provider = warranty.provider;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration:
          detailCardDecoration(
            context,
            border: warn
                ? color.withValues(alpha: 0.55)
                : scheme.outline.withValues(alpha: 0.14),
          ).copyWith(
            gradient: warn
                ? LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, 0.45],
                    colors: [
                      Color.alphaBlend(color.withValues(alpha: 0.08), cardBg),
                      cardBg,
                    ],
                  )
                : null,
            color: expired
                ? Color.alphaBlend(
                    scheme.onSurface.withValues(alpha: 0.025),
                    cardBg,
                  )
                : cardBg,
          ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title, provider, status
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      warranty.type.toLowerCase().contains('warranty')
                          ? warranty.type
                          : '${warranty.type} Warranty',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    if (provider != null && provider.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        provider,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: color.withValues(alpha: 0.3)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _statusLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Countdown + end date
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text(
                  daysText,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
              Text.rich(
                TextSpan(
                  text: expired ? 'Ended ' : 'Ends ',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                  children: [
                    TextSpan(
                      text: _dateFmt.format(warranty.endDate),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Coverage timeline
          _TimelineBar(fraction: elapsed, color: barColor),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Start: ${_dateFmt.format(warranty.startDate)}',
                  style: _tinyStyle(scheme),
                ),
              ),
              Text(
                'Today',
                style: _tinyStyle(scheme).copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              Expanded(
                child: Text(
                  'End: ${_dateFmt.format(warranty.endDate)}',
                  textAlign: TextAlign.right,
                  style: _tinyStyle(scheme),
                ),
              ),
            ],
          ),

          // Contextual banner
          if (warn || expired) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.09),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: color.withValues(alpha: 0.25)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    expired
                        ? Icons.gpp_bad_outlined
                        : Icons.error_outline_rounded,
                    size: 16,
                    color: color,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: scheme.onSurface,
                        ),
                        children: expired
                            ? [
                                const TextSpan(
                                  text: 'Coverage ended: ',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                const TextSpan(text: 'This plan expired on '),
                                TextSpan(
                                  text: _dateFmt.format(warranty.endDate),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const TextSpan(text: '.'),
                              ]
                            : [
                                const TextSpan(
                                  text: 'Expiring soon: ',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                const TextSpan(
                                  text:
                                      'Inspect the product and raise any '
                                      'claims before ',
                                ),
                                TextSpan(
                                  text: _dateFmt.format(warranty.endDate),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const TextSpan(text: '.'),
                              ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Extend shortcut
          if (warn) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: onExtend,
                icon: const Icon(Icons.bolt_rounded, size: 16),
                label: const Text('Extend Warranty'),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.warning,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  minimumSize: const Size(0, 38),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],

          // Warranty note
          if (warranty.notes != null && warranty.notes!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: scheme.onSurface.withValues(alpha: 0.035),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: scheme.outline.withValues(alpha: 0.12),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.task_outlined,
                    size: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      warranty.notes!,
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

          // Toolbar
          const SizedBox(height: 12),
          Divider(height: 1, color: scheme.outline.withValues(alpha: 0.12)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _ToolbarButton(
                  icon: Icons.receipt_long_outlined,
                  label: 'Receipt',
                  onTap: onViewReceipt,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _ToolbarButton(
                  icon: Icons.ios_share_rounded,
                  label: 'Export',
                  onTap: onExport,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _ToolbarButton(
                  icon: Icons.edit_outlined,
                  label: 'Edit',
                  onTap: onEdit,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _ToolbarButton(
                  icon: Icons.delete_outline_rounded,
                  label: 'Delete',
                  onTap: onDelete,
                  color: scheme.error,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  TextStyle _tinyStyle(ColorScheme scheme) => TextStyle(
    fontSize: 10,
    fontWeight: FontWeight.w500,
    color: scheme.onSurfaceVariant,
  );
}

class _TimelineBar extends StatelessWidget {
  final double fraction;
  final Color color;

  const _TimelineBar({required this.fraction, required this.color});

  @override
  Widget build(BuildContext context) {
    const marker = 12.0;
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final left = (width * fraction - marker / 2).clamp(0.0, width - marker);
        return SizedBox(
          height: marker + 4,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Container(
                height: 8,
                decoration: BoxDecoration(
                  color: scheme.onSurface.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              Container(
                height: 8,
                width: width * fraction,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              Positioned(
                left: left,
                child: Container(
                  width: marker,
                  height: marker,
                  decoration: BoxDecoration(
                    color: color,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Theme.of(context).cardColor,
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.3),
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ToolbarButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;

  const _ToolbarButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onTap != null;
    final fg = (color ?? scheme.onSurface).withValues(
      alpha: enabled ? 0.85 : 0.3,
    );
    return Material(
      color: scheme.onSurface.withValues(alpha: 0.04),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, color: fg),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
