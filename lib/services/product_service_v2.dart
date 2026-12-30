import '../models/product_model.dart';
import '../models/warranty_model.dart';
import '../models/product_category.dart';
import '../models/product_note.dart';
import 'storage_manager.dart';
import 'notification_service.dart';
import '../utils/app_logger.dart';
import '../utils/sentinel.dart';

/// Product service that uses StorageManager for plan-based storage
/// This replaces direct use of ProductService for plan-aware operations
class ProductServiceV2 {
  final StorageManager _storageManager;

  ProductServiceV2(this._storageManager);

  static int _idCounter = 0;

  // Unique even when many records are created within the same millisecond (e.g. import)
  static String _nextId(String prefix) =>
      '${prefix}_${DateTime.now().millisecondsSinceEpoch}_${_idCounter++}';

  /// Get products stream for current user
  Stream<List<Product>> getProducts() {
    final userId = _storageManager.userId;
    AppLogger.info('[ProductServiceV2] Getting products for user: $userId');
    return _storageManager.productRepo.getProducts(userId);
  }

  /// Get a single product by ID
  Future<Product?> getProduct(String productId) async {
    final userId = _storageManager.userId;
    return _storageManager.productRepo.getProduct(userId, productId);
  }

  /// Add a new product
  Future<String> addProduct({
    required String name,
    String? brand,
    String? description,
    required ProductCategory category,
    required DateTime purchaseDate,
    String? productImageUrl,
    String? seller,
    String? model,
    String? serialNumber,
  }) async {
    final userId = _storageManager.userId;

    final now = DateTime.now();
    final productId = _nextId('prod');

    final product = Product(
      id: productId,
      userId: userId,
      name: name,
      brand: brand,
      description: description,
      category: category,
      purchaseDate: purchaseDate,
      productImageUrl: productImageUrl,
      createdAt: now,
      updatedAt: now,
      seller: seller,
      model: model,
      serialNumber: serialNumber,
    );

    AppLogger.info('[ProductServiceV2] Adding product: $name');
    return await _storageManager.productRepo.addProduct(product);
  }

  /// Update an existing product
  Future<void> updateProduct({
    required String productId,
    Object? name = unset,
    Object? brand = unset,
    Object? description = unset,
    Object? category = unset,
    Object? purchaseDate = unset,
    Object? productImageUrl = unset,
    Object? seller = unset,
    Object? model = unset,
    Object? serialNumber = unset,
  }) async {
    final userId = _storageManager.userId;
    AppLogger.info(
      '[ProductServiceV2] updateProduct called - userId: $userId, productId: $productId',
    );
    AppLogger.info(
      '[ProductServiceV2] Getting repository from StorageManager...',
    );

    // Get existing product
    final existingProduct = await _storageManager.productRepo.getProduct(
      userId,
      productId,
    );

    AppLogger.info(
      '[ProductServiceV2] getProduct result: ${existingProduct != null ? "FOUND (userId: ${existingProduct.userId})" : "NOT FOUND"}',
    );

    if (existingProduct == null) {
      throw Exception('Product not found');
    }

    // Create updated product
    final updatedProduct = existingProduct.copyWith(
      name: name is Unset ? existingProduct.name : name as String?,
      brand: brand,
      description: description,
      category: category is Unset
          ? existingProduct.category
          : category as ProductCategory?,
      purchaseDate: purchaseDate is Unset
          ? existingProduct.purchaseDate
          : purchaseDate as DateTime?,
      productImageUrl: productImageUrl,
      updatedAt: DateTime.now(),
      seller: seller,
      model: model,
      serialNumber: serialNumber,
    );

    AppLogger.info('[ProductServiceV2] Updating product: $productId');
    await _storageManager.productRepo.updateProduct(updatedProduct);

    AppLogger.info('[ProductServiceV2] Product update completed');
  }

  /// Delete a product
  Future<void> deleteProduct(String productId) async {
    final userId = _storageManager.userId;
    AppLogger.info('[ProductServiceV2] Deleting product: $productId');
    final product = await _storageManager.productRepo.getProduct(
      userId,
      productId,
    );
    await _storageManager.productRepo.deleteProduct(userId, productId);
    // Remove the product's locally stored images and receipts
    if (product != null) {
      final imageService = _storageManager.imageService;
      final paths = <String?>[
        product.productImageUrl,
        ...product.warranties.map((w) => w.receiptImageUrl),
      ];
      for (final path in paths) {
        if (path != null && path.isNotEmpty) {
          await imageService.deleteImage(path);
        }
      }
    }
    await rescheduleReminders();
  }

