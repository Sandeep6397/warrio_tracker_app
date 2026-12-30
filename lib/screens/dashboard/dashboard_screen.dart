import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:intl/intl.dart';
import '../../services/notification_service.dart';
import '../../services/product_service_v2.dart';
import '../../services/storage_manager.dart';
import '../../models/product_model.dart';
import '../../models/product_category.dart';
import '../../models/warranty_model.dart';
import '../../models/warranty_status.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_text_styles.dart';
import '../../utils/snackbar_utils.dart';
import '../../widgets/dashboard/product_list_card.dart';
import '../../widgets/dashboard/notification_bell.dart';
import '../../widgets/common/shimmer_loading.dart';
import '../../widgets/app_image.dart';
import '../product/add_product_screen.dart';
import '../product/product_details_screen.dart';
import '../settings/settings_screen.dart';
import '../calendar/calendar_screen.dart';
import '../../utils/app_logger.dart';
import '../../widgets/common/confirm_sheet.dart';

/// Main dashboard screen for Warrio Tracker
class DashboardScreen extends StatefulWidget {
  final int initialTab;

  const DashboardScreen({super.key, this.initialTab = 0});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  late ProductServiceV2 _productService;
  late Stream<List<Product>> _productsStream;
  Map<String, int> _statistics = {
    'totalProducts': 0,
    'activeWarranties': 0,
    'expiringSoon': 0,
    'expired': 0,
  };
  late TabController _tabController;
  int _selectedTab = 0;
  bool _isProductsStreamInitialized = false;
  String _warrantyFilter = 'all'; // all, expiring, critical, expired
  final TextEditingController _warrantySearchController =
      TextEditingController();
  Timer? _debounce;
  String _debouncedSearchQuery = '';

  // Product multi-select
  bool _productSelectMode = false;
  final Set<String> _selectedProductIds = {};

  // Product category filter
  ProductCategory? _selectedCategory; // null means 'All'

