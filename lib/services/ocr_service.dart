import 'dart:io';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:pdfx/pdfx.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import '../utils/app_logger.dart';

/// Service to handle OCR (Optical Character Recognition) using Google ML Kit
///
/// Features:
/// - Extract text from receipt images (JPEG, PNG)
/// - Extract text from PDF receipts
/// - Works offline (on-device processing)
/// - Free and unlimited usage
/// - Fast processing
///
/// Use cases:
/// - Read warranty duration from receipts
/// - Extract product names from receipts
/// - Extract purchase dates
/// - Extract prices and amounts
class OcrService {
  late final TextRecognizer _textRecognizer;

  /// Initialize OCR service
  void initialize() {
    _textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    AppLogger.info('[OCR] Service initialized');
  }

  /// Extract text from file (auto-detects PDF or image)
  ///
  /// Supports:
  /// - Images: JPEG, PNG
  /// - PDFs: Single or multi-page
  ///
  /// For PDFs, converts first page to image then applies OCR
  Future<Map<String, dynamic>> extractTextFromFile(File file) async {
    final extension = path.extension(file.path).toLowerCase();

    if (extension == '.pdf') {
      AppLogger.info('[OCR] Detected PDF file, converting to image...');
      return await extractTextFromPdf(file);
    } else {
      AppLogger.info('[OCR] Detected image file');
      return await extractTextFromImage(file);
    }
  }