  /// Delete every product and locally stored image
  Future<void> deleteAllData() async {
    final userId = _storageManager.userId;
    final products = await _storageManager.productRepo
        .getProducts(userId)
        .first;
    for (final product in products) {
      await deleteProduct(product.id);
    }
    await _storageManager.productRepo.clearAll(userId);
  }

  /// Add a warranty to a product
  Future<String> addWarranty({
    required String productId,
    required String type,
    required DateTime startDate,
    required DateTime endDate,
    String? provider,
    String? receiptImageUrl,
    String? notes,
  }) async {
    final userId = _storageManager.userId;
    final now = DateTime.now();
    final warrantyId = _nextId('war');

    final warranty = Warranty(
      id: warrantyId,
      productId: productId,
      type: type,
      startDate: startDate,
      endDate: endDate,
      provider: provider,
      receiptImageUrl: receiptImageUrl,
      notes: notes,
      createdAt: now,
      updatedAt: now,
    );

    AppLogger.info('[ProductServiceV2] Adding warranty to product: $productId');
    await _storageManager.productRepo.addWarranty(userId, productId, warranty);

    // Update weekly summary with new statistics
    await rescheduleReminders();

    return warrantyId;
  }

  /// Update a warranty
  Future<void> updateWarranty({
    required String productId,
    required String warrantyId,
    Object? type = unset,
    Object? startDate = unset,
    Object? endDate = unset,
    Object? provider = unset,
    Object? receiptImageUrl = unset,
    Object? notes = unset,
    Object? isActive = unset,
  }) async {
    final userId = _storageManager.userId;
    // Get existing product to find the warranty
    final product = await _storageManager.productRepo.getProduct(
      userId,
      productId,
    );
    if (product == null) {
      throw Exception('Product not found');
    }

    final existingWarranty = product.warranties.firstWhere(
      (w) => w.id == warrantyId,
      orElse: () => throw Exception('Warranty not found'),
    );

    final updatedWarranty = existingWarranty.copyWith(
      type: type is Unset ? existingWarranty.type : type as String?,
      startDate: startDate is Unset
          ? existingWarranty.startDate
          : startDate as DateTime?,
      endDate: endDate is Unset
          ? existingWarranty.endDate
          : endDate as DateTime?,
      provider: provider,
      receiptImageUrl: receiptImageUrl,
      notes: notes,
      isActive: isActive is Unset
          ? existingWarranty.isActive
          : isActive as bool?,
      updatedAt: DateTime.now(),
    );

    AppLogger.info(
      '[ProductServiceV2] Updating warranty: $warrantyId (receiptImageUrl: ${receiptImageUrl is Unset ? "not set" : receiptImageUrl})',
    );
    await _storageManager.productRepo.updateWarranty(
      userId,
      productId,
      updatedWarranty,
    );

    // Update weekly summary with new statistics
    await rescheduleReminders();
  }

  /// Delete a warranty
  Future<void> deleteWarranty(String productId, String warrantyId) async {
    final userId = _storageManager.userId;
    AppLogger.info('[ProductServiceV2] Deleting warranty: $warrantyId');
    await _storageManager.productRepo.deleteWarranty(
      userId,
      productId,
      warrantyId,
    );

    // Update weekly summary with new statistics
    await rescheduleReminders();
  }

  /// Add a note to a product
  Future<String> addNote({
    required String productId,
    required ProductNoteCategory category,
    required String note,
    required DateTime date,
  }) async {
    final userId = _storageManager.userId;
    final now = DateTime.now();
    final noteId = _nextId('note');

    final productNote = ProductNote(
      id: noteId,
      productId: productId,
      category: category,
      note: note,
      date: date,
      createdAt: now,
    );

    // Get existing product
    final product = await _storageManager.productRepo.getProduct(
      userId,
      productId,
    );
    if (product == null) {
      throw Exception('Product not found');
    }

    // Add note to product
    final updatedProduct = product.copyWith(
      notes: [...product.notes, productNote],
      updatedAt: now,
    );

    AppLogger.info('[ProductServiceV2] Adding note to product: $productId');
    await _storageManager.productRepo.updateProduct(updatedProduct);

    return noteId;
  }

