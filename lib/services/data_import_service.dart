import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:file_picker/file_picker.dart';
import '../models/product_note.dart';
import '../models/product_category.dart';
import '../services/data_export_service.dart';
import '../services/product_service_v2.dart';
import '../utils/app_logger.dart';

/// Service for importing user data from exported files
/// Supports JSON format (matching DataExportService output)
class DataImportService {
  final ProductServiceV2 _productService;

  /// Writes a restored photo to local storage and returns its new path.
  /// Required to restore photos from ZIP backups.
  final Future<String> Function(String fileName, List<int> bytes)? _imageWriter;

  DataImportService({
    required ProductServiceV2 productService,
    Future<String> Function(String fileName, List<int> bytes)? imageWriter,
  }) : _productService = productService,
       _imageWriter = imageWriter;

  /// Pick and import a JSON backup file
  /// Returns ImportResult with success status and statistics
  Future<ImportResult> importFromFile() async {
    try {
      AppLogger.info('[Import] Starting file picker');

      // Pick file
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json', 'zip'],
        dialogTitle: 'Select Warrio Tracker Backup',
      );

      if (result == null || result.files.single.path == null) {
        AppLogger.info('[Import] User cancelled file picker');
        return ImportResult.cancelled();
      }

      final filePath = result.files.single.path!;
      AppLogger.info('[Import] File selected: $filePath');

      // Read and import file
      return await importFromFilePath(filePath);
    } catch (e, stackTrace) {
      AppLogger.error(
        '[Import] File picker failed',
        error: e,
        stackTrace: stackTrace,
      );
      return ImportResult.error('Failed to pick file: ${e.toString()}');
    }
  }

  /// Import data from a specific file path
  Future<ImportResult> importFromFilePath(String filePath) async {
    try {
      AppLogger.info('[Import] Reading file: $filePath');

      // Read file
      final file = File(filePath);
      if (!await file.exists()) {
        return ImportResult.error('File not found: $filePath');
      }

      String content;
      Map<String, ArchiveFile>? images;
      if (p.extension(filePath).toLowerCase() == '.zip') {
        final archive = ZipDecoder().decodeBytes(await file.readAsBytes());
        final dataEntry = archive.findFile(DataExportService.zipDataEntryName);
        if (dataEntry == null) {
          return ImportResult.error(
            'Invalid backup file: ZIP does not contain Warrio data',
          );
        }
        content = utf8.decode(dataEntry.content as List<int>);
        images = {
          for (final entry in archive.files)
            if (entry.isFile &&
                entry.name.startsWith(DataExportService.zipImagesPrefix))
              p.basename(entry.name): entry,
        };
        AppLogger.info('[Import] ZIP read: ${images.length} photos found');
      } else {
        content = await file.readAsString();
      }
      AppLogger.info('[Import] File read successfully, parsing JSON...');

      // Parse JSON
      final jsonData = jsonDecode(content) as Map<String, dynamic>;

      // Validate export format
      final validationError = _validateExportData(jsonData);
      if (validationError != null) {
        return ImportResult.error(validationError);
      }

      // Extract products data
      final productsData = jsonData['products'] as List<dynamic>;
      AppLogger.info(
        '[Import] Found ${productsData.length} products to import',
      );

      // Import products
      final result = (await _importProducts(
        productsData,
        images: images,
      )).withFile(file.uri.pathSegments.last, await file.length());

      AppLogger.info(
        '[Import] Import completed: ${result.productsImported} products, '
        '${result.warrantiesImported} warranties, ${result.skipped} skipped, '
        '${result.errors} errors',
      );

      return result;
    } catch (e, stackTrace) {
      AppLogger.error(
        '[Import] Import failed',
        error: e,
        stackTrace: stackTrace,
      );
      return ImportResult.error('Import failed: ${e.toString()}');
    }
  }

  /// Validate export data structure
  String? _validateExportData(Map<String, dynamic> jsonData) {
    // Check for required fields
    if (!jsonData.containsKey('exportMetadata')) {
      return 'Invalid backup file: Missing export metadata';
    }

    if (!jsonData.containsKey('products')) {
      return 'Invalid backup file: Missing products data';
    }

    final metadata = jsonData['exportMetadata'] as Map<String, dynamic>;

    // Validate export version
    final exportVersion = metadata['exportVersion'] as String?;
    if (exportVersion == null) {
      return 'Invalid backup file: Missing export version';
    }

    // Check if version is supported (currently only 1.0)
    if (exportVersion != '1.0') {
      return 'Unsupported backup file version: $exportVersion. Please update the app.';
    }

    // Validate format
    final format = metadata['format'] as String?;
    if (format != 'JSON') {
      return 'Unsupported backup format: $format';
    }

    return null; // Valid
  }

  /// Import products from JSON data
  Future<ImportResult> _importProducts(
    List<dynamic> productsData, {
    Map<String, ArchiveFile>? images,
  }) async {
    final restoredPhotos = <String, String>{};
    // Photos from a ZIP are written to local storage and the path remapped.
    // Plain JSON imports keep the original path, as before.
    Future<String?> resolveImage(String? originalPath) async {
      if (images == null || originalPath == null || originalPath.isEmpty) {
        return originalPath;
      }
      final basename = p.basename(originalPath);
      final cached = restoredPhotos[basename];
      if (cached != null) return cached;
      final entry = images[basename];
      final writer = _imageWriter;
      if (entry == null || writer == null) return null;
      try {
        final newPath = await writer(basename, entry.content as List<int>);
        restoredPhotos[basename] = newPath;
        return newPath;
      } catch (e) {
        AppLogger.warning('[Import] Failed to restore photo $basename: $e');
        return null;
      }
    }

    int productsImported = 0;
    int warrantiesImported = 0;
    int skipped = 0;
    int errors = 0;
    final errorMessages = <String>[];
    final items = <ImportItemResult>[];

    // Proceed with import
    for (int i = 0; i < productsData.length; i++) {
      try {
        final productJson = productsData[i] as Map<String, dynamic>;
        final productName = productJson['name'] as String? ?? 'Unknown';

        AppLogger.info(
          '[Import] Processing product ${i + 1}/${productsData.length}: $productName',
        );

        // Check if product already exists (by name and purchase date)
        final existingProducts = await _productService.getProducts().first;
        final purchaseDate = DateTime.parse(
          productJson['purchaseDate'] as String,
        );

        final isDuplicate = existingProducts.any(
          (p) =>
              p.name.toLowerCase() == productName.toLowerCase() &&
              p.purchaseDate.year == purchaseDate.year &&
              p.purchaseDate.month == purchaseDate.month &&
              p.purchaseDate.day == purchaseDate.day,
        );

        if (isDuplicate) {
          AppLogger.warning(
            '[Import] Skipping duplicate product: $productName',
          );
          skipped++;
          items.add(
            ImportItemResult(
              name: productName,
              purchaseDate: purchaseDate,
              warrantyCount:
                  (productJson['warranties'] as List<dynamic>?)?.length ?? 0,
              status: ImportItemStatus.skipped,
              reason: 'Same name & purchase date already exists',
            ),
          );
          continue;
        }

        // Parse category
        ProductCategory category;
        try {
          final categoryStr = productJson['category'] as String;
          category = ProductCategory.values.byName(categoryStr);
        } catch (e) {
          AppLogger.warning('[Import] Unknown category, defaulting to other');
          category = ProductCategory.other;
        }

        // Add product with basic info
        final newProductId = await _productService.addProduct(
          name: productJson['name'] as String,
          brand: productJson['brand'] as String?,
          description: productJson['description'] as String?,
          category: category,
          purchaseDate: purchaseDate,
          productImageUrl: await resolveImage(
            productJson['productImageUrl'] as String?,
          ),
          seller: productJson['seller'] as String?,
          model: productJson['model'] as String?,
          serialNumber: productJson['serialNumber'] as String?,
        );

        AppLogger.info(
          '[Import] Created product: $productName with ID: $newProductId',
        );

        // Add warranties for this product
        final warrantiesData = productJson['warranties'] as List<dynamic>;
        for (final warrantyJson in warrantiesData) {
          try {
            await _productService.addWarranty(
              productId: newProductId,
              type: warrantyJson['type'] as String? ?? 'standard',
              startDate: DateTime.parse(warrantyJson['startDate'] as String),
              endDate: DateTime.parse(warrantyJson['endDate'] as String),
              provider: warrantyJson['provider'] as String?,
              receiptImageUrl: await resolveImage(
                warrantyJson['receiptImageUrl'] as String?,
              ),
              notes: warrantyJson['notes'] as String?,
            );
          } catch (e) {
            AppLogger.warning(
              '[Import] Failed to add warranty for $productName: $e',
            );
            // Continue with other warranties
          }
        }

        // Add notes for this product
        final notesData = productJson['notes'] as List<dynamic>? ?? [];
        for (final noteJson in notesData) {
          try {
            final note = ProductNote.fromJson(noteJson as Map<String, dynamic>);
            await _productService.addNote(
              productId: newProductId,
              note: note.note,
              category: note.category,
              date: note.date,
            );
          } catch (e) {
            AppLogger.warning(
              '[Import] Failed to add note for $productName: $e',
            );
            // Continue with other notes
          }
        }

        productsImported++;
        warrantiesImported += warrantiesData.length;
        items.add(
          ImportItemResult(
            name: productName,
            purchaseDate: purchaseDate,
            warrantyCount: warrantiesData.length,
            status: ImportItemStatus.imported,
          ),
        );

        AppLogger.info(
          '[Import] ✅ Imported: $productName with ${warrantiesData.length} warranties',
        );
      } catch (e, stackTrace) {
        errors++;
        final productName =
            (productsData[i] as Map<String, dynamic>)['name'] as String? ??
            'Unknown';
        final errorMsg = 'Failed to import $productName: ${e.toString()}';
        errorMessages.add(errorMsg);
        items.add(
          ImportItemResult(
            name: productName,
            warrantyCount: 0,
            status: ImportItemStatus.failed,
            reason: e.toString(),
          ),
        );
        AppLogger.error(
          '[Import] ❌ Error importing product',
          error: e,
          stackTrace: stackTrace,
        );
      }
    }

    return ImportResult.success(
      productsImported: productsImported,
      warrantiesImported: warrantiesImported,
      skipped: skipped,
      errors: errors,
      errorMessages: errorMessages,
      items: items,
      photosImported: restoredPhotos.length,
    );
  }
}

