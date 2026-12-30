import '../models/product_model.dart';
import '../models/warranty_model.dart';
import '../models/product_category.dart';

/// Abstract interface for product data operations
/// Implementations: LocalProductRepository (SharedPreferences)
abstract class ProductRepository {
  /// Get all products for a user as a stream
  Stream<List<Product>> getProducts(String userId);

  /// Get a single product by ID
  Future<Product?> getProduct(String userId, String productId);

  /// Add a new product
  Future<String> addProduct(Product product);

  /// Update an existing product
  Future<void> updateProduct(Product product);

  /// Delete a product
  Future<void> deleteProduct(String userId, String productId);

  /// Get products by category
  Stream<List<Product>> getProductsByCategory(
    String userId,
    ProductCategory category,
  );

  /// Search products by query
  Future<List<Product>> searchProducts(String userId, String query);

  /// Get products with warranties expiring within specified days
  Future<List<Product>> getExpiringProducts(String userId, {required int days});

  /// Get statistics (totalProducts, activeWarranties, expiringSoon, expired)
  Future<Map<String, int>> getStatistics(String userId);

  /// Add a warranty to a product
  Future<String> addWarranty(
    String userId,
    String productId,
    Warranty warranty,
  );

  /// Update a warranty
  Future<void> updateWarranty(
    String userId,
    String productId,
    Warranty warranty,
  );

  /// Delete a warranty
  Future<void> deleteWarranty(
    String userId,
    String productId,
    String warrantyId,
  );

  /// Clear all data (Delete All Data)
  Future<void> clearAll(String userId);

  /// Get total warranty count across all products for a user
  Future<int> getTotalWarrantyCount(String userId) async {
    final products = await getProducts(userId).first;
    int totalWarranties = 0;
    for (var product in products) {
      totalWarranties += product.warranties.length;
    }
    return totalWarranties;
  }

  /// Get total product count for a user
  Future<int> getProductCount(String userId);
}
