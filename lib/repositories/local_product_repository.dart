import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/product_model.dart';
import '../models/warranty_model.dart';
import '../models/product_category.dart';
import '../utils/app_logger.dart';
import 'product_repository.dart';

/// Local storage implementation of ProductRepository using SharedPreferences
///
/// The single source of truth for all app data (offline-only).
///
/// Storage format: JSON array stored under key "products_{userId}"
/// Limitations: ~100 products max due to SharedPreferences ~1MB limit
class LocalProductRepository implements ProductRepository {
  final SharedPreferences _prefs;
  final StreamController<List<Product>> _productsController =
      StreamController<List<Product>>.broadcast();

  LocalProductRepository(this._prefs);

  /// Generate storage key for user's products
  String _getKey(String userId) => 'products_$userId';

  /// Load products from SharedPreferences
  Future<List<Product>> _loadProducts(String userId) async {
    try {
      final key = _getKey(userId);
      final jsonString = _prefs.getString(key);

      if (jsonString == null) {
        return [];
      }

      final List<dynamic> jsonList = jsonDecode(jsonString);
      final products = jsonList
          .map((json) => Product.fromJson(json as Map<String, dynamic>))
          .toList();

      AppLogger.info(
        '[LocalProductRepository] Loaded ${products.length} products for user $userId',
      );
      return products;
    } catch (e, stackTrace) {
      AppLogger.error(
        '[LocalProductRepository] Failed to load products',
        error: e,
        stackTrace: stackTrace,
      );
      return [];
    }
  }