enum ImportItemStatus { imported, skipped, failed }

/// Outcome for a single product in an import.
class ImportItemResult {
  final String name;
  final DateTime? purchaseDate;
  final int warrantyCount;
  final ImportItemStatus status;
  final String? reason;

  const ImportItemResult({
    required this.name,
    this.purchaseDate,
    required this.warrantyCount,
    required this.status,
    this.reason,
  });
}

/// Result of import operation
class ImportResult {
  final bool success;
  final bool cancelled;
  final bool limitExceeded;
  final int productsImported;
  final int warrantiesImported;
  final int skipped;
  final int errors;
  final List<String> errorMessages;
  final String? errorMessage;
  final List<ImportItemResult> items;
  final String? fileName;
  final int? fileSizeBytes;
  final int photosImported;

  // Limit info
  final int? currentWarrantyCount;
  final int? warrantiesInBackup;
  final int? maxWarranties;
  final int? availableSlots;
  final int? wouldExceed;

  ImportResult({
    required this.success,
    required this.cancelled,
    required this.limitExceeded,
    required this.productsImported,
    required this.warrantiesImported,
    required this.skipped,
    required this.errors,
    required this.errorMessages,
    this.errorMessage,
    this.items = const [],
    this.fileName,
    this.fileSizeBytes,
    this.photosImported = 0,
    this.currentWarrantyCount,
    this.warrantiesInBackup,
    this.maxWarranties,
    this.availableSlots,
    this.wouldExceed,
  });