  /// Extract text from PDF file
  ///
  /// Converts first page of PDF to image, then applies OCR
  Future<Map<String, dynamic>> extractTextFromPdf(File pdfFile) async {
    AppLogger.info('[OCR] ========================================');
    AppLogger.info('[OCR] Starting text extraction from PDF...');

    try {
      final startTime = DateTime.now();

      // Open PDF document
      final document = await PdfDocument.openFile(pdfFile.path);
      AppLogger.info('[OCR] PDF opened, pages: ${document.pagesCount}');

      // Get first page
      final page = await document.getPage(1);

      // Render page to image (high DPI for better OCR)
      final pageImage = await page.render(
        width: page.width * 3, // 3x resolution for better quality
        height: page.height * 3,
        format: PdfPageImageFormat.png,
      );

      // Close page and document
      await page.close();
      await document.close();

      if (pageImage == null || pageImage.bytes.isEmpty) {
        throw Exception('Failed to render PDF page to image');
      }

      // Save to temp file
      final tempDir = await getTemporaryDirectory();
      final tempImagePath = path.join(
        tempDir.path,
        'pdf_ocr_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      final tempImageFile = File(tempImagePath);
      await tempImageFile.writeAsBytes(pageImage.bytes);

      AppLogger.info(
        '[OCR] PDF page rendered to PNG (${pageImage.bytes.length} bytes)',
      );

      // Process the image with OCR
      final result = await extractTextFromImage(tempImageFile);

      // Clean up temp file
      try {
        await tempImageFile.delete();
      } catch (e) {
        AppLogger.error('[OCR] Failed to delete temp file', error: e);
      }

      final duration = DateTime.now().difference(startTime);
      AppLogger.info(
        '[OCR] ✅ PDF text extraction completed in ${duration.inMilliseconds}ms',
      );
      AppLogger.info('[OCR] ========================================');

      return result;
    } catch (e, stackTrace) {
      AppLogger.error(
        '[OCR] ❌ PDF text extraction failed',
        error: e,
        stackTrace: stackTrace,
      );
      AppLogger.info('[OCR] ========================================');
      rethrow;
    }
  }

  /// Extract text from image file
  ///
  /// Returns a map containing:
  /// - `rawText`: Full extracted text
  /// - `lines`: List of text lines
  /// - `blocks`: List of text blocks
  /// - `confidence`: Overall confidence score (0-1)
  ///
  /// Example:
  /// ```dart
  /// final result = await ocrService.extractTextFromImage(imageFile);
  /// print(result['rawText']);
  /// ```
  Future<Map<String, dynamic>> extractTextFromImage(File imageFile) async {
    AppLogger.info('[OCR] ========================================');
    AppLogger.info('[OCR] Starting text extraction from image...');

    try {
      final inputImage = InputImage.fromFile(imageFile);
      final startTime = DateTime.now();

      // Perform text recognition
      final RecognizedText recognizedText = await _textRecognizer.processImage(
        inputImage,
      );

      final duration = DateTime.now().difference(startTime);
      AppLogger.info(
        '[OCR] ✅ Text extraction completed in ${duration.inMilliseconds}ms',
      );

      // Extract all text blocks
      final blocks = <Map<String, dynamic>>[];
      final lines = <String>[];

      for (TextBlock block in recognizedText.blocks) {
        final blockData = {
          'text': block.text,
          'rect': {
            'left': block.boundingBox.left,
            'top': block.boundingBox.top,
            'width': block.boundingBox.width,
            'height': block.boundingBox.height,
          },
        };
        blocks.add(blockData);

        // Add lines from this block
        for (TextLine line in block.lines) {
          lines.add(line.text);
        }
      }

      final rawText = recognizedText.text;
      AppLogger.info(
        '[OCR] Extracted ${lines.length} lines, ${blocks.length} blocks',
      );
      AppLogger.info('[OCR] Raw text length: ${rawText.length} characters');
      AppLogger.info('[OCR] ========================================');

      return {
        'rawText': rawText,
        'lines': lines,
        'blocks': blocks,
        'confidence': 1.0, // ML Kit doesn't provide confidence scores
        'processingTimeMs': duration.inMilliseconds,
      };
    } catch (e, stackTrace) {
      AppLogger.error(
        '[OCR] ❌ Text extraction failed',
        error: e,
        stackTrace: stackTrace,
      );
      AppLogger.info('[OCR] ========================================');
      rethrow;
    }
  }

  /// Extract specific information from receipt
  ///
  /// Attempts to find:
  /// - Purchase date
  /// - Total amount
  /// - Store name
  /// - Product names
  /// - Warranty mentions
  ///
  /// Supports both image and PDF files
  ///
  /// Returns a map with extracted data (null if not found)
  Future<Map<String, dynamic>> extractReceiptInfo(File receiptFile) async {
    AppLogger.info('[OCR] Extracting structured receipt information...');

    try {
      // Auto-detect file type and extract text
      final result = await extractTextFromFile(receiptFile);
      final rawText = result['rawText'] as String;
      final lines = result['lines'] as List<String>;

      // Extract structured information
      final date = _extractDate(lines, rawText);
      final amount = _extractAmount(lines, rawText);
      final storeName = _extractStoreName(lines);
      final products = _extractProducts(lines);
      final warrantyDuration = _extractWarrantyDuration(lines, rawText);

      // Calculate confidence score based on what was extracted
      final confidence = _calculateConfidence(
        rawText: rawText,
        lines: lines,
        dateFound: date != null,
        amountFound: amount != null,
        storeNameFound: storeName != null,
        productsFound: products.isNotEmpty,
        warrantyFound: warrantyDuration != null,
      );

      final receiptInfo = {
        'date': date,
        'amount': amount,
        'storeName': storeName,
        'products': products,
        'warrantyDuration': warrantyDuration,
        'confidence': confidence,
        'confidencePercent': (confidence * 100).round(),
      };

      AppLogger.info('[OCR] Extracted receipt info:');
      AppLogger.info(
        '[OCR]   Confidence: ${(confidence * 100).toStringAsFixed(1)}%',
      );
      receiptInfo.forEach((key, value) {
        if (value != null &&
            key != 'confidence' &&
            key != 'confidencePercent') {
          AppLogger.info('[OCR]   $key: $value');
        }
      });

      return receiptInfo;
    } catch (e, stackTrace) {
      AppLogger.error(
        '[OCR] Failed to extract receipt info',
        error: e,
        stackTrace: stackTrace,
      );
      rethrow;
    }
  }

  /// Calculate confidence score based on extraction results
  ///
  /// Returns a score between 0.0 and 1.0
  double _calculateConfidence({
    required String rawText,
    required List<String> lines,
    required bool dateFound,
    required bool amountFound,
    required bool storeNameFound,
    required bool productsFound,
    required bool warrantyFound,
  }) {
    double score = 0.0;

    // Base score: text was extracted (more generous)
    if (rawText.isNotEmpty) {
      score += 0.3; // Increased from 0.2
    }

    // Good number of lines (more generous threshold)
    if (lines.length >= 3) {
      // Reduced from 5
      score += 0.1;
    }

    // Extra bonus for many lines
    if (lines.length >= 8) {
      score += 0.05;
    }

    // Text length indicates quality (more generous)
    if (rawText.length >= 30) {
      // Reduced from 50
      score += 0.1;
    }

    // Extra bonus for long text
    if (rawText.length >= 100) {
      score += 0.05;
    }

    // Key fields found (adjusted weights)
    if (dateFound) score += 0.12; // Reduced from 0.15
    if (amountFound) score += 0.08; // Reduced from 0.1
    if (storeNameFound) score += 0.08; // Reduced from 0.1
    if (productsFound) score += 0.12; // Reduced from 0.15
    if (warrantyFound) score += 0.0; // Warranty is rare, don't penalize

    // Ensure score is between 0 and 1
    return score.clamp(0.0, 1.0);
  }

  /// Extract date from text lines
  String? _extractDate(List<String> lines, String rawText) {
    // Common date patterns in receipts (more patterns)
    final datePatterns = [
      RegExp(r'(\d{1,2}[/-]\d{1,2}[/-]\d{2,4})'), // DD/MM/YYYY, DD-MM-YYYY
      RegExp(r'(\d{2,4}[/-]\d{1,2}[/-]\d{1,2})'), // YYYY/MM/DD, YYYY-MM-DD
      RegExp(r'(\d{1,2}\s+[A-Za-z]{3,9}\s+\d{2,4})'), // DD Month YYYY
      RegExp(r'(\d{1,2}\s*[A-Za-z]{3}\s*\d{2,4})'), // DD Mon YYYY (short month)
      RegExp(
        r'date[:\s]*(\d{1,2}[/-]\d{1,2}[/-]\d{2,4})',
        caseSensitive: false,
      ), // Date: DD/MM/YYYY
      RegExp(r'(\d{1,2}[.]\d{1,2}[.]\d{2,4})'), // DD.MM.YYYY
    ];

    for (final pattern in datePatterns) {
      final match = pattern.firstMatch(rawText);
      if (match != null) {
        return match.group(1) ?? match.group(0);
      }
    }

    return null;
  }

  /// Extract total amount from text lines
  String? _extractAmount(List<String> lines, String rawText) {
    // Look for total amount patterns (more patterns)
    final amountPatterns = [
      RegExp(
        r'total[:\s]*₹?\s*(\d+(?:,\d+)*(?:\.\d{2})?)',
        caseSensitive: false,
      ),
      RegExp(
        r'amount[:\s]*₹?\s*(\d+(?:,\d+)*(?:\.\d{2})?)',
        caseSensitive: false,
      ),
      RegExp(
        r'grand\s*total[:\s]*₹?\s*(\d+(?:,\d+)*(?:\.\d{2})?)',
        caseSensitive: false,
      ),
      RegExp(
        r'net\s*amount[:\s]*₹?\s*(\d+(?:,\d+)*(?:\.\d{2})?)',
        caseSensitive: false,
      ),
      RegExp(r'₹\s*(\d+(?:,\d+)*(?:\.\d{2})?)'), // Any rupee symbol with number
      RegExp(r'rs\.?\s*(\d+(?:,\d+)*(?:\.\d{2})?)', caseSensitive: false),
      RegExp(r'inr\s*(\d+(?:,\d+)*(?:\.\d{2})?)', caseSensitive: false),
      RegExp(
        r'(\d+(?:,\d+)+(?:\.\d{2})?)',
      ), // Large numbers with commas (fallback)
    ];

    for (final pattern in amountPatterns) {
      final match = pattern.firstMatch(rawText);
      if (match != null) {
        return match.group(1) ?? match.group(0);
      }
    }

    return null;
  }

  /// Extract store name (usually first few lines)
  String? _extractStoreName(List<String> lines) {
    if (lines.isEmpty) return null;

    // Store name is usually in first 3 lines
    final possibleNames = lines.take(3).toList();

    // Filter out dates, amounts, and common receipt headers
    for (final line in possibleNames) {
      final cleanLine = line.trim();

      // Skip if it looks like a date, amount, or common header
      if (cleanLine.isEmpty ||
          RegExp(r'^\d+[/-]').hasMatch(cleanLine) ||
          RegExp(
            r'₹|rs\.?|\d+\.\d{2}',
            caseSensitive: false,
          ).hasMatch(cleanLine) ||
          cleanLine.toLowerCase().contains('receipt') ||
          cleanLine.toLowerCase().contains('invoice')) {
        continue;
      }

      // This is likely the store name
      if (cleanLine.length > 2 && cleanLine.length < 50) {
        return cleanLine;
      }
    }

    return lines.isNotEmpty ? lines.first : null;
  }

  /// Extract product names from receipt
  List<String> _extractProducts(List<String> lines) {
    final products = <String>[];

    for (final line in lines) {
      final cleanLine = line.trim();

      // Skip if it looks like a header, date, total, etc.
      if (cleanLine.isEmpty ||
          cleanLine.length < 3 ||
          RegExp(r'^\d+[/-]').hasMatch(cleanLine) ||
          RegExp(
            r'^total|^amount|^subtotal|^tax|^receipt|^invoice',
            caseSensitive: false,
          ).hasMatch(cleanLine)) {
        continue;
      }

      // If line has a price pattern, it might be a product line
      if (RegExp(
        r'₹|rs\.?|\d+\.\d{2}',
        caseSensitive: false,
      ).hasMatch(cleanLine)) {
        // Extract product name (text before price)
        final productName = cleanLine
            .split(RegExp(r'[₹₨]|\brs\.?|\d+\.\d{2}', caseSensitive: false))
            .first
            .trim();
        if (productName.isNotEmpty && productName.length > 2) {
          products.add(productName);
        }
      }
    }

    return products;
  }

  /// Extract warranty duration from text
  String? _extractWarrantyDuration(List<String> lines, String rawText) {
    // Look for warranty mentions
    final warrantyPatterns = [
      RegExp(
        r'warranty[:\s]*(\d+)\s*(year|month|yr|mo|day)s?',
        caseSensitive: false,
      ),
      RegExp(
        r'(\d+)\s*(year|month|yr|mo|day)s?\s*warranty',
        caseSensitive: false,
      ),
      RegExp(
        r'guarantee[:\s]*(\d+)\s*(year|month|yr|mo|day)s?',
        caseSensitive: false,
      ),
    ];

    for (final pattern in warrantyPatterns) {
      final match = pattern.firstMatch(rawText);
      if (match != null) {
        final duration = match.group(1);
        final unit = match.group(2);
        return '$duration $unit';
      }
    }

    return null;
  }

  /// Dispose resources
  void dispose() {
    _textRecognizer.close();
    AppLogger.info('[OCR] Service disposed');
  }
}
