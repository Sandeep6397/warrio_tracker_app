import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:warrio_tracker/models/product_category.dart';
import 'package:warrio_tracker/services/product_service_v2.dart';
import 'package:warrio_tracker/services/storage_manager.dart';

Future<ProductServiceV2> _newService() async {
  final prefs = await SharedPreferences.getInstance();
  return ProductServiceV2(StorageManager(prefs));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<String> addSample(ProductServiceV2 s, {String name = 'Laptop'}) {
    return s.addProduct(
      name: name,
      brand: 'Acme',
      category: ProductCategory.electronics,
      purchaseDate: DateTime(2024, 1, 1),
    );
  }

  test('create, read, update and delete products locally', () async {
    final service = await _newService();
    final id = await addSample(service);

    expect((await service.getProduct(id))?.name, 'Laptop');
    expect(await service.getProductCount(), 1);

    await service.updateProduct(productId: id, name: 'Phone');
    expect((await service.getProduct(id))?.name, 'Phone');

    await service.deleteProduct(id);
    expect(await service.getProduct(id), isNull);
    expect(await service.getProductCount(), 0);
  });

  test('data survives an app restart (new service instance)', () async {
    final first = await _newService();
    final id = await addSample(first);
    await first.addWarranty(
      productId: id,
      type: 'Standard',
      startDate: DateTime(2024, 1, 1),
      endDate: DateTime(2030, 1, 1),
    );

    final second = await _newService();
    final products = await second.getProducts().first;
    expect(products, hasLength(1));
    expect(products.first.warranties, hasLength(1));
  });

  test('search, statistics and delete-all work on local data', () async {
    final service = await _newService();
    await addSample(service, name: 'Laptop');
    await addSample(service, name: 'Fridge');

    expect(await service.searchProducts('lap'), hasLength(1));
    expect((await service.getStatistics())['totalProducts'], 2);

    await service.deleteAllData();
    expect(await service.getProductCount(), 0);
  });

  test('each Google account sees only its own products', () async {
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageManager(prefs);
    final service = ProductServiceV2(storage);

    await storage.activateAccount('user1@gmail.com');
    final id = await addSample(service, name: 'User1 Laptop');

    await storage.deactivateAccount();
    expect(await service.getProducts().first, isEmpty);

    await storage.activateAccount('user2@gmail.com');
    expect(await service.getProducts().first, isEmpty);

    await storage.activateAccount('User1@gmail.com');
    expect((await service.getProduct(id))?.name, 'User1 Laptop');
  });

  test('pre-update data is claimed by one account only', () async {
    const id = 'prod_legacy_1';
    final date = DateTime(2024, 1, 1).toIso8601String();
    SharedPreferences.setMockInitialValues({
      'products_${StorageManager.localUserId}':
          '[{"id":"$id","userId":"${StorageManager.localUserId}",'
          '"name":"Old TV","category":"electronics",'
          '"purchaseDate":"$date","warranties":[],'
          '"createdAt":"$date","updatedAt":"$date"}]',
    });
    final storage = StorageManager(await SharedPreferences.getInstance());
    final service = ProductServiceV2(storage);
    expect(storage.userId, StorageManager.signedOutUserId);
    expect(await service.getProducts().first, isEmpty);
    expect(storage.unclaimedLegacyProductCount, 1);

    await storage.activateAccount('user1@gmail.com');
    await storage.claimLegacyData();
    expect(storage.unclaimedLegacyProductCount, 0);

    // Claimed products keep working (updates target the new partition).
    await service.updateProduct(productId: id, name: 'Claimed');
    expect((await service.getProduct(id))?.name, 'Claimed');

    await storage.activateAccount('user2@gmail.com');
    expect(await service.getProducts().first, isEmpty);
  });
}
