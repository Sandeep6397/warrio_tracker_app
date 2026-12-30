import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/product_model.dart';
import '../../models/warranty_model.dart';
import '../../services/storage_manager.dart';
import '../../utils/app_colors.dart';

/// An in-app alert derived from a warranty nearing or past its end date.
class WarrantyAlert {
  final String id;
  final Product product;
  final Warranty warranty;
  final String title;
  final String message;

  const WarrantyAlert({
    required this.id,
    required this.product,
    required this.warranty,
    required this.title,
    required this.message,
  });

  /// Alerts mirror the local reminder window: from 30 days before expiry
  /// until 30 days after. The id includes the reminder stage, so an alert
  /// becomes unread again when it reaches the next milestone.
  static List<WarrantyAlert> fromProducts(List<Product> products) {
    final alerts = <(int, WarrantyAlert)>[];
    for (final product in products) {
      for (final w in product.warranties) {
        if (!w.isActive) continue;
        final days = w.daysRemaining;
        if (days > 30 || days < -30) continue;
        final stage = days < 0
            ? 'expired'
            : days == 0
            ? 'd0'
            : days == 1
            ? 'd1'
            : days <= 3
            ? 'd3'
            : days <= 7
            ? 'd7'
            : 'd30';
        final label = '${product.name} · ${w.type}';
        final (title, message) = switch (days) {
          < 0 => (
            'Warranty expired',
            '$label expired ${-days} ${days == -1 ? 'day' : 'days'} ago.',
          ),
          0 => ('Warranty expires today', '$label expires today.'),
          1 => ('Warranty expires tomorrow', '$label expires tomorrow.'),
          _ => ('Warranty expiring soon', '$label expires in $days days.'),
        };
        alerts.add((
          days >= 0 ? days : 100 - days,
          WarrantyAlert(
            id: '${w.id}_$stage',
            product: product,
            warranty: w,
            title: title,
            message: message,
          ),
        ));
      }
    }
    alerts.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final a in alerts) a.$2];
  }
}

/// Top-right bell on the Home header with an unread dot and a compact
/// dropdown of warranty alerts.
class NotificationBell extends StatelessWidget {
  final List<Product> products;
  final void Function(Product product) onOpenProduct;

  const NotificationBell({
    super.key,
    required this.products,
    required this.onOpenProduct,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final storage = context.watch<StorageManager>();
    final alerts = WarrantyAlert.fromProducts(products);
    final read = storage.readNotificationIds;
    final hasUnread = alerts.any((a) => !read.contains(a.id));

    return Semantics(
      button: true,
      label: 'Open notifications',
      child: Material(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _open(context),
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.notifications_none_rounded,
                  size: 20,
                  color: scheme.onSurface,
                ),
                if (hasUnread)
                  Positioned(
                    top: 9,
                    right: 10,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF43F5E),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Theme.of(context).cardColor,
                          width: 2,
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

  void _open(BuildContext context) {
    final box = context.findRenderObject() as RenderBox;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final storage = context.read<StorageManager>();

    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Close notifications',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (dialogContext, _, _) => Stack(
        children: [
          Positioned(
            top: rect.bottom + 8,
            right: screenWidth - rect.right,
            child: _NotificationsPanel(
              products: products,
              storage: storage,
              width: math.min(310, screenWidth - 32),
              onOpen: (alert) {
                Navigator.pop(dialogContext);
                onOpenProduct(alert.product);
              },
            ),
          ),
        ],
      ),
      transitionBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            alignment: Alignment((rect.center.dx / screenWidth) * 2 - 1, -1),
            scale: Tween(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
    );
  }
}

class _NotificationsPanel extends StatefulWidget {
  final List<Product> products;
  final StorageManager storage;
  final double width;
  final void Function(WarrantyAlert alert) onOpen;

  const _NotificationsPanel({
    required this.products,
    required this.storage,
    required this.width,
    required this.onOpen,
  });

  @override
  State<_NotificationsPanel> createState() => _NotificationsPanelState();
}

class _NotificationsPanelState extends State<_NotificationsPanel> {
  bool _unreadOnly = false;
  late final List<WarrantyAlert> _alerts = WarrantyAlert.fromProducts(
    widget.products,
  );
  late Set<String> _read = widget.storage.readNotificationIds;

  Future<void> _save(Set<String> read) async {
    // Keep only ids that still correspond to a current alert.
    final current = {for (final a in _alerts) a.id};
    setState(() => _read = read.intersection(current));
    await widget.storage.saveReadNotificationIds(_read);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? AppColors.accentOnDark : AppColors.primary;
    final unreadCount = _alerts.where((a) => !_read.contains(a.id)).length;
    final visible = _unreadOnly
        ? _alerts.where((a) => !_read.contains(a.id)).toList()
        : _alerts;

    return Material(
      color: theme.cardColor,
      elevation: 0,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: widget.width,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: scheme.outlineVariant),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.16),
              blurRadius: 40,
              offset: const Offset(0, 20),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: scheme.outlineVariant.withValues(alpha: 0.7),
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Notifications',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: scheme.onSurface,
                              ),
                            ),
                            Text(
                              unreadCount > 0
                                  ? '$unreadCount unread · Alerts & reminders'
                                  : 'Alerts & reminders',
                              style: TextStyle(
                                fontSize: 10,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Material(
                        color: accent.withValues(alpha: isDark ? 0.16 : 0.1),
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: unreadCount == 0
                              ? null
                              : () => _save({
                                  ..._read,
                                  for (final a in _alerts) a.id,
                                }),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            child: Text(
                              'Mark read',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: accent.withValues(
                                  alpha: unreadCount == 0 ? 0.5 : 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _filterChip('All', !_unreadOnly, () {
                        setState(() => _unreadOnly = false);
                      }),
                      const SizedBox(width: 4),
                      _filterChip('Unread', _unreadOnly, () {
                        setState(() => _unreadOnly = true);
                      }),
                    ],
                  ),
                ],
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 290),
              child: visible.isEmpty
                  ? _empty(scheme)
                  : ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(10),
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => _item(visible[i], scheme, isDark),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(String label, bool selected, VoidCallback onTap) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: selected
          ? (isDark ? AppColors.primaryOnDark : AppColors.primary)
          : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  Widget _empty(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.notifications_off_outlined,
            size: 26,
            color: AppColors.textTertiary,
          ),
          const SizedBox(height: 8),
          Text(
            _unreadOnly ? 'No unread notifications' : "You're all caught up",
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Warranty alerts appear here 30 days before expiry.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _item(WarrantyAlert alert, ColorScheme scheme, bool isDark) {
    final unread = !_read.contains(alert.id);
    final status = alert.warranty.status;
    final color = status.colorOf(context);
    final accent = isDark ? AppColors.accentOnDark : AppColors.primary;

    return Material(
      color: unread
          ? accent.withValues(alpha: isDark ? 0.08 : 0.05)
          : scheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          _save({..._read, alert.id});
          widget.onOpen(alert);
        },
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: unread
                  ? accent.withValues(alpha: 0.18)
                  : scheme.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isDark ? 0.16 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(status.icon, size: 16, color: color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            alert.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: unread
                                  ? FontWeight.w800
                                  : FontWeight.w600,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                        if (unread)
                          Container(
                            width: 7,
                            height: 7,
                            margin: const EdgeInsets.only(left: 6),
                            decoration: BoxDecoration(
                              color: accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      alert.message,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        height: 1.3,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      DateFormat('MMM d, y').format(alert.warranty.endDate),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
