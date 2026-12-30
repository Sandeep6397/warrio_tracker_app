import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:warrio_tracker/services/data_export_service.dart';
import 'package:warrio_tracker/services/data_import_service.dart';
import 'package:warrio_tracker/services/product_service_v2.dart';
import 'package:warrio_tracker/services/storage_manager.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tmp = await Directory.systemTemp.createTemp('warrio_zip_test');
  });

  tearDown(() => tmp.delete(recursive: true));

  Future<String> writeZip({required bool includeImage}) async {
    final data = {
      'exportMetadata': {'exportVersion': '1.0', 'format': 'JSON'},
      'products': [
        {
          'name': 'Laptop',
          'category': 'electronics',
          'purchaseDate': '2024-01-01T00:00:00.000',
          'productImageUrl': '/old/device/images/laptop.jpg',
          'warranties': [
            {
              'type': 'Standard',
              'startDate': '2024-01-01T00:00:00.000',
              'endDate': '2030-01-01T00:00:00.000',
              'receiptImageUrl': '/old/device/images/laptop.jpg',
            },
          ],
          'notes': [],
        },
      ],
    };
    final archive = Archive();
    final json = utf8.encode(jsonEncode(data));
    archive.addFile(
      ArchiveFile(DataExportService.zipDataEntryName, json.length, json),
    );
    if (includeImage) {
      archive.addFile(
        ArchiveFile('${DataExportService.zipImagesPrefix}laptop.jpg', 3, [
          1,
          2,
          3,
        ]),
      );
    }
    final path = '${tmp.path}/backup.zip';
    await File(path).writeAsBytes(ZipEncoder().encode(archive)!);
    return path;
  }

  Future<(ProductServiceV2, DataImportService)> newServices() async {
    final products = ProductServiceV2(
      StorageManager(await SharedPreferences.getInstance()),
    );
    final importer = DataImportService(
      productService: products,
      imageWriter: (name, bytes) async {
        final file = File('${tmp.path}/$name');
        await file.writeAsBytes(bytes);
        return file.path;
      },
    );
    return (products, importer);
  }

  test('ZIP import restores photos and remaps their paths', () async {
    final (products, importer) = await newServices();
    final result = await importer.importFromFilePath(
      await writeZip(includeImage: true),
    );

    expect(result.success, isTrue);
    expect(result.productsImported, 1);
    expect(result.photosImported, 1);
    final product = (await products.getProducts().first).single;
    final newPath = '${tmp.path}/laptop.jpg';
    expect(product.productImageUrl, newPath);
    expect(product.warranties.single.receiptImageUrl, newPath);
    expect(await File(newPath).readAsBytes(), [1, 2, 3]);
  });

  test('photo missing from ZIP leaves the field empty', () async {
    final (products, importer) = await newServices();
    final result = await importer.importFromFilePath(
      await writeZip(includeImage: false),
    );

    expect(result.success, isTrue);
    expect(result.photosImported, 0);
    expect((await products.getProducts().first).single.productImageUrl, isNull);
  });
}