  /// Update a product note
  Future<void> updateNote({
    required String productId,
    required String noteId,
    ProductNoteCategory? category,
    String? note,
    DateTime? date,
  }) async {
    final userId = _storageManager.userId;
    final product = await _storageManager.productRepo.getProduct(
      userId,
      productId,
    );
    if (product == null) {
      throw Exception('Product not found');
    }

    final noteIndex = product.notes.indexWhere((n) => n.id == noteId);
    if (noteIndex == -1) {
      throw Exception('Note not found');
    }

    final existingNote = product.notes[noteIndex];
    final updatedNote = existingNote.copyWith(
      category: category ?? existingNote.category,
      note: note ?? existingNote.note,
      date: date ?? existingNote.date,
    );

    final updatedNotes = List<ProductNote>.from(product.notes);
    updatedNotes[noteIndex] = updatedNote;

    final updatedProduct = product.copyWith(
      notes: updatedNotes,
      updatedAt: DateTime.now(),
    );

    AppLogger.info('[ProductServiceV2] Updating note: $noteId');
    await _storageManager.productRepo.updateProduct(updatedProduct);
  }

  /// Delete a product note
  Future<void> deleteNote(String productId, String noteId) async {
    final userId = _storageManager.userId;
    final product = await _storageManager.productRepo.getProduct(
      userId,
      productId,
    );
    if (product == null) {
      throw Exception('Product not found');
    }

    final updatedNotes = product.notes.where((n) => n.id != noteId).toList();
    final updatedProduct = product.copyWith(
      notes: updatedNotes,
      updatedAt: DateTime.now(),
    );

    AppLogger.info('[ProductServiceV2] Deleting note: $noteId');
    await _storageManager.productRepo.updateProduct(updatedProduct);
  }

  /// Delete all notes for a product
  Future<void> deleteAllNotes(String productId) async {
    final userId = _storageManager.userId;
    final product = await _storageManager.productRepo.getProduct(
      userId,
      productId,
    );
    if (product == null) {
      throw Exception('Product not found');
    }

    final updatedProduct = product.copyWith(
      notes: const [],
      updatedAt: DateTime.now(),
    );

    AppLogger.info(
      '[ProductServiceV2] Deleting all notes for product: $productId',
    );
    await _storageManager.productRepo.updateProduct(updatedProduct);
  }

  /// Delete notes by category for a product
  Future<void> deleteNotesByCategory(
    String productId,
    ProductNoteCategory category,
  ) async {
    final userId = _storageManager.userId;
    final product = await _storageManager.productRepo.getProduct(
      userId,
      productId,
    );
    if (product == null) {
      throw Exception('Product not found');
    }

    final updatedNotes = product.notes
        .where((n) => n.category != category)
        .toList();

    final updatedProduct = product.copyWith(
      notes: updatedNotes,
      updatedAt: DateTime.now(),
    );

    AppLogger.info(
      '[ProductServiceV2] Deleting notes in category ${category.name} for product: $productId',
    );
    await _storageManager.productRepo.updateProduct(updatedProduct);
  }

  /// Get products by category
  Stream<List<Product>> getProductsByCategory(ProductCategory category) {
    final userId = _storageManager.userId;
    return _storageManager.productRepo.getProductsByCategory(userId, category);
  }

  /// Search products
  Future<List<Product>> searchProducts(String query) async {
    final userId = _storageManager.userId;
    return await _storageManager.productRepo.searchProducts(userId, query);
  }

  /// Get expiring products
  Future<List<Product>> getExpiringProducts({int days = 90}) async {
    final userId = _storageManager.userId;
    return await _storageManager.productRepo.getExpiringProducts(
      userId,
      days: days,
    );
  }

  /// Get statistics
  Future<Map<String, int>> getStatistics() async {
    final userId = _storageManager.userId;
    return await _storageManager.productRepo.getStatistics(userId);
  }

  /// Get product count
  Future<int> getProductCount() async {
    final userId = _storageManager.userId;
    return await _storageManager.productRepo.getProductCount(userId);
  }

  /// Re-schedule local warranty reminders from the current local data
  Future<void> rescheduleReminders() async {
    try {
      final products = await _storageManager.productRepo
          .getProducts(_storageManager.userId)
          .first;
      await NotificationService.instance.rescheduleAll(
        products,
        _storageManager.loadPreferences(),
      );
    } catch (e) {
      AppLogger.error(
        '[ProductServiceV2] Failed to reschedule reminders',
        error: e,
      );
    }
  }

  /// Expose storage manager for advanced use
  StorageManager get storageManager => _storageManager;
}
