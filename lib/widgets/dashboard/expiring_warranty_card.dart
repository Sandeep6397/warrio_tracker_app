import 'package:flutter/material.dart';
import 'dart:math' as math;
import '../../models/product_model.dart';
import '../app_image.dart';
import '../common/shimmer_loading.dart';

/// Compact card showing expiring warranty information
class ExpiringWarrantyCard extends StatelessWidget {
  final Product product;
  final VoidCallback? onTap;

  const ExpiringWarrantyCard({super.key, required this.product, this.onTap});

  @override
  Widget build(BuildContext context) {
    final warranty = product.primaryWarranty;
    if (warranty == null) return const SizedBox.shrink();

    final status = warranty.status;
    final daysRemaining = warranty.daysRemaining;
    final totalDays = warranty.endDate.difference(warranty.startDate).inDays;
    final progress = totalDays > 0
        ? (daysRemaining / totalDays).clamp(0.0, 1.0)
        : 0.0;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 340,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: status.colorOf(context).withValues(alpha: 0.3),
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: status.colorOf(context).withValues(alpha: 0.15),
                blurRadius: 20,
                offset: const Offset(0, 8),
                spreadRadius: 0,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header row with image and days
              Row(
                children: [
                  // Product image with modern styling
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: product.category.color.withValues(alpha: 0.2),
                      ),
                      child: product.productImageUrl != null
                          ? AppImage(
                              imageUrl: product.productImageUrl!,
                              width: 52,
                              height: 52,
                              fit: BoxFit.cover,
                              placeholder: (context, url) =>
                                  ShimmerLoading.shimmer(
                                    context: context,
                                    child: Container(
                                      width: 52,
                                      height: 52,
                                      color: product.category.color.withValues(
                                        alpha: 0.2,
                                      ),
                                    ),
                                  ),
                              errorWidget: (context, url, error) => Icon(
                                product.category.icon,
                                size: 26,
                                color: product.category.color,
                              ),
                            )
                          : Icon(
                              product.category.icon,
                              size: 26,
                              color: Colors.white.withValues(alpha: 0.7),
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
                        // Product name
                        Text(
                          product.name,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onSurface,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            letterSpacing: -0.3,
                            height: 1.2,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),

                        const SizedBox(height: 3),

                        // Brand or category with icon
                        Row(
                          children: [
                            Icon(
                              product.category.icon,
                              size: 12,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurface.withValues(alpha: 0.6),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                product.brand ?? product.category.displayName,
                                style: TextStyle(
                                  color: Theme.of(context).colorScheme.onSurface
                                      .withValues(alpha: 0.6),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 10),

                  // Days remaining with circular progress
                  SizedBox(
                    width: 52,
                    height: 52,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // Background circle
                        CustomPaint(
                          size: const Size(52, 52),
                          painter: _CircularProgressPainter(
                            progress: 1.0,
                            color: Theme.of(context).colorScheme.surfaceVariant,
                            strokeWidth: 4,
                          ),
                        ),
                        // Progress circle
                        CustomPaint(
                          size: const Size(52, 52),
                          painter: _CircularProgressPainter(
                            progress: progress,
                            color: status.colorOf(context),
                            strokeWidth: 4,
                          ),
                        ),
                        // Time remaining (days/hours/minutes)
                        Builder(
                          builder: (context) {
                            final timeInfo = warranty.timeRemaining;
                            final value = timeInfo['value'] as int;
                            final unit = timeInfo['unit'] as String;

                            return Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  value.toString(),
                                  style: TextStyle(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurface,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 18,
                                    letterSpacing: -0.5,
                                    height: 1,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  unit == 'hours'
                                      ? 'hrs'
                                      : (unit == 'minutes' ? 'mins' : unit),
                                  style: TextStyle(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withValues(alpha: 0.7),
                                    fontSize: 8,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.3,
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // Progress bar with labels
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'WARRANTY PROGRESS',
                        style: TextStyle(
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.5),
                          fontSize: 8,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.6,
                        ),
                      ),
                      Text(
                        '${(progress * 100).toInt()}%',
                        style: TextStyle(
                          color: status.colorOf(context),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 5),

                  // Progress bar
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      height: 6,
                      child: Stack(
                        children: [
                          // Background
                          Container(
                            decoration: BoxDecoration(
                              color: Theme.of(
                                context,
                              ).colorScheme.surfaceVariant,
                              borderRadius: BorderRadius.circular(8),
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
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: [
                                  BoxShadow(
                                    color: status
                                        .colorOf(context)
                                        .withValues(alpha: 0.6),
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
                ],
              ),
            ],
          ),
        ),
      ),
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