  factory ImportResult.success({
    required int productsImported,
    required int warrantiesImported,
    required int skipped,
    required int errors,
    required List<String> errorMessages,
    List<ImportItemResult> items = const [],
    int photosImported = 0,
  }) {
    return ImportResult(
      success: true,
      items: items,
      photosImported: photosImported,
      cancelled: false,
      limitExceeded: false,
      productsImported: productsImported,
      warrantiesImported: warrantiesImported,
      skipped: skipped,
      errors: errors,
      errorMessages: errorMessages,
    );
  }

  factory ImportResult.error(String message) {
    return ImportResult(
      success: false,
      cancelled: false,
      limitExceeded: false,
      productsImported: 0,
      warrantiesImported: 0,
      skipped: 0,
      errors: 1,
      errorMessages: [],
      errorMessage: message,
    );
  }

  factory ImportResult.cancelled() {
    return ImportResult(
      success: false,
      cancelled: true,
      limitExceeded: false,
      productsImported: 0,
      warrantiesImported: 0,
      skipped: 0,
      errors: 0,
      errorMessages: [],
    );
  }

  factory ImportResult.limitExceeded({
    required int currentWarrantyCount,
    required int warrantiesInBackup,
    required int maxWarranties,
    required int availableSlots,
    required int wouldExceed,
  }) {
    return ImportResult(
      success: false,
      cancelled: false,
      limitExceeded: true,
      productsImported: 0,
      warrantiesImported: 0,
      skipped: 0,
      errors: 0,
      errorMessages: [],
      currentWarrantyCount: currentWarrantyCount,
      warrantiesInBackup: warrantiesInBackup,
      maxWarranties: maxWarranties,
      availableSlots: availableSlots,
      wouldExceed: wouldExceed,
    );
  }

  ImportResult withFile(String name, int sizeBytes) => ImportResult(
    success: success,
    cancelled: cancelled,
    limitExceeded: limitExceeded,
    productsImported: productsImported,
    warrantiesImported: warrantiesImported,
    skipped: skipped,
    errors: errors,
    errorMessages: errorMessages,
    errorMessage: errorMessage,
    items: items,
    fileName: name,
    fileSizeBytes: sizeBytes,
    photosImported: photosImported,
    currentWarrantyCount: currentWarrantyCount,
    warrantiesInBackup: warrantiesInBackup,
    maxWarranties: maxWarranties,
    availableSlots: availableSlots,
    wouldExceed: wouldExceed,
  );

  bool get hasErrors => errors > 0 || errorMessage != null;

  bool get hasPartialSuccess => success && (skipped > 0 || errors > 0);
}
