import 'dart:convert';
import 'dart:io';
import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:intl/intl.dart';
import '../models/product_model.dart';
import '../services/product_service_v2.dart';
import '../utils/app_logger.dart';

/// Service for exporting user data in various formats
/// Supports JSON, CSV, and human-readable text formats
/// Complies with GDPR/CCPA data portability requirements
class DataExportService {
  final ProductServiceV2 _productService;

  DataExportService({required ProductServiceV2 productService})
    : _productService = productService;

  /// Export all user data as JSON
  /// Returns the file path of the exported data
  Future<String> exportAsJSON() async {
    try {
      AppLogger.info('[Export] Starting JSON export');

      // Get all products
      final products = await _productService.getProducts().first;

      final exportData = _buildExportData(products);

      // Convert to JSON string with pretty printing
      final jsonString = const JsonEncoder.withIndent('  ').convert(exportData);

      // Save to file
      final fileName = 'warrio_backup_${_getTimestamp()}.json';
      final filePath = await _saveToFile(fileName, jsonString);

      AppLogger.info('[Export] JSON export completed: $filePath');
      return filePath;
    } catch (e, stackTrace) {
      AppLogger.error(
        '[Export] JSON export failed',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Export all user data as CSV (comma-separated values)
  /// Returns the file path of the exported data
  Future<String> exportAsCSV() async {
    try {
      AppLogger.info('[Export] Starting CSV export');

      // Get all products
      final products = await _productService.getProducts().first;

      // Create CSV content
      final csvBuffer = StringBuffer();

      // Add header
      csvBuffer.writeln(
        'Product Name,Brand,Category,Purchase Date,Model,Serial Number,'
        'Warranty Type,Warranty Provider,Start Date,End Date,Days Remaining,Status,'
        'Notes,Created Date',
      );

      // Add data rows
      for (final product in products) {
        if (product.warranties.isEmpty) {
          // Product without warranties
          csvBuffer.writeln(
            _escapeCSV([
              product.name,
              product.brand ?? '',
              product.category.displayName,
              _formatDate(product.purchaseDate),
              product.model ?? '',
              product.serialNumber ?? '',
              '', // warranty type
              '', // warranty provider
              '', // start date
              '', // end date
              '', // days remaining
              'No Warranty',
              product.description ?? '',
              _formatDate(product.createdAt),
            ]),
          );
        } else {
          // Product with warranties
          for (final warranty in product.warranties) {
            csvBuffer.writeln(
              _escapeCSV([
                product.name,
                product.brand ?? '',
                product.category.displayName,
                _formatDate(product.purchaseDate),
                product.model ?? '',
                product.serialNumber ?? '',
                warranty.type,
                warranty.provider ?? '',
                _formatDate(warranty.startDate),
                _formatDate(warranty.endDate),
                warranty.daysRemaining.toString(),
                warranty.isExpired ? 'Expired' : 'Active',
                warranty.notes ?? '',
                _formatDate(product.createdAt),
              ]),
            );
          }
        }
      }

      // Save to file
      final fileName = 'warrio_backup_${_getTimestamp()}.csv';
      final filePath = await _saveToFile(fileName, csvBuffer.toString());

      AppLogger.info('[Export] CSV export completed: $filePath');
      return filePath;
    } catch (e, stackTrace) {
      AppLogger.error(
        '[Export] CSV export failed',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Export all user data as human-readable text
  /// Returns the file path of the exported data
  Future<String> exportAsText() async {
    try {
      AppLogger.info('[Export] Starting text export');

      // Get all products
      final products = await _productService.getProducts().first;

      // Create text content
      final textBuffer = StringBuffer();

      // Header
      textBuffer.writeln('═════════════════════════════════════════════════');
      textBuffer.writeln('        WARRIO TRACKER - DATA EXPORT');
      textBuffer.writeln('═════════════════════════════════════════════════');
      textBuffer.writeln('');
      textBuffer.writeln('Export Date: ${_formatDateTime(DateTime.now())}');
      textBuffer.writeln('Total Products: ${products.length}');
      textBuffer.writeln('');

      // Statistics
      final totalWarranties = products.fold<int>(
        0,
        (sum, product) => sum + product.warranties.length,
      );
      final activeWarranties = products.fold<int>(
        0,
        (sum, product) => sum + product.activeWarrantyCount,
      );

      textBuffer.writeln('═════════════════════════════════════════════════');
      textBuffer.writeln('STATISTICS');
      textBuffer.writeln('═════════════════════════════════════════════════');
      textBuffer.writeln('Total Warranties: $totalWarranties');
      textBuffer.writeln('Active Warranties: $activeWarranties');
      textBuffer.writeln(
        'Expired Warranties: ${totalWarranties - activeWarranties}',
      );
      textBuffer.writeln('');

      // Products
      textBuffer.writeln('═════════════════════════════════════════════════');
      textBuffer.writeln('PRODUCTS & WARRANTIES');
      textBuffer.writeln('═════════════════════════════════════════════════');
      textBuffer.writeln('');

      for (var i = 0; i < products.length; i++) {
        final product = products[i];
        textBuffer.writeln('─────────────────────────────────────────────────');
        textBuffer.writeln('Product ${i + 1}/${products.length}');
        textBuffer.writeln('─────────────────────────────────────────────────');
        textBuffer.writeln('Name: ${product.name}');
        if (product.brand != null) {
          textBuffer.writeln('Brand: ${product.brand}');
        }
        textBuffer.writeln('Category: ${product.category.displayName}');
        textBuffer.writeln(
          'Purchase Date: ${_formatDate(product.purchaseDate)}',
        );
        if (product.model != null) {
          textBuffer.writeln('Model: ${product.model}');
        }
        if (product.serialNumber != null) {
          textBuffer.writeln('Serial Number: ${product.serialNumber}');
        }
        if (product.seller != null) {
          textBuffer.writeln('Seller: ${product.seller}');
        }
        if (product.description != null && product.description!.isNotEmpty) {
          textBuffer.writeln('Description: ${product.description}');
        }
        textBuffer.writeln('');

        // Warranties
        if (product.warranties.isEmpty) {
          textBuffer.writeln('  ⚠️  No warranties');
        } else {
          textBuffer.writeln('  WARRANTIES (${product.warranties.length}):');
          textBuffer.writeln('');

          for (var j = 0; j < product.warranties.length; j++) {
            final warranty = product.warranties[j];
            textBuffer.writeln('  Warranty ${j + 1}:');
            textBuffer.writeln('    Type: ${warranty.type}');
            if (warranty.provider != null) {
              textBuffer.writeln('    Provider: ${warranty.provider}');
            }
            textBuffer.writeln(
              '    Start Date: ${_formatDate(warranty.startDate)}',
            );
            textBuffer.writeln(
              '    End Date: ${_formatDate(warranty.endDate)}',
            );
            textBuffer.writeln('    Days Remaining: ${warranty.daysRemaining}');
            textBuffer.writeln(
              '    Status: ${warranty.isExpired ? "❌ Expired" : "✅ Active"}',
            );
            if (warranty.notes != null && warranty.notes!.isNotEmpty) {
              textBuffer.writeln('    Notes: ${warranty.notes}');
            }
            textBuffer.writeln('');
          }
        }

        // Notes
        if (product.notes.isNotEmpty) {
          textBuffer.writeln('  NOTES (${product.notes.length}):');
          textBuffer.writeln('');
          for (var j = 0; j < product.notes.length; j++) {
            final note = product.notes[j];
            textBuffer.writeln('  Note ${j + 1}:');
            textBuffer.writeln('    Date: ${_formatDateTime(note.createdAt)}');
            textBuffer.writeln('    ${note.note}');
            textBuffer.writeln('');
          }
        }

        textBuffer.writeln('');
      }

      textBuffer.writeln('═════════════════════════════════════════════════');
      textBuffer.writeln('        END OF EXPORT');
      textBuffer.writeln('═════════════════════════════════════════════════');

      // Save to file
      final fileName = 'warrio_backup_${_getTimestamp()}.txt';
      final filePath = await _saveToFile(fileName, textBuffer.toString());

      AppLogger.info('[Export] Text export completed: $filePath');
      return filePath;
    } catch (e, stackTrace) {
      AppLogger.error(
        '[Export] Text export failed',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Share exported data file
  Future<void> shareExportFile(String filePath, String format) async {
    try {
      AppLogger.info('[Export] Sharing export file: $filePath');

      await Share.shareXFiles(
        [XFile(filePath)],
        subject: 'Warrio Tracker Data Export',
        text:
            'Your Warrio Tracker data export ($format format) - '
            'Generated on ${_formatDateTime(DateTime.now())}',
      );

      AppLogger.info('[Export] File shared successfully');
    } catch (e, stackTrace) {
      AppLogger.error(
        '[Export] Share failed',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// File name of the data entry inside a ZIP export.
  static const String zipDataEntryName = 'warrio_data.json';

  /// Folder prefix for photos inside a ZIP export.
  static const String zipImagesPrefix = 'images/';

  Map<String, dynamic> _buildExportData(
    List<Product> products, {
    Map<String, dynamic> extraMetadata = const {},
  }) {
    return {
      'exportMetadata': {
        'exportDate': DateTime.now().toIso8601String(),
        'exportVersion': '1.0',
        'appVersion': '1.0.0',
        'format': 'JSON',
        ...extraMetadata,
      },
      'statistics': {
        'totalProducts': products.length,
        'totalWarranties': products.fold<int>(
          0,
          (sum, product) => sum + product.warranties.length,
        ),
        'activeWarranties': products.fold<int>(
          0,
          (sum, product) => sum + product.activeWarrantyCount,
        ),
      },
      'products': products
          .map((product) => _productToExportJson(product))
          .toList(),
    };
  }

  /// Export all data as a ZIP containing the JSON backup plus every product
  /// photo and receipt image. Restorable via [DataImportService].
  Future<String> exportAsZip() async {
    try {
      AppLogger.info('[Export] Starting ZIP export');
      final products = await _productService.getProducts().first;

      final archive = Archive();
      final added = <String>{};
      var missing = 0;
      Future<void> addImage(String? imagePath) async {
        if (imagePath == null || imagePath.isEmpty) return;
        if (imagePath.startsWith('http')) return;
        final basename = p.basename(imagePath);
        if (added.contains(basename)) return;
        final file = File(imagePath);
        if (!await file.exists()) {
          missing++;
          return;
        }
        final bytes = await file.readAsBytes();
        archive.addFile(
          ArchiveFile('$zipImagesPrefix$basename', bytes.length, bytes),
        );
        added.add(basename);
      }

      for (final product in products) {
        await addImage(product.productImageUrl);
        for (final warranty in product.warranties) {
          await addImage(warranty.receiptImageUrl);
        }
      }

      final exportData = _buildExportData(
        products,
        extraMetadata: {'includesPhotos': true, 'photoCount': added.length},
      );
      final jsonBytes = utf8.encode(
        const JsonEncoder.withIndent('  ').convert(exportData),
      );
      archive.addFile(
        ArchiveFile(zipDataEntryName, jsonBytes.length, jsonBytes),
      );

      final zipBytes = ZipEncoder().encode(archive);
      if (zipBytes == null) throw Exception('Failed to create ZIP file');

      final fileName = 'warrio_backup_${_getTimestamp()}.zip';
      final filePath = await _saveBytesToFile(fileName, zipBytes);
      AppLogger.info(
        '[Export] ZIP export completed: $filePath '
        '(${added.length} photos, $missing missing)',
      );
      return filePath;
    } catch (e, stackTrace) {
      AppLogger.error(
        '[Export] ZIP export failed',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Convert product to export JSON format
  Map<String, dynamic> _productToExportJson(Product product) {
    return {
      'id': product.id,
      'name': product.name,
      'brand': product.brand,
      'category': product.category.toJson(),
      'purchaseDate': product.purchaseDate.toIso8601String(),
      'model': product.model,
      'serialNumber': product.serialNumber,
      'seller': product.seller,
      'description': product.description,
      'productImageUrl': product.productImageUrl,
      'createdAt': product.createdAt.toIso8601String(),
      'updatedAt': product.updatedAt.toIso8601String(),
      'warranties': product.warranties.map((w) => w.toJson()).toList(),
      'notes': product.notes.map((n) => n.toJson()).toList(),
    };
  }

  /// Save content to a file. On Android this always uses the app's private
  /// external storage directory (no special permission needed, reliable on
  /// every Android version) rather than the public Downloads folder: direct
  /// writes to `/storage/emulated/0/Download` fail silently under scoped
  /// storage on Android 11+ (API 30+), which is what almost all devices run
  /// today, so attempting it first only produced a misleading "saved to
  /// Downloads" result that wasn't actually true. The exported file is
  /// handed to the OS share sheet right after creation (see
  /// [shareExportFile]), which is how the user actually gets it into
  /// Downloads, Drive, email, etc. if they want it there.
  Future<String> _saveToFile(String fileName, String content) =>
      _saveBytesToFile(fileName, utf8.encode(content));

  Future<String> _saveBytesToFile(String fileName, List<int> bytes) async {
    if (Platform.isAndroid) {
      final directory = await getExternalStorageDirectory();
      if (directory == null) {
        throw Exception('Could not access storage directory');
      }

      final backupsDir = Directory('${directory.path}/WarrioTracker/Backups');
      if (!await backupsDir.exists()) {
        await backupsDir.create(recursive: true);
      }

      final filePath = '${backupsDir.path}/$fileName';
      final file = File(filePath);
      await file.writeAsBytes(bytes, flush: true);

      AppLogger.info('[Export] File saved (Android): $filePath');
      return filePath;
    } else if (Platform.isIOS) {
      // For iOS, save to app documents directory (accessible via Files app)
      final directory = await getApplicationDocumentsDirectory();
      final filePath = '${directory.path}/$fileName';
      final file = File(filePath);
      await file.writeAsBytes(bytes, flush: true);

      AppLogger.info('[Export] File saved (iOS): $filePath');
      return filePath;
    } else {
      // For other platforms, try downloads directory
      final directory = await getDownloadsDirectory();
      if (directory != null) {
        final filePath = '${directory.path}/$fileName';
        final file = File(filePath);
        await file.writeAsBytes(bytes, flush: true);

        AppLogger.info('[Export] File saved: $filePath');
        return filePath;
      } else {
        // Fallback to application documents
        final directory = await getApplicationDocumentsDirectory();
        final filePath = '${directory.path}/$fileName';
        final file = File(filePath);
        await file.writeAsBytes(bytes, flush: true);

        AppLogger.info('[Export] File saved (fallback): $filePath');
        return filePath;
      }
    }
  }

  /// Format date as YYYY-MM-DD
  String _formatDate(DateTime date) {
    return DateFormat('yyyy-MM-dd').format(date);
  }

  /// Format date and time as YYYY-MM-DD HH:mm:ss
  String _formatDateTime(DateTime date) {
    return DateFormat('yyyy-MM-dd HH:mm:ss').format(date);
  }

  /// Get timestamp string for file names
  String _getTimestamp() {
    return DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
  }

  /// Escape CSV fields (handle commas, quotes, newlines)
  String _escapeCSV(List<String> fields) {
    return fields
        .map((field) {
          // Escape quotes by doubling them
          final escaped = field.replaceAll('"', '""');
          // Wrap in quotes if contains comma, quote, or newline
          if (escaped.contains(',') ||
              escaped.contains('"') ||
              escaped.contains('\n')) {
            return '"$escaped"';
          }
          return escaped;
        })
        .join(',');
  }
}
