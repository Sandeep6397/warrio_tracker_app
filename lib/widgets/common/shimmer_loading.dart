import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

/// Shimmer loading widgets for different components
class ShimmerLoading {
  /// Base shimmer wrapper with theme-aware colors
  static Widget shimmer({
    required BuildContext context,
    required Widget child,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Shimmer.fromColors(
      baseColor: isDark
          ? Theme.of(context).colorScheme.surfaceVariant.withValues(alpha: 0.3)
          : Theme.of(context).colorScheme.surfaceVariant,
      highlightColor: isDark
          ? Theme.of(context).colorScheme.surfaceVariant.withValues(alpha: 0.5)
          : Theme.of(context).colorScheme.surface,
      child: child,
    );
  }

  /// Dark shimmer for dark backgrounds
  static Widget darkShimmer({
    required BuildContext context,
    required Widget child,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Shimmer.fromColors(
      baseColor: isDark
          ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05)
          : Colors.white.withValues(alpha: 0.1),
      highlightColor: isDark
          ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.1)
          : Colors.white.withValues(alpha: 0.2),
      child: child,
    );
  }

  /// Product card shimmer
  static Widget productCard(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final containerColor = isDark
        ? Theme.of(context).colorScheme.surface
        : Theme.of(context).colorScheme.surfaceVariant.withValues(alpha: 0.3);
    final placeholderColor = isDark
        ? Theme.of(context).colorScheme.surfaceVariant
        : Theme.of(context).colorScheme.surfaceVariant.withValues(alpha: 0.6);

    return shimmer(
      context: context,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: containerColor,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              // Product image placeholder
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: placeholderColor,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              const SizedBox(width: 12),
              // Product info placeholder
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 16,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: placeholderColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 12,
                      width: 120,
                      decoration: BoxDecoration(
                        color: placeholderColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      height: 10,
                      width: 80,
                      decoration: BoxDecoration(
                        color: placeholderColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // Badge placeholder
              Container(
                width: 60,
                height: 24,
                decoration: BoxDecoration(
                  color: placeholderColor,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Warranty card shimmer (dark theme)
  static Widget warrantyCard(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final containerColor = isDark
        ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05)
        : Colors.white.withValues(alpha: 0.1);
    final placeholderColor = isDark
        ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.1)
        : Colors.white.withValues(alpha: 0.2);

    return darkShimmer(
      context: context,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: containerColor,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: placeholderColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 16,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: placeholderColor,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          height: 12,
                          width: 100,
                          decoration: BoxDecoration(
                            color: placeholderColor,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 70,
                    height: 28,
                    decoration: BoxDecoration(
                      color: placeholderColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 60,
                      decoration: BoxDecoration(
                        color: containerColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      height: 60,
                      decoration: BoxDecoration(
                        color: containerColor,
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                height: 40,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: containerColor,
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Stats card shimmer (for overview)
  static Widget statsCard(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final containerColor = isDark
        ? Theme.of(context).colorScheme.surface
        : Theme.of(context).colorScheme.surfaceVariant.withValues(alpha: 0.3);
    final placeholderColor = isDark
        ? Theme.of(context).colorScheme.surfaceVariant
        : Theme.of(context).colorScheme.surfaceVariant.withValues(alpha: 0.6);

    return shimmer(
      context: context,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: containerColor,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 14,
              width: 80,
              decoration: BoxDecoration(
                color: placeholderColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              height: 42,
              width: 120,
              decoration: BoxDecoration(
                color: placeholderColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              height: 14,
              width: 150,
              decoration: BoxDecoration(
                color: placeholderColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 50,
                    decoration: BoxDecoration(
                      color: placeholderColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    height: 50,
                    decoration: BoxDecoration(
                      color: placeholderColor,
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Generic list shimmer
  static Widget list({
    int itemCount = 3,
    required Widget Function() itemBuilder,
  }) {
    return ListView.builder(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: itemCount,
      itemBuilder: (context, index) => itemBuilder(),
    );
  }

  /// Circular shimmer for small loaders
  static Widget circular(BuildContext context, {double size = 40}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final placeholderColor = isDark
        ? Theme.of(context).colorScheme.surfaceVariant
        : Theme.of(context).colorScheme.surfaceVariant.withValues(alpha: 0.6);

    return shimmer(
      context: context,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: placeholderColor,
          shape: BoxShape.circle,
        ),
      ),
    );
  }

  /// Text shimmer placeholder
  static Widget text(
    BuildContext context, {
    double width = 100,
    double height = 14,
    bool isDark = false,
  }) {
    final isThemeDark = Theme.of(context).brightness == Brightness.dark;
    final placeholderColor = isDark
        ? (isThemeDark
              ? Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.1)
              : Colors.white.withValues(alpha: 0.2))
        : (isThemeDark
              ? Theme.of(context).colorScheme.surfaceVariant
              : Theme.of(
                  context,
                ).colorScheme.surfaceVariant.withValues(alpha: 0.6));

    final widget = Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: placeholderColor,
        borderRadius: BorderRadius.circular(4),
      ),
    );

    return isDark
        ? darkShimmer(context: context, child: widget)
        : shimmer(context: context, child: widget);
  }
}