  /// Save products to SharedPreferences
  Future<void> _saveProducts(String userId, List<Product> products) async {
    try {
      final key = _getKey(userId);
      final jsonList = products.map((p) => p.toJson()).toList();
      final jsonString = jsonEncode(jsonList);

      await _prefs.setString(key, jsonString);

      // Notify listeners
      _productsController.add(products);

      AppLogger.info(
        '[LocalProductRepository] Saved ${products.length} products for user $userId',
      );
    } catch (e, stackTrace) {
      AppLogger.error(
        '[LocalProductRepository] Failed to save products',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  @override
  Stream<List<Product>> getProducts(String userId) {
    return _watchProducts(userId);
  }

  // Emit the stored list first, then every later change
  Stream<List<Product>> _watchProducts(String userId) async* {
    yield await _loadProducts(userId);
    yield* _productsController.stream;
  }

  /// Get all products as a List (for migration purposes)
  Future<List<Product>> getAllProductsList(String userId) async {
    return await _loadProducts(userId);
  }

  @override
  Future<Product?> getProduct(String userId, String productId) async {
    final products = await _loadProducts(userId);
    try {
      return products.firstWhere((p) => p.id == productId);
    } catch (e) {
      return null;
    }
  }

  @override
  Future<String> addProduct(Product product) async {
    final products = await _loadProducts(product.userId);

    // Check if product already exists
    final existingIndex = products.indexWhere((p) => p.id == product.id);
    if (existingIndex != -1) {
      throw Exception('Product with ID ${product.id} already exists');
    }

    products.add(product);
    await _saveProducts(product.userId, products);

    return product.id;
  }

  @override
  Future<void> updateProduct(Product product) async {
    AppLogger.info(
      '[LocalProductRepository] updateProduct called - userId: ${product.userId}, productId: ${product.id}',
    );

    final products = await _loadProducts(product.userId);

    AppLogger.info(
      '[LocalProductRepository] Loaded ${products.length} products from storage',
    );
    AppLogger.info(
      '[LocalProductRepository] Product IDs in storage: ${products.map((p) => p.id).toList()}',
    );

    final index = products.indexWhere((p) => p.id == product.id);
    if (index == -1) {
      AppLogger.error(
        '[LocalProductRepository] Product ${product.id} NOT FOUND in list of ${products.length} products',
      );
      throw Exception('Product with ID ${product.id} not found');
    }

    AppLogger.info(
      '[LocalProductRepository] Found product at index $index, updating...',
    );
    products[index] = product;
    await _saveProducts(product.userId, products);
  }

  @override
  Future<void> deleteProduct(String userId, String productId) async {
    final products = await _loadProducts(userId);

    products.removeWhere((p) => p.id == productId);
    await _saveProducts(userId, products);
  }

  @override
  Stream<List<Product>> getProductsByCategory(
    String userId,
    ProductCategory category,
  ) {
    return getProducts(userId).map((products) {
      return products.where((p) => p.category == category).toList();
    });
  }

  @override
  Future<List<Product>> searchProducts(String userId, String query) async {
    final products = await _loadProducts(userId);

    if (query.isEmpty) {
      return products;
    }

    final lowerQuery = query.toLowerCase();
    return products.where((p) {
      return p.name.toLowerCase().contains(lowerQuery) ||
          (p.brand?.toLowerCase().contains(lowerQuery) ?? false) ||
          (p.description?.toLowerCase().contains(lowerQuery) ?? false) ||
          (p.model?.toLowerCase().contains(lowerQuery) ?? false) ||
          (p.serialNumber?.toLowerCase().contains(lowerQuery) ?? false);
    }).toList();
  }

  @override
  Future<List<Product>> getExpiringProducts(
    String userId, {
    required int days,
  }) async {
    final products = await _loadProducts(userId);

    return products.where((p) {
      final warranty = p.primaryWarranty;
      if (warranty == null || warranty.isExpired) return false;

      final daysRemaining = warranty.daysRemaining;
      return daysRemaining <= days;
    }).toList();
  }

  @override
  Future<Map<String, int>> getStatistics(String userId) async {
    final products = await _loadProducts(userId);

    int activeWarranties = 0;
    int expiringSoon = 0;
    int expired = 0;

    for (final product in products) {
      final warranty = product.primaryWarranty;
      if (warranty != null) {
        if (warranty.isExpired) {
          expired++;
        } else {
          activeWarranties++;
          if (warranty.daysRemaining <= 90) {
            expiringSoon++;
          }
        }
      } else {
        expired++;
      }
    }

    return {
      'totalProducts': products.length,
      'activeWarranties': activeWarranties,
      'expiringSoon': expiringSoon,
      'expired': expired,
    };
  }

  @override
  Future<String> addWarranty(
    String userId,
    String productId,
    Warranty warranty,
  ) async {
    final product = await getProduct(userId, productId);
    if (product == null) {
      throw Exception('Product with ID $productId not found');
    }

    final warranties = List<Warranty>.from(product.warranties);
    warranties.add(warranty);

    final updatedProduct = product.copyWith(
      warranties: warranties,
      updatedAt: DateTime.now(),
    );

    await updateProduct(updatedProduct);
    return warranty.id;
  }

  @override
  Future<void> updateWarranty(
    String userId,
    String productId,
    Warranty warranty,
  ) async {
    final product = await getProduct(userId, productId);
    if (product == null) {
      throw Exception('Product with ID $productId not found');
    }

    final warranties = List<Warranty>.from(product.warranties);
    final index = warranties.indexWhere((w) => w.id == warranty.id);

    if (index == -1) {
      throw Exception('Warranty with ID ${warranty.id} not found');
    }

    warranties[index] = warranty;

    final updatedProduct = product.copyWith(
      warranties: warranties,
      updatedAt: DateTime.now(),
    );

    await updateProduct(updatedProduct);
  }

  @override
  Future<void> deleteWarranty(
    String userId,
    String productId,
    String warrantyId,
  ) async {
    final product = await getProduct(userId, productId);
    if (product == null) {
      throw Exception('Product with ID $productId not found');
    }

    final warranties = List<Warranty>.from(product.warranties);
    warranties.removeWhere((w) => w.id == warrantyId);

    final updatedProduct = product.copyWith(
      warranties: warranties,
      updatedAt: DateTime.now(),
    );

    await updateProduct(updatedProduct);
  }

  @override
  Future<void> clearAll(String userId) async {
    final key = _getKey(userId);
    await _prefs.remove(key);

    if (!_productsController.isClosed) {
      _productsController.add([]);
    }

    AppLogger.info(
      '[LocalProductRepository] Cleared all products for user $userId',
    );
  }

  @override
  Future<int> getProductCount(String userId) async {
    final products = await _loadProducts(userId);
    return products.length;
  }

  @override
  Future<int> getTotalWarrantyCount(String userId) async {
    final products = await _loadProducts(userId);
    int totalWarranties = 0;
    for (var product in products) {
      totalWarranties += product.warranties.length;
    }
    return totalWarranties;
  }

  /// Dispose resources
  void dispose() {
    _productsController.close();
  }
}