  @override
  void initState() {
    super.initState();
    _selectedTab = widget.initialTab;
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTab,
    );
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _askNotificationPermissionOnce(),
    );
  }

  /// Android 13+/iOS never show the notification prompt on their own, so ask
  /// once the first time the dashboard opens after sign-in. Later changes
  /// are made from the Settings banner.
  Future<void> _askNotificationPermissionOnce() async {
    final notifications = NotificationService.instance;
    if (await notifications.hasRequestedPermission()) return;
    if (await notifications.isPermissionGranted()) return;
    final granted = await notifications.requestPermission();
    if (granted && mounted) {
      await _productService.rescheduleReminders();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final service = Provider.of<ProductServiceV2>(context, listen: false);

    _productService = service;
    _productsStream = _productService.getProducts();

    if (!_isProductsStreamInitialized) {
      _isProductsStreamInitialized = true;
    }

    AppLogger.info(
      '[Dashboard] Products stream initialized from local storage',
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _warrantySearchController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();

    _debounce = Timer(const Duration(milliseconds: 300), () {
      setState(() {
        _debouncedSearchQuery = query;
      });
    });
  }

  void _onTabChanged(int index) {
    setState(() {
      _selectedTab = index;
    });
    _tabController.animateTo(index);
  }

  void _openWarrantiesTab({required String filter}) {
    setState(() {
      _selectedTab = 2;
      _warrantyFilter = filter;
    });
    _tabController.animateTo(2);
  }

  void _syncDashboardDerivedData(List<Product> products) {
    int activeWarranties = 0;
    int expiringSoon = 0;
    int expired = 0;

    for (final product in products) {
      for (final warranty in product.warranties) {
        if (warranty.isExpired) {
          expired++;
        } else {
          activeWarranties++;
          if (warranty.status == WarrantyStatus.expiring) {
            expiringSoon++;
          }
        }
      }
    }

    _statistics = {
      'totalProducts': products.length,
      'activeWarranties': activeWarranties,
      'expiringSoon': expiringSoon,
      'expired': expired,
    };
  }

  Future<void> _handleRefresh() async {
    // Keep pull-to-refresh behavior while using a reactive stream.
    setState(() {});
  }

  void _showAddProductDialog() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => const AddProductScreen(),
        fullscreenDialog: true,
      ),
    );

    // Force stream refresh after adding product
    if (result == true && mounted) {
      setState(() {
        // Reinitialize the products stream to ensure it updates
        _productsStream = _productService.getProducts();
      });
    }
  }

  Future<void> _showProductDetails(Product product) async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ProductDetailsScreen(product: product),
      ),
    );

    // Force stream refresh after editing product
    if (result == true && mounted) {
      setState(() {
        _productsStream = _productService.getProducts();
      });
    }
  }

  void _showProductActions(Product product) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final scheme = Theme.of(sheetContext).colorScheme;
        Widget action({
          required IconData icon,
          required String label,
          required Color color,
          required VoidCallback onTap,
          bool danger = false,
        }) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: danger
                  ? AppColors.error.withValues(alpha: 0.06)
                  : scheme.onSurface.withValues(alpha: 0.035),
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(icon, size: 18, color: color),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: danger ? AppColors.error : scheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        return Container(
          decoration: BoxDecoration(
            color: Theme.of(sheetContext).cardColor,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: scheme.onSurface.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PRODUCT ACTIONS',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1,
                              color: scheme.onSurface.withValues(alpha: 0.45),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            product.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: scheme.onSurface,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Material(
                      color: scheme.onSurface.withValues(alpha: 0.07),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () => Navigator.pop(sheetContext),
                        child: SizedBox(
                          width: 30,
                          height: 30,
                          child: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: scheme.onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Divider(
                  height: 1,
                  color: scheme.outline.withValues(alpha: 0.12),
                ),
                const SizedBox(height: 12),
                action(
                  icon: Icons.visibility_outlined,
                  label: 'View Details',
                  color: AppColors.primary,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _showProductDetails(product);
                  },
                ),
                action(
                  icon: Icons.edit_outlined,
                  label: 'Edit Product',
                  color: const Color(0xFFB45309),
                  onTap: () async {
                    Navigator.pop(sheetContext);
                    final result = await showModalBottomSheet<bool>(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (context) => EditProductDialog(product: product),
                    );
                    if (result == true && mounted) setState(() {});
                  },
                ),
                action(
                  icon: Icons.share_outlined,
                  label: 'Share',
                  color: const Color(0xFF047857),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _shareProduct(product);
                  },
                ),
                action(
                  icon: Icons.delete_outline_rounded,
                  label: 'Delete',
                  color: AppColors.error,
                  danger: true,
                  onTap: () {
                    Navigator.pop(sheetContext);
                    _showDeleteProductDialog(product);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showDeleteSelectedProductsDialog(
    List<Product> allProducts,
  ) async {
    final count = _selectedProductIds.length;
    final confirmed = await showConfirmSheet(
      context,
      permanent: true,
      icon: Icons.delete_outline_rounded,
      title: 'Delete $count ${count == 1 ? 'Product' : 'Products'}?',
      message: '',
      chipIcon: Icons.checklist_rounded,
      chipText: '$count selected ${count == 1 ? 'product' : 'products'}',
      consequences: productDeleteConsequences,
      confirmLabel: 'Delete ($count)',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final toDelete = allProducts
        .where((p) => _selectedProductIds.contains(p.id))
        .toList();
    setState(() {
      _productSelectMode = false;
      _selectedProductIds.clear();
    });
    for (final product in toDelete) {
      try {
        await _productService.deleteProduct(product.id);
      } catch (e) {
        if (mounted) {
          SnackBarUtils.showError(
            context,
            'Failed to delete "${product.name}"',
          );
        }
      }
    }
  }

  void _shareProduct(Product product) {
    final buf = StringBuffer();
    buf.writeln('Product: ${product.name}');
    buf.writeln('Category: ${product.category.displayName}');
    if (product.brand != null) buf.writeln('Brand: ${product.brand}');
    if (product.model != null) buf.writeln('Model: ${product.model}');
    if (product.serialNumber != null) {
      buf.writeln('Serial Number: ${product.serialNumber}');
    }
    if (product.seller != null) buf.writeln('Seller/Store: ${product.seller}');
    buf.writeln(
      'Purchase Date: ${DateFormat('MMM d, y').format(product.purchaseDate)}',
    );

    if (product.warranties.isNotEmpty) {
      buf.writeln('\nWarranties:');
      for (final w in product.warranties) {
        buf.writeln('  • ${w.type}');
        if (w.provider != null) buf.writeln('    Provider: ${w.provider}');
        buf.writeln(
          '    Expires: ${DateFormat('MMM d, y').format(w.endDate)} (${w.status.displayName})',
        );
        if (!w.isExpired) buf.writeln('    ${w.daysRemaining} days remaining');
      }
    }

    Share.share(buf.toString(), subject: 'Product: ${product.name}');
  }

  Future<void> _showDeleteProductDialog(Product product) async {
    final confirmed = await showConfirmSheet(
      context,
      permanent: true,
      icon: Icons.delete_outline_rounded,
      title: 'Delete Entire Product?',
      message: '',
      chipIcon: product.category.icon,
      chipText: productDeleteSummary(product),
      consequences: productDeleteConsequences,
      confirmLabel: 'Delete Everything',
      destructive: true,
    );
    if (!confirmed) return;
    try {
      await _productService.deleteProduct(product.id);
      if (mounted) {
        SnackBarUtils.showSuccess(context, 'Product deleted successfully');
      }
    } catch (e) {
      if (mounted) {
        SnackBarUtils.showError(context, 'Failed to delete product');
      }
    }
  }

  Widget _buildNavItem({
    required IconData icon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    bool isCenter = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final activeColor = isDark ? AppColors.accentOnDark : AppColors.primary;
    final color = isCenter
        ? (isDark ? AppColors.primaryOnDark : AppColors.primary)
        : isSelected
        ? activeColor
        : AppColors.textMuted;

    return Expanded(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: color, size: isCenter ? 32 : 26),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: color,
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            // Content
            Expanded(
              child: RefreshIndicator(
                onRefresh: _handleRefresh,
                child: StreamBuilder<List<Product>>(
                  stream: _productsStream,
                  builder: (context, snapshot) {
                    // Check for errors
                    if (snapshot.hasError) {
                      AppLogger.error(
                        '[Dashboard] Stream error',
                        error: snapshot.error,
                      );
                      return _buildStateCard(
                        icon: Icons.error_outline_rounded,
                        color: AppColors.error,
                        title: 'Error loading products',
                        message: '${snapshot.error}',
                      );
                    }

                    // Show shimmer while loading OR if statistics not ready for overview tab
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        !snapshot.hasData) {
                      return _buildLoadingShimmer();
                    }

                    final products = snapshot.data ?? [];
                    _syncDashboardDerivedData(products);
                    AppLogger.debug(
                      '[Dashboard] Products loaded: ${products.length}',
                    );
                    final hasProducts = products.isNotEmpty;

                    if (!hasProducts) {
                      return _buildEmptyState(showHeader: _selectedTab == 0);
                    }

                    return _selectedTab == 0
                        ? _buildOverviewTab(products)
                        : _selectedTab == 1
                        ? _buildProductsTab(products)
                        : _buildWarrantiesTab(products);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        key: ValueKey(Theme.of(context).brightness),
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark
              ? AppColors.backgroundDark.withValues(alpha: 0.92)
              : AppColors.surface,
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildNavItem(
                  icon: Icons.home_rounded,
                  label: 'Home',
                  isSelected: _selectedTab == 0,
                  onTap: () => _onTabChanged(0),
                ),
                _buildNavItem(
                  icon: Icons.inventory_2_rounded,
                  label: 'Products',
                  isSelected: _selectedTab == 1,
                  onTap: () => _onTabChanged(1),
                ),
                _buildNavItem(
                  icon: Icons.add_circle,
                  label: 'Add',
                  isSelected: false,
                  onTap: _showAddProductDialog,
                  isCenter: true,
                ),
                _buildNavItem(
                  icon: Icons.assignment_rounded,
                  label: 'Warranties',
                  isSelected: _selectedTab == 2,
                  onTap: () => _onTabChanged(2),
                ),
                _buildNavItem(
                  icon: Icons.settings_rounded,
                  label: 'Settings',
                  isSelected: false,
                  onTap: () async {
                    await Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const SettingsScreen(),
                      ),
                    );
                    // Rebuild to show updated user info
                    if (mounted) setState(() {});
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverviewTab(List<Product> products) {
    final timeline = [
      for (final p in products)
        for (final w in p.warranties)
          if (w.daysRemaining >= 0) (p, w),
    ]..sort((a, b) => a.$2.daysRemaining.compareTo(b.$2.daysRemaining));
    final scheme = Theme.of(context).colorScheme;
    final allWarranties = [for (final p in products) ...p.warranties];
    int countOf(WarrantyStatus s) =>
        allWarranties.where((w) => w.status == s).length;
    final activeCount = countOf(WarrantyStatus.active);
    final expiringCount = countOf(WarrantyStatus.expiring);
    final criticalCount = countOf(WarrantyStatus.critical);
    final expiredCount = countOf(WarrantyStatus.expired);
    final nonExpired = allWarranties.length - expiredCount;
    final coveredProducts = products
        .where((p) => p.warranties.any((w) => !w.isExpired))
        .length;
    final coveredPercent = allWarranties.isEmpty
        ? 0
        : (nonExpired * 100 / allWarranties.length).round();

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          sliver: SliverList.list(
            children: [
              _buildHomeTopBar(products),
              const SizedBox(height: 20),

              // Coverage ring & summary
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardColor,
                  borderRadius: BorderRadius.circular(32),
                  border: Border.all(
                    color: scheme.outline.withValues(alpha: 0.18),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Theme.of(
                        context,
                      ).shadowColor.withValues(alpha: 0.04),
                      blurRadius: 3,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 96,
                          height: 96,
                          child: CustomPaint(
                            painter: _CoverageRingPainter(
                              total: allWarranties.length,
                              segments: [
                                (activeCount, WarrantyStatus.active.color),
                                (expiringCount, WarrantyStatus.expiring.color),
                                (criticalCount, WarrantyStatus.critical.color),
                              ],
                              trackColor: scheme.onSurface.withValues(
                                alpha: 0.07,
                              ),
                            ),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '$coveredPercent%',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      height: 1,
                                      color: scheme.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'COVERED',
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.8,
                                      color: scheme.onSurface.withValues(
                                        alpha: 0.45,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'MY WARRANTIES',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                  color: AppColors.primary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${_statistics['activeWarranties'] ?? 0} Active',
                                style: TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                  color: scheme.onSurface,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$nonExpired of ${allWarranties.length} '
                                '${allWarranties.length == 1 ? 'warranty' : 'warranties'} '
                                'active across $coveredProducts '
                                '${coveredProducts == 1 ? 'product' : 'products'}',
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.35,
                                  color: scheme.onSurface.withValues(
                                    alpha: 0.55,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Divider(
                      height: 1,
                      color: scheme.outline.withValues(alpha: 0.12),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _homeStatusCount(
                          'Active',
                          activeCount,
                          WarrantyStatus.active.color,
                          'active',
                        ),
                        _homeStatusCount(
                          'Expiring',
                          expiringCount,
                          WarrantyStatus.expiring.color,
                          'expiring',
                        ),
                        _homeStatusCount(
                          'Critical',
                          criticalCount,
                          WarrantyStatus.critical.color,
                          'critical',
                        ),
                        _homeStatusCount(
                          'Expired',
                          expiredCount,
                          scheme.onSurface.withValues(alpha: 0.5),
                          'expired',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Shortcuts
              Row(
                children: [
                  Expanded(
                    child: _homeShortcut(
                      icon: Icons.add_rounded,
                      label: 'Add Product',
                      primary: true,
                      onTap: _showAddProductDialog,
                    ),
                  ),
                  const SizedBox(width: 8),
                  _homeShortcut(
                    icon: Icons.calendar_month_rounded,
                    label: 'Calendar',
                    semanticLabel: 'Open Warranty Calendar',
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => const CalendarScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),

              // Renewal timeline (5 soonest-expiring active warranties)
              if (timeline.isNotEmpty) ...[
                const SizedBox(height: 24),
                _homeSectionHeader(
                  'Renewal Timeline',
                  subtitle: 'Soonest expiring first',
                  actionLabel: 'View all →',
                  onAction: () => _onTabChanged(2),
                ),
                const SizedBox(height: 12),
                Stack(
                  children: [
                    Positioned(
                      left: 5,
                      top: 8,
                      bottom: 8,
                      child: Container(
                        width: 2,
                        color: scheme.outline.withValues(alpha: 0.2),
                      ),
                    ),
                    Column(
                      children: [
                        for (final item in timeline.take(5))
                          _buildTimelineItem(item.$1, item.$2),
                      ],
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 100),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHomeTopBar(List<Product> products) {
    final scheme = Theme.of(context).colorScheme;
    final storage = Provider.of<StorageManager>(context, listen: false);
    final initials = [storage.profileFirstName, storage.profileLastName]
        .map((n) => (n ?? '').trim())
        .where((n) => n.isNotEmpty)
        .map((n) => n[0].toUpperCase())
        .join();
    final profilePhotoPath = storage.profilePhotoPath;
    final hasLocalPhoto =
        profilePhotoPath != null && File(profilePhotoPath).existsSync();
    final googlePhotoUrl = storage.googlePhotoUrl;
    // Same fallback order as the Settings screen: custom/Drive-restored
    // photo first, then the signed-in Google account's own avatar, then
    // initials/icon.
    final ImageProvider? avatarImage = hasLocalPhoto
        ? FileImage(File(profilePhotoPath))
        : (googlePhotoUrl != null && googlePhotoUrl.isNotEmpty
              ? NetworkImage(googlePhotoUrl)
              : null);

    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: AppColors.primary,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.25),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
            image: avatarImage != null
                ? DecorationImage(image: avatarImage, fit: BoxFit.cover)
                : null,
          ),
          alignment: Alignment.center,
          child: avatarImage != null
              ? null
              : (initials.isEmpty
                    ? const Icon(
                        Icons.person_rounded,
                        color: Colors.white,
                        size: 22,
                      )
                    : Text(
                        initials,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      )),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                DateFormat('EEE, MMM d').format(DateTime.now()),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface.withValues(alpha: 0.45),
                ),
              ),
              Text(
                'Welcome',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        NotificationBell(
          products: products,
          onOpenProduct: _showProductDetails,
        ),
      ],
    );
  }

  Widget _homeStatusCount(String label, int count, Color color, String filter) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openWarrantiesTab(filter: filter),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              Text(
                '$count',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  height: 1,
                  color: color,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withValues(alpha: 0.55),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _homeShortcut({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool primary = false,
    String? semanticLabel,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final brand = isDark ? AppColors.primaryOnDark : AppColors.primary;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: Material(
        color: primary ? brand : Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            height: 44,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: primary ? null : Border.all(color: scheme.outlineVariant),
              boxShadow: [
                BoxShadow(
                  color: (primary ? brand : Colors.black).withValues(
                    alpha: primary ? 0.25 : 0.04,
                  ),
                  blurRadius: primary ? 8 : 3,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: primary ? 18 : 16,
                  color: primary
                      ? Colors.white
                      : (isDark ? AppColors.accentOnDark : AppColors.primary),
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: primary ? Colors.white : scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _homeSectionHeader(
    String title, {
    String? subtitle,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurface.withValues(alpha: 0.5),
                  ),
                ),
            ],
          ),
        ),
        if (actionLabel != null)
          TextButton(
            onPressed: onAction,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.primary,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: Text(
              actionLabel,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
      ],
    );
  }

  Widget _buildTimelineItem(Product product, Warranty warranty) {
    final scheme = Theme.of(context).colorScheme;
    final status = warranty.status;
    final s = warranty.startDate;
    final e = warranty.endDate;
    final totalDays = DateTime(
      e.year,
      e.month,
      e.day,
    ).difference(DateTime(s.year, s.month, s.day)).inDays;
    final progress = totalDays > 0
        ? (warranty.daysRemaining / totalDays).clamp(0.0, 1.0)
        : 0.0;
    final muted = scheme.onSurface.withValues(alpha: 0.55);
    final subtitle = [
      warranty.type,
      if (warranty.provider != null && warranty.provider!.trim().isNotEmpty)
        warranty.provider!,
    ].join(' · ');

    final fallback = Container(
      color: product.category.color.withValues(alpha: 0.12),
      alignment: Alignment.center,
      child: Icon(
        product.category.icon,
        size: 20,
        color: product.category.color,
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 22),
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: status.colorOf(context),
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).scaffoldBackgroundColor,
                  width: 3,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Material(
              color: Theme.of(context).cardColor,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: scheme.outline.withValues(alpha: 0.18)),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _showProductDetails(product),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: product.productImageUrl != null
                              ? AppImage(
                                  imageUrl: product.productImageUrl!,
                                  width: 40,
                                  height: 40,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) => fallback,
                                )
                              : fallback,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  DateFormat('MMM d, y').format(e),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: status.colorOf(context),
                                  ),
                                ),
                                Text(
                                  '  ·  ',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: scheme.onSurface.withValues(
                                      alpha: 0.3,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    warranty.timeRemainingText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: muted,
                                    ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: status
                                        .colorOf(context)
                                        .withValues(alpha: 0.1),
                                    borderRadius: BorderRadius.circular(99),
                                    border: Border.all(
                                      color: status
                                          .colorOf(context)
                                          .withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: Text(
                                    status.displayName.toUpperCase(),
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                      color: status.colorOf(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              product.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: scheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: muted),
                            ),
                            const SizedBox(height: 10),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 6,
                                backgroundColor: scheme.onSurface.withValues(
                                  alpha: 0.07,
                                ),
                                valueColor: AlwaysStoppedAnimation(
                                  status.colorOf(context),
                                ),
                              ),
                            ),
                          ],
                        ),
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

  Widget _buildProductsTab(List<Product> products) {
    final filteredProducts = _selectedCategory == null
        ? products
        : products.where((p) => p.category == _selectedCategory).toList();
    final scheme = Theme.of(context).colorScheme;
    final selectedCount = _selectedProductIds.length;

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: SizedBox(
              height: 38,
              child: _productSelectMode
                  ? Row(
                      children: [
                        _headerPill(
                          label: 'Cancel',
                          background: scheme.onSurface.withValues(alpha: 0.07),
                          foreground: scheme.onSurface.withValues(alpha: 0.8),
                          onTap: () => setState(() {
                            _productSelectMode = false;
                            _selectedProductIds.clear();
                          }),
                        ),
                        Expanded(
                          child: Text(
                            '$selectedCount selected',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface.withValues(alpha: 0.55),
                            ),
                          ),
                        ),
                        _headerPill(
                          label: 'Delete ($selectedCount)',
                          background: selectedCount == 0
                              ? AppColors.error.withValues(alpha: 0.1)
                              : AppColors.error,
                          foreground: selectedCount == 0
                              ? AppColors.error.withValues(alpha: 0.4)
                              : Colors.white,
                          onTap: selectedCount == 0
                              ? null
                              : () =>
                                    _showDeleteSelectedProductsDialog(products),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: Text(
                            'All Products',
                            style: TextStyle(
                              color: scheme.onSurface,
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                              letterSpacing: -0.4,
                            ),
                          ),
                        ),
                        if (products.isNotEmpty)
                          Tooltip(
                            message: 'Select products',
                            child: Material(
                              color: scheme.onSurface.withValues(alpha: 0.07),
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: () => setState(() {
                                  _productSelectMode = true;
                                  _selectedProductIds.clear();
                                }),
                                child: SizedBox(
                                  width: 38,
                                  height: 38,
                                  child: Icon(
                                    Icons.check_box_outlined,
                                    size: 18,
                                    color: scheme.onSurface.withValues(
                                      alpha: 0.75,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(width: 6),
                        Tooltip(
                          message: 'Add Product',
                          child: Material(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(12),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: _showAddProductDialog,
                              child: const SizedBox(
                                height: 38,
                                child: Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 12),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.add_rounded,
                                        size: 18,
                                        color: Colors.white,
                                      ),
                                      SizedBox(width: 4),
                                      Text(
                                        'Add',
                                        style: TextStyle(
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
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),

        // Category Filter Chips
        SliverToBoxAdapter(
          child: SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
              children: [
                _categoryFilterChip(
                  label: 'All (${products.length})',
                  selected: _selectedCategory == null,
                  activeColor: scheme.onSurface,
                  activeForeground: scheme.surface,
                  onTap: () => setState(() => _selectedCategory = null),
                ),
                ...ProductCategory.values.map((category) {
                  final count = products
                      .where((p) => p.category == category)
                      .length;
                  if (count == 0) return const SizedBox.shrink();
                  final isSelected = _selectedCategory == category;
                  return _categoryFilterChip(
                    label: '${category.displayName} ($count)',
                    icon: category.icon,
                    selected: isSelected,
                    activeColor: category.color,
                    activeForeground: Colors.white,
                    tint: category.color,
                    onTap: () => setState(() {
                      _selectedCategory = isSelected ? null : category;
                    }),
                  );
                }),
              ],
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
          sliver: SliverList.separated(
            itemCount: filteredProducts.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final product = filteredProducts[index];
              final isSelected = _selectedProductIds.contains(product.id);
              return ProductListCard(
                product: product,
                selectMode: _productSelectMode,
                selected: _productSelectMode && isSelected,
                onTap: _productSelectMode
                    ? () => setState(() {
                        if (isSelected) {
                          _selectedProductIds.remove(product.id);
                        } else {
                          _selectedProductIds.add(product.id);
                        }
                      })
                    : () => _showProductDetails(product),
                onLongPress: _productSelectMode
                    ? null
                    : () => _showProductActions(product),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Shown when the account has no products yet. The Home tab also gets a
  /// greeting header; the card stays vertically centred in the space left.
  Widget _buildEmptyState({required bool showHeader}) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 17
        ? 'Good afternoon'
        : 'Good evening';

    final card = Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.18)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: isDark ? 0.16 : 0.06),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: AppColors.primary.withValues(alpha: 0.12),
              ),
            ),
            child: const Icon(
              Icons.inventory_2_outlined,
              size: 40,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'No Products Yet',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Text(
              'Start tracking your warranties by adding your first product!',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.55,
                color: scheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ),
          const SizedBox(height: 28),
          Container(
            width: double.infinity,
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
            child: FilledButton.icon(
              onPressed: _showAddProductDialog,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text(
                'Add Product',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight - 44),
          child: IntrinsicHeight(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showHeader) ...[
                  Text(
                    greeting,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
                const Spacer(),
                card,
                const Spacer(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStateCard({
    required IconData icon,
    required Color color,
    required String title,
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 100),
      children: [
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Theme.of(context).cardColor,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: onAction == null
                  ? color.withValues(alpha: 0.3)
                  : scheme.outline.withValues(alpha: 0.18),
            ),
          ),
          child: Column(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(icon, size: 28, color: color),
              ),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  color: scheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: FilledButton.icon(
                    onPressed: onAction,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(
                      actionLabel,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _headerPill({
    required String label,
    required Color background,
    required Color foreground,
    VoidCallback? onTap,
  }) {
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: foreground,
            ),
          ),
        ),
      ),
    );
  }

  Widget _categoryFilterChip({
    required String label,
    required bool selected,
    required Color activeColor,
    required Color activeForeground,
    required VoidCallback onTap,
    IconData? icon,
    Color? tint,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final idleBg = tint != null
        ? tint.withValues(alpha: 0.1)
        : scheme.onSurface.withValues(alpha: 0.06);
    final idleFg = tint ?? scheme.onSurface.withValues(alpha: 0.8);
    final idleBorder = tint != null
        ? tint.withValues(alpha: 0.25)
        : scheme.onSurface.withValues(alpha: 0.1);
    final fg = selected ? activeForeground : idleFg;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? activeColor : idleBg,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? activeColor : idleBorder),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 14, color: fg),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWarrantiesTab(List<Product> products) {
    // Extract all warranties from products with product info
    final allWarranties = <Map<String, dynamic>>[];
    for (final product in products) {
      for (final warranty in product.warranties) {
        allWarranties.add({'product': product, 'warranty': warranty});
      }
    }

    // Filter warranties based on selected filter
    var filteredWarranties = allWarranties.where((item) {
      final warranty = item['warranty'] as Warranty;
      switch (_warrantyFilter) {
        case 'active':
          return warranty.status == WarrantyStatus.active;
        case 'expiring':
          return warranty.status == WarrantyStatus.expiring;
        case 'critical':
          return warranty.status == WarrantyStatus.critical;
        case 'expired':
          return warranty.status == WarrantyStatus.expired;
        default:
          return true; // 'all'
      }
    }).toList();

    // Apply search filter
    final searchQuery = _debouncedSearchQuery.toLowerCase();
    if (searchQuery.isNotEmpty) {
      filteredWarranties = filteredWarranties.where((item) {
        final product = item['product'] as Product;
        final warranty = item['warranty'] as Warranty;
        return product.name.toLowerCase().contains(searchQuery) ||
            (product.brand?.toLowerCase().contains(searchQuery) ?? false) ||
            warranty.type.toLowerCase().contains(searchQuery) ||
            (warranty.provider?.toLowerCase().contains(searchQuery) ?? false);
      }).toList();
    }

    // Sort by expiration date (soonest first)
    filteredWarranties.sort((a, b) {
      final aWarranty = a['warranty'] as Warranty;
      final bWarranty = b['warranty'] as Warranty;
      return aWarranty.endDate.compareTo(bWarranty.endDate);
    });

    // Calculate counts by status
    final activeCount = allWarranties
        .where(
          (item) =>
              (item['warranty'] as Warranty).status == WarrantyStatus.active,
        )
        .length;
    final expiringCount = allWarranties
        .where(
          (item) =>
              (item['warranty'] as Warranty).status == WarrantyStatus.expiring,
        )
        .length;
    final criticalCount = allWarranties
        .where(
          (item) =>
              (item['warranty'] as Warranty).status == WarrantyStatus.critical,
        )
        .length;
    final expiredCount = allWarranties
        .where(
          (item) =>
              (item['warranty'] as Warranty).status == WarrantyStatus.expired,
        )
        .length;

    final scheme = Theme.of(context).colorScheme;
    final shown = filteredWarranties.length;

    return CustomScrollView(
      slivers: [
        // Section header
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'All Warranties',
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$shown ${shown == 1 ? 'warranty' : 'warranties'}',
                  style: TextStyle(
                    color: scheme.onSurface.withValues(alpha: 0.55),
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),

        // Search bar
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            child: TextField(
              controller: _warrantySearchController,
              onChanged: _onSearchChanged,
              style: TextStyle(fontSize: 14, color: scheme.onSurface),
              decoration: InputDecoration(
                hintText: 'Search warranties...',
                hintStyle: TextStyle(
                  fontSize: 14,
                  color: scheme.onSurface.withValues(alpha: 0.4),
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: scheme.onSurface.withValues(alpha: 0.4),
                ),
                suffixIcon: _warrantySearchController.text.isNotEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(10),
                        child: Material(
                          color: scheme.onSurface.withValues(alpha: 0.08),
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () {
                              _warrantySearchController.clear();
                              _debounce?.cancel();
                              setState(() {
                                _debouncedSearchQuery = '';
                              });
                            },
                            child: Icon(
                              Icons.close_rounded,
                              size: 15,
                              color: scheme.onSurface.withValues(alpha: 0.6),
                            ),
                          ),
                        ),
                      )
                    : null,
                filled: true,
                fillColor: Theme.of(context).cardColor,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(
                    color: scheme.outline.withValues(alpha: 0.2),
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(
                    color: AppColors.primary,
                    width: 1.5,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
            ),
          ),
        ),

        // Filter chips
        SliverToBoxAdapter(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Row(
              children: [
                _buildFilterChip('All', 'all', allWarranties.length),
                _buildFilterChip('Active', 'active', activeCount),
                _buildFilterChip('Expiring', 'expiring', expiringCount),
                _buildFilterChip('Critical', 'critical', criticalCount),
                _buildFilterChip('Expired', 'expired', expiredCount),
              ],
            ),
          ),
        ),

        // Warranties list
        if (filteredWarranties.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
              child: _buildWarrantiesEmptyState(
                searching: searchQuery.isNotEmpty,
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
            sliver: SliverList.separated(
              itemCount: filteredWarranties.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, index) {
                final item = filteredWarranties[index];
                return _buildWarrantyListItem(
                  item['product'] as Product,
                  item['warranty'] as Warranty,
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildWarrantiesEmptyState({required bool searching}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.2)),
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Icon(
              searching ? Icons.search_rounded : Icons.verified_user_outlined,
              size: 28,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            searching ? 'No warranties found' : 'No warranties',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: Text(
              searching
                  ? 'Try adjusting your search or filter'
                  : 'Add products with warranties to see them here',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                height: 1.5,
                color: scheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value, int count) {
    final isSelected = _warrantyFilter == value;
    final scheme = Theme.of(context).colorScheme;
    final fg = isSelected
        ? Colors.white
        : scheme.onSurface.withValues(alpha: 0.7);

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: isSelected ? AppColors.primary : Theme.of(context).cardColor,
        shape: StadiumBorder(
          side: BorderSide(
            color: isSelected
                ? AppColors.primary
                : scheme.outline.withValues(alpha: 0.2),
          ),
        ),
        elevation: isSelected ? 3 : 0,
        shadowColor: AppColors.primary.withValues(alpha: 0.4),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => setState(() => _warrantyFilter = value),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: fg,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.2)
                        : scheme.onSurface.withValues(alpha: 0.07),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      color: fg,
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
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

  Widget _buildWarrantyListItem(Product product, Warranty warranty) {
    final scheme = Theme.of(context).colorScheme;
    final status = warranty.status;
    final daysRemaining = warranty.daysRemaining;
    final totalDays = warranty.endDate.difference(warranty.startDate).inDays;
    final progress = totalDays > 0
        ? (daysRemaining / totalDays).clamp(0.0, 1.0)
        : 0.0;
    final isExpired = warranty.isExpired;
    final muted = scheme.onSurface.withValues(alpha: 0.55);
    final divider = BoxDecoration(
      border: Border(
        top: BorderSide(color: scheme.outline.withValues(alpha: 0.12)),
      ),
    );
    final daysAgo = -daysRemaining;
    final daysAgoLabel = daysAgo == 0
        ? 'today'
        : daysAgo == 1
        ? '1 day ago'
        : '$daysAgo days ago';

    final fallbackIcon = Container(
      color: product.category.color.withValues(alpha: 0.12),
      alignment: Alignment.center,
      child: Icon(
        product.category.icon,
        size: 24,
        color: product.category.color,
      ),
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: status.colorOf(context).withValues(alpha: 0.16),
            blurRadius: 22,
            spreadRadius: -4,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(
            color: status.colorOf(context).withValues(alpha: 0.5),
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _showProductDetails(product),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: SizedBox(
                        width: 48,
                        height: 48,
                        child: product.productImageUrl != null
                            ? AppImage(
                                imageUrl: product.productImageUrl!,
                                fit: BoxFit.cover,
                                width: 48,
                                height: 48,
                                errorWidget: (_, __, ___) => fallbackIcon,
                              )
                            : fallbackIcon,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  product.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: scheme.onSurface,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: status
                                      .colorOf(context)
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(
                                    color: status
                                        .colorOf(context)
                                        .withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  status.displayName.toUpperCase(),
                                  style: TextStyle(
                                    color: status.colorOf(context),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 10,
                                    letterSpacing: 0.4,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                product.category.icon,
                                size: 14,
                                color: scheme.onSurface.withValues(alpha: 0.4),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  product.brand ?? product.category.displayName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: muted,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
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
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildWarrantyDetail('Type', warranty.type),
                    ),
                    if (warranty.provider != null &&
                        warranty.provider!.trim().isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildWarrantyDetail(
                          'Provider',
                          warranty.provider!,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.only(top: 10),
                  decoration: divider,
                  child: isExpired
                      ? Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: scheme.onSurface.withValues(alpha: 0.06),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text.rich(
                            TextSpan(
                              children: [
                                const TextSpan(
                                  text: 'EXPIRED',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                TextSpan(
                                  text: '  ·  ',
                                  style: TextStyle(
                                    color: scheme.onSurface.withValues(
                                      alpha: 0.35,
                                    ),
                                  ),
                                ),
                                TextSpan(
                                  text: daysAgoLabel,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11, color: muted),
                          ),
                        )
                      : Column(
                          children: [
                            Row(
                              children: [
                                Text(
                                  warranty.timeRemainingText,
                                  style: TextStyle(
                                    color: scheme.onSurface.withValues(
                                      alpha: 0.8,
                                    ),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  '${(progress * 100).toInt()}%',
                                  style: TextStyle(
                                    color: status.colorOf(context),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(99),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 8,
                                backgroundColor: scheme.onSurface.withValues(
                                  alpha: 0.07,
                                ),
                                valueColor: AlwaysStoppedAnimation(
                                  status.colorOf(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWarrantyDetail(String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.035),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.15)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: scheme.onSurface.withValues(alpha: 0.45),
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: scheme.onSurface.withValues(alpha: 0.85),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingShimmer() {
    return CustomScrollView(
      slivers: [
        // Header shimmer
        SliverToBoxAdapter(
          child: Container(
            color: Theme.of(context).colorScheme.surface,
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShimmerLoading.text(context, width: 200, height: 26),
                const SizedBox(height: 4),
                ShimmerLoading.text(context, width: 180, height: 14),
              ],
            ),
          ),
        ),
        // Stats card shimmer
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: ShimmerLoading.statsCard(context),
          ),
        ),
        // Products list shimmer
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => ShimmerLoading.productCard(context),
              childCount: 3,
            ),
          ),
        ),
      ],
    );
  }
}

class _CoverageRingPainter extends CustomPainter {
  final int total;
  final List<(int, Color)> segments;
  final Color trackColor;

  _CoverageRingPainter({
    required this.total,
    required this.segments,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 10.0;
    final rect = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: (size.shortestSide - stroke) / 2,
    );
    final track = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, 2 * math.pi, false, track);
    if (total <= 0) return;

    const gap = 0.12;
    var start = -math.pi / 2;
    for (final (count, color) in segments) {
      if (count <= 0) continue;
      final sweep = 2 * math.pi * count / total;
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      final visible = sweep - gap;
      if (visible > 0) {
        canvas.drawArc(rect, start + gap / 2, visible, false, paint);
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_CoverageRingPainter old) =>
      old.total != total ||
      old.trackColor != trackColor ||
      old.segments.toString() != segments.toString();
}
