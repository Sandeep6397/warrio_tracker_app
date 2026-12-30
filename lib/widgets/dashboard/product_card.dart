import 'package:flutter/material.dart';
import 'dart:math' as math;
import 'package:intl/intl.dart';
import '../../models/product_model.dart';
import '../app_image.dart';
import '../common/shimmer_loading.dart';

/// Product card for grid display with circular progress
class ProductCard extends StatelessWidget {
  final Product product;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const ProductCard({
    super.key,
    required this.product,
    this.onTap,
    this.onLongPress,
  });

  @override
  Widget build(BuildContext context) {
    final warranty = product.primaryWarranty;
    final status = product.warrantyStatus;
    final hasWarranty = warranty != null;
    final missingWarrantyColor = Theme.of(context).colorScheme.onSurfaceVariant;

    // Calculate progress percentage
    double progress = 0.0;
    int daysRemaining = 0;
    int totalDays = 365;

    if (warranty != null && !warranty.isExpired) {
      daysRemaining = warranty.daysRemaining;

      // Use calendar-day duration to avoid 0-day totals from time-of-day truncation.
      final startDay = DateTime(
        warranty.startDate.year,
        warranty.startDate.month,
        warranty.startDate.day,
      );
      final endDay = DateTime(
        warranty.endDate.year,
        warranty.endDate.month,
        warranty.endDate.day,
      );
      totalDays = endDay.difference(startDay).inDays;
      if (totalDays <= 0) {
        totalDays = 1;
      }

      progress = (daysRemaining / totalDays).clamp(0.0, 1.0);
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(24),
        child: Container(
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Theme.of(context).shadowColor.withValues(alpha: 0.08),
                blurRadius: 20,
                offset: const Offset(0, 8),
                spreadRadius: 0,
              ),
            ],
            border: Border.all(
              color: Theme.of(
                context,
              ).colorScheme.outline.withValues(alpha: 0.1),
              width: 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Header row with product name and days remaining
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Product image (small)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 45,
                        height: 45,
                        child: product.productImageUrl != null
                            ? AppImage(
                                imageUrl: product.productImageUrl!,
                                width: 45,
                                height: 45,
                                fit: BoxFit.cover,
                                placeholder: (context, url) =>
                                    ShimmerLoading.shimmer(
                                      context: context,
                                      child: Container(
                                        width: 45,
                                        height: 45,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.surfaceVariant,
                                      ),
                                    ),
                                errorWidget: (context, url, error) => Container(
                                  color: product.category.color.withValues(
                                    alpha: 0.15,
                                  ),
                                  child: Icon(
                                    product.category.icon,
                                    size: 24,
                                    color: product.category.color,
                                  ),
                                ),
                              )
                            : Container(
                                color: product.category.color.withValues(
                                  alpha: 0.15,
                                ),
                                child: Icon(
                                  product.category.icon,
                                  size: 24,
                                  color: product.category.color,
                                ),
                              ),
                      ),
                    ),

                    const SizedBox(width: 12),

                    // Product info
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            product.name,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              letterSpacing: -0.2,
                              height: 1.2,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            product.brand ?? product.category.displayName,
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurface.withValues(alpha: 0.6),
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),

                    // Large time remaining (days/hours/minutes)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (warranty != null && !warranty.isExpired) ...[
                          Builder(
                            builder: (context) {
                              final timeInfo = warranty.timeRemaining;
                              final value = timeInfo['value'] as int;
                              final unit = timeInfo['unit'] as String;

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  RichText(
                                    text: TextSpan(
                                      children: [
                                        TextSpan(
                                          text: '$value',
                                          style: TextStyle(
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.onSurface,
                                            fontSize: 28,
                                            fontWeight: FontWeight.w700,
                                            height: 1,
                                          ),
                                        ),
                                        if (unit == 'days')
                                          TextSpan(
                                            text: ' /$totalDays',
                                            style: TextStyle(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurface
                                                  .withValues(alpha: 0.5),
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    unit,
                                    style: TextStyle(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withValues(alpha: 0.5),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ] else
                          Icon(
                            hasWarranty
                                ? Icons.event_busy_outlined
                                : Icons.shield_outlined,
                            color: hasWarranty
                                ? status.colorOf(context)
                                : missingWarrantyColor,
                            size: 28,
                          ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                // Progress bar
                if (warranty != null && !warranty.isExpired) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      height: 7,
                      child: Stack(
                        children: [
                          // Background
                          Container(
                            decoration: BoxDecoration(
                              color: Theme.of(
                                context,
                              ).colorScheme.surfaceVariant,
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          // Progress
                          FractionallySizedBox(
                            widthFactor: progress,
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    status.colorOf(context),
                                    status
                                        .colorOf(context)
                                        .withValues(alpha: 0.7),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(10),
                                boxShadow: [
                                  BoxShadow(
                                    color: status
                                        .colorOf(context)
                                        .withValues(alpha: 0.4),
                                    blurRadius: 8,
                                    offset: const Offset(0, 0),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Bottom indicators
                  Row(
                    children: [
                      // Warranty progress circle
                      Expanded(
                        child: _BottomIndicator(
                          icon: Icons.verified_user_rounded,
                          label: 'Warranty',
                          value: '${(progress * 100).toInt()}%',
                          color: status.colorOf(context),
                          progress: progress,
                        ),
                      ),

                      const SizedBox(width: 12),

                      // Expiry date indicator
                      Expanded(
                        child: _BottomIndicator(
                          icon: Icons.calendar_today_rounded,
                          label: 'Expires',
                          value: DateFormat(
                            'MMM d, y',
                          ).format(warranty.endDate),
                          color: const Color(0xFF38BDF8),
                          progress: progress,
                          isDate: true,
                        ),
                      ),
                    ],
                  ),
                ] else
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        hasWarranty ? 'WARRANTY EXPIRED' : 'NO WARRANTY ADDED',
                        style: TextStyle(
                          color: hasWarranty
                              ? status.colorOf(context)
                              : missingWarrantyColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.2,
                        ),
                      ),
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

/// Bottom indicator widget with circular progress
class _BottomIndicator extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  final double progress;
  final bool isDate;

  const _BottomIndicator({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
    required this.progress,
    this.isDate = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Circular progress
        SizedBox(
          width: 38,
          height: 38,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Background circle
              CustomPaint(
                size: const Size(38, 38),
                painter: _CircularProgressPainter(
                  progress: 1.0,
                  color: Theme.of(context).colorScheme.surfaceVariant,
                  strokeWidth: 3,
                ),
              ),
              // Progress circle (only if not date)
              if (!isDate)
                CustomPaint(
                  size: const Size(38, 38),
                  painter: _CircularProgressPainter(
                    progress: progress,
                    color: color,
                    strokeWidth: 3,
                  ),
                ),
              // Icon
              Icon(icon, size: 16, color: color),
            ],
          ),
        ),

        const SizedBox(width: 8),

        // Text info
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.6),
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 1),
              Text(
                value,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurface,
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Custom painter for circular progress
class _CircularProgressPainter extends CustomPainter {
  final double progress;
  final Color color;
  final double strokeWidth;

  _CircularProgressPainter({
    required this.progress,
    required this.color,
    required this.strokeWidth,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Draw arc from top (-90 degrees)
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_CircularProgressPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth;
  }
}
