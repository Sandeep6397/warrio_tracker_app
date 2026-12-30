import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import '../../models/product_category.dart';
import '../../services/local_image_service.dart';
import '../../services/storage_manager.dart';
import '../../services/product_service_v2.dart';
import '../../services/rating_service.dart';
import '../../utils/app_colors.dart';
import '../../utils/snackbar_utils.dart';
import '../../utils/image_picker_utils.dart';
import '../../utils/app_logger.dart';
import '../../utils/warranty_types.dart';
import '../../widgets/common/add_warranty_type_dialog.dart';
import '../../widgets/ocr_receipt_scanner.dart';
import '../../widgets/common/receipt_source_sheet.dart';
import '../../widgets/common/progress_lock_overlay.dart';
import 'widgets/edit_form_widgets.dart';
import 'widgets/product_detail_widgets.dart';

enum WarrantyDurationUnit { month, year }

/// Warranty data holder
class WarrantyData {
  final String id;
  String type;
  String provider;
  DateTime startDate;
  DateTime endDate;
  int durationValue;
  WarrantyDurationUnit durationUnit;
  String notes;
  File? receiptImage;
  String? dateError;

  WarrantyData({
    String? id,
    this.type = '',
    this.provider = '',
    required this.startDate,
    required this.endDate,
    this.durationValue = 1,
    this.durationUnit = WarrantyDurationUnit.year,
    this.notes = '',
    this.receiptImage,
    this.dateError,
  }) : id = id ?? DateTime.now().microsecondsSinceEpoch.toString();
}

/// Screen for adding a new product with multiple warranties
class AddProductScreen extends StatefulWidget {
  const AddProductScreen({super.key});

  @override
  State<AddProductScreen> createState() => _AddProductScreenState();
}

class _AddProductScreenState extends State<AddProductScreen> {
  final _formKey = GlobalKey<FormState>();
  ProductServiceV2? _productService;

  /// All selectable warranty types: built-in defaults plus any custom ones
  /// the user has added (persisted per-account, backed up to Drive).
  List<String> get _warrantyTypeOptions => [
    ...kDefaultWarrantyTypes,
    ..._storageManager.customWarrantyTypeNames,
  ];

  String? _selectedWarrantyTypeValue(WarrantyData warranty) {
    if (warranty.type.isEmpty) return null;
    return warranty.type;
  }

  Future<void> _handleWarrantyTypeChanged(
    WarrantyData warranty,
    String? value,
  ) async {
    if (value == kAddWarrantyTypeValue) {
      final newType = await showAddWarrantyTypeDialog(
        context,
        storageManager: _storageManager,
        existingTypes: _warrantyTypeOptions,
      );
      if (newType == null || !mounted) return;
      setState(() {
        warranty.type = newType;
      });
      return;
    }
    setState(() {
      warranty.type = value ?? '';
    });
  }

  late StorageManager _storageManager;
  late LocalImageService _imageService;

  // Product fields
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _brandController = TextEditingController();
  final TextEditingController _sellerController = TextEditingController();
  final TextEditingController _modelController = TextEditingController();
  final TextEditingController _serialNumberController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  ProductCategory _selectedCategory = ProductCategory.electronics;
  DateTime _purchaseDate = DateTime.now();
  File? _productImage;
  bool _isLoading = false;
  final ValueNotifier<String> _loadingMessageNotifier = ValueNotifier<String>(
    'Adding product...',
  );

  // Multiple warranties support
  List<WarrantyData> _warranties = [];

  // Track if form is valid
  bool _isFormValid = false;

  void _onFormChanged() {
    if (mounted) {
      setState(() {
        // Check if product name is filled (required field)
        _isFormValid = _nameController.text.trim().isNotEmpty;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_onFormChanged);
    _brandController.addListener(_onFormChanged);
    _sellerController.addListener(_onFormChanged);
    _modelController.addListener(_onFormChanged);
    _serialNumberController.addListener(_onFormChanged);
    _descriptionController.addListener(_onFormChanged);
    // Add one default warranty
    _addWarranty();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Only initialize once
    _productService ??= Provider.of<ProductServiceV2>(context, listen: false);
    _storageManager = Provider.of<StorageManager>(context, listen: false);
    _imageService = _storageManager.imageService;
  }

  void _addWarranty() {
    setState(() {
      _warranties.add(
        WarrantyData(
          startDate: _purchaseDate,
          endDate: _addDuration(_purchaseDate, 1, WarrantyDurationUnit.year),
          durationValue: 1,
          durationUnit: WarrantyDurationUnit.year,
        ),
      );
    });
  }

  void _removeWarranty(int index) {
    if (_warranties.length > 1) {
      setState(() {
        _warranties.removeAt(index);
      });
    }
  }

  @override
  void dispose() {
    _nameController.removeListener(_onFormChanged);
    _brandController.removeListener(_onFormChanged);
    _sellerController.removeListener(_onFormChanged);
    _modelController.removeListener(_onFormChanged);
    _serialNumberController.removeListener(_onFormChanged);
    _descriptionController.removeListener(_onFormChanged);
    _nameController.dispose();
    _brandController.dispose();
    _sellerController.dispose();
    _modelController.dispose();
    _serialNumberController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _pickProductImage() async {
    try {
      final XFile? image = await ImagePickerUtils.pickImage(
        context,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );

      if (image != null) {
        setState(() {
          _productImage = File(image.path);
        });
      }
    } catch (e) {
      if (mounted) {
        SnackBarUtils.showError(context, 'Failed to pick image');
      }
    }
  }

  /// Scan receipt and auto-fill product information
  Future<void> _scanReceipt() async {
    AppLogger.info('[AddProduct] Opening OCR receipt scanner...');

    try {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => OcrReceiptScanner(
            onReceiptScanned: (receiptInfo) {
              AppLogger.info(
                '[AddProduct] Receipt scanned, auto-filling fields...',
              );
              _autoFillFromReceipt(receiptInfo);
            },
          ),
        ),
      );
    } catch (e) {
      AppLogger.error('[AddProduct] Failed to open OCR scanner', error: e);
      if (mounted) {
        SnackBarUtils.showError(context, 'Failed to open receipt scanner');
      }
    }
  }

  /// Auto-fill form fields from scanned receipt data
  void _autoFillFromReceipt(Map<String, dynamic> receiptInfo) {
    AppLogger.info('[AddProduct] Auto-filling form with receipt data...');

    bool anyFieldFilled = false;

    setState(() {
      // Fill product name from first product found
      if (receiptInfo['products'] != null &&
          (receiptInfo['products'] as List).isNotEmpty) {
        final productName = (receiptInfo['products'] as List).first;
        if (productName.isNotEmpty) {
          _nameController.text = productName;
          anyFieldFilled = true;
          AppLogger.info('[AddProduct] Product name filled: $productName');
        }
      }

      // Fill seller/store name
      if (receiptInfo['storeName'] != null &&
          (receiptInfo['storeName'] as String).isNotEmpty) {
        _sellerController.text = receiptInfo['storeName'];
        anyFieldFilled = true;
        AppLogger.info(
          '[AddProduct] Seller filled: ${receiptInfo['storeName']}',
        );
      }

      // Update purchase date if found
      if (receiptInfo['date'] != null) {
        try {
          final dateStr = receiptInfo['date'] as String;
          final parsedDate = _parseDate(dateStr);
          if (parsedDate != null) {
            _purchaseDate = parsedDate;

            // Update all warranty start dates to match purchase date
            for (var warranty in _warranties) {
              warranty.startDate = _purchaseDate;
              warranty.endDate = _addDuration(
                _purchaseDate,
                warranty.durationValue,
                warranty.durationUnit,
              );
            }

            anyFieldFilled = true;
            AppLogger.info('[AddProduct] Purchase date filled: $parsedDate');
          }
        } catch (e) {
          AppLogger.error('[AddProduct] Failed to parse date', error: e);
        }
      }

      // Fill warranty duration if found
      if (receiptInfo['warrantyDuration'] != null && _warranties.isNotEmpty) {
        try {
          final warrantyStr = receiptInfo['warrantyDuration'] as String;
          final duration = _parseWarrantyDuration(warrantyStr);
          if (duration != null) {
            _warranties[0].durationValue = duration['value']!;
            _warranties[0].durationUnit = duration['unit']!;
            _warranties[0].endDate = _addDuration(
              _warranties[0].startDate,
              duration['value']!,
              duration['unit']!,
            );
            anyFieldFilled = true;
            AppLogger.info(
              '[AddProduct] Warranty duration filled: $warrantyStr',
            );
          }
        } catch (e) {
          AppLogger.error(
            '[AddProduct] Failed to parse warranty duration',
            error: e,
          );
        }
      }
    });

    // Get confidence score
    final confidencePercent = receiptInfo['confidencePercent'] as int? ?? 0;

    // Show success message if any field was filled
    if (anyFieldFilled && mounted) {
      final confidenceEmoji = confidencePercent >= 75
          ? '✨'
          : confidencePercent >= 50
          ? '👍'
          : '⚠️';
      SnackBarUtils.showSuccess(
        context,
        '$confidenceEmoji Receipt scanned ($confidencePercent% confidence). Review and save.',
      );
    } else if (mounted) {
      SnackBarUtils.showWarning(
        context,
        'Could not extract much data from receipt. Please fill manually.',
      );
    }
  }

  /// Parse date string in various formats
  DateTime? _parseDate(String dateStr) {
    // Try common date formats
    final patterns = [
      // DD/MM/YYYY, DD-MM-YYYY
      RegExp(r'(\d{1,2})[/-](\d{1,2})[/-](\d{2,4})'),
      // YYYY/MM/DD, YYYY-MM-DD
      RegExp(r'(\d{4})[/-](\d{1,2})[/-](\d{1,2})'),
    ];

    for (final pattern in patterns) {
      final match = pattern.firstMatch(dateStr);
      if (match != null) {
        try {
          int day, month, year;

          // Check if year is first (YYYY-MM-DD format)
          if (match.group(1)!.length == 4) {
            year = int.parse(match.group(1)!);
            month = int.parse(match.group(2)!);
            day = int.parse(match.group(3)!);
          } else {
            // DD/MM/YYYY format
            day = int.parse(match.group(1)!);
            month = int.parse(match.group(2)!);
            year = int.parse(match.group(3)!);

            // Handle 2-digit year
            if (year < 100) {
              year += 2000;
            }
          }

          // Validate
          if (month >= 1 && month <= 12 && day >= 1 && day <= 31) {
            return DateTime(year, month, day);
          }
        } catch (e) {
          continue;
        }
      }
    }

    return null;
  }

  /// Parse warranty duration string
  Map<String, dynamic>? _parseWarrantyDuration(String durationStr) {
    // Look for patterns like "1 year", "6 months", "12 mo", etc.
    final pattern = RegExp(
      r'(\d+)\s*(year|month|yr|mo)s?',
      caseSensitive: false,
    );
    final match = pattern.firstMatch(durationStr);

    if (match != null) {
      final value = int.parse(match.group(1)!);
      final unit = match.group(2)!.toLowerCase();

      if (unit.startsWith('y')) {
        return {'value': value, 'unit': WarrantyDurationUnit.year};
      } else {
        return {'value': value, 'unit': WarrantyDurationUnit.month};
      }
    }

    return null;
  }

  bool _isPDF(File? file) {
    if (file == null) return false;
    return file.path.toLowerCase().endsWith('.pdf');
  }

  DateTime _addDuration(
    DateTime startDate,
    int durationValue,
    WarrantyDurationUnit durationUnit,
  ) {
    final totalMonths = durationUnit == WarrantyDurationUnit.year
        ? durationValue * 12
        : durationValue;
    return _addMonths(startDate, totalMonths);
  }

  DateTime _addMonths(DateTime date, int monthsToAdd) {
    final targetMonthIndex = (date.month - 1) + monthsToAdd;
    final targetYear = date.year + (targetMonthIndex ~/ 12);
    final targetMonth = (targetMonthIndex % 12) + 1;
    final maxDay = _daysInMonth(targetYear, targetMonth);
    final targetDay = date.day > maxDay ? maxDay : date.day;

    return DateTime(
      targetYear,
      targetMonth,
      targetDay,
      date.hour,
      date.minute,
      date.second,
      date.millisecond,
      date.microsecond,
    );
  }

  int _daysInMonth(int year, int month) {
    if (month == 12) {
      return DateTime(year + 1, 1, 0).day;
    }
    return DateTime(year, month + 1, 0).day;
  }

  Future<void> _pickReceiptImage(int warrantyIndex) async {
    try {
      // Show dialog to choose between Camera, Gallery, or PDF
      final choice = await showReceiptSourceSheet(context);

      if (choice == null) return;

      if (choice == 'camera' || choice == 'gallery') {
        final source = choice == 'camera'
            ? ImageSource.camera
            : ImageSource.gallery;
        final XFile? image = await ImagePickerUtils.pickImageFromSource(
          context,
          source,
          maxWidth: 1200,
          maxHeight: 1200,
          imageQuality: 85,
          validateSize: true,
        );

        if (image != null) {
          setState(() {
            _warranties[warrantyIndex].receiptImage = File(image.path);
          });

          if (mounted) {}
        }
      } else if (choice == 'pdf') {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['pdf'],
        );

        if (result != null && result.files.single.path != null) {
          // Check file size (max 10MB to match storage rules)
          final pdfFile = File(result.files.single.path!);
          final int fileSizeBytes = await pdfFile.length();
          const int maxFileSizeBytes = 10 * 1024 * 1024; // 10MB

          if (fileSizeBytes > maxFileSizeBytes) {
            final double fileSizeMB = fileSizeBytes / (1024 * 1024);
            if (mounted) {
              SnackBarUtils.showError(
                context,
                'PDF size (${fileSizeMB.toStringAsFixed(2)} MB) exceeds 10 MB limit. Please choose a smaller file.',
              );
            }
            return;
          }

          setState(() {
            _warranties[warrantyIndex].receiptImage = pdfFile;
          });

          if (mounted) {}
        }
      }
    } catch (e) {
      if (mounted) {
        AppLogger.error('[AddProduct] Failed to select file', error: e);
        SnackBarUtils.showError(context, 'Failed to select file');
      }
    }
  }

  Future<void> _selectDate(
    BuildContext context, {
    required DateTime initialDate,
    required Function(DateTime) onDateSelected,
    DateTime? firstDate,
    DateTime? lastDate,
  }) async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate ?? DateTime(2000),
      lastDate: lastDate ?? DateTime(2100),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
              primary: AppColors.primary,
              onPrimary: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      onDateSelected(picked);
    }
  }

  Future<void> _saveProduct() async {
    AppLogger.info('[AddProduct] _saveProduct called');

    if (_isLoading) {
      AppLogger.info('[AddProduct] Save already in progress, returning');
      return;
    }

    // Safety reset in case a previous interrupted save left stale UI state.
    _loadingMessageNotifier.value = 'Adding product...';

    if (!_formKey.currentState!.validate()) {
      AppLogger.info('[AddProduct] Form validation failed, returning');
      return;
    }

    // Validate warranties
    for (int i = 0; i < _warranties.length; i++) {
      final warranty = _warranties[i];
      if (warranty.type.trim().isEmpty) {
        SnackBarUtils.showError(context, 'Warranty ${i + 1}: Type is required');
        return;
      }
      // Date validation is now handled inline
      if (warranty.dateError != null) {
        return;
      }
    }

    // Dismiss keyboard only after all validation passes
    FocusScope.of(context).unfocus();

    setState(() => _isLoading = true);

    // Let the overlay render before heavy operations
    await Future.delayed(const Duration(milliseconds: 100));

    AppLogger.info('[AddProduct] Starting async operations');

    final loadingStartedAt = DateTime.now();

    try {
      final storageManager = Provider.of<StorageManager>(
        context,
        listen: false,
      );
      final userId = storageManager.userId;

      // Step 1: Add product
      final productId = await _productService!.addProduct(
        name: _nameController.text.trim(),
        brand: _brandController.text.trim().isEmpty
            ? null
            : _brandController.text.trim(),
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        category: _selectedCategory,
        purchaseDate: _purchaseDate,
        productImageUrl: null,
        seller: _sellerController.text.trim().isEmpty
            ? null
            : _sellerController.text.trim(),
        model: _modelController.text.trim().isEmpty
            ? null
            : _modelController.text.trim(),
        serialNumber: _serialNumberController.text.trim().isEmpty
            ? null
            : _serialNumberController.text.trim(),
      );

      // Step 2: Upload product image if selected
      if (_productImage != null) {
        _loadingMessageNotifier.value = 'Uploading product image...';
        try {
          // Upload image to storage (stored locally on the device)
          final productImageUrl = await _imageService.saveProductImage(
            userId: userId,
            productId: productId,
            imageFile: _productImage!,
          );

          await _productService!.updateProduct(
            productId: productId,
            productImageUrl: productImageUrl,
          );
        } catch (e, stackTrace) {
          AppLogger.warning('[AddProduct] Failed to upload product image: $e');
          AppLogger.warning('[AddProduct] Stack trace: $stackTrace');
          // Don't show snackbar here - product was already added successfully
        }
      }

      // Step 3: Add all warranties
      for (int i = 0; i < _warranties.length; i++) {
        final warranty = _warranties[i];

        _loadingMessageNotifier.value = _warranties.length == 1
            ? 'Adding warranty...'
            : 'Adding warranty ${i + 1} of ${_warranties.length}...';
        final warrantyId = await _productService!.addWarranty(
          productId: productId,
          type: warranty.type.trim(),
          provider: warranty.provider.trim().isEmpty
              ? (_brandController.text.trim().isEmpty
                    ? 'Manufacturer'
                    : _brandController.text.trim())
              : warranty.provider.trim(),
          startDate: warranty.startDate,
          endDate: warranty.endDate,
          receiptImageUrl: null,
          notes: warranty.notes.trim().isEmpty ? null : warranty.notes.trim(),
        );

        // Upload receipt image if selected
        if (warranty.receiptImage != null) {
          _loadingMessageNotifier.value = _warranties.length == 1
              ? 'Uploading receipt...'
              : 'Uploading receipt ${i + 1} of ${_warranties.length}...';
          try {
            // Save image locally
            final receiptImageUrl = await _imageService.saveReceiptImage(
              userId: userId,
              productId: productId,
              warrantyId: warrantyId,
              imageFile: warranty.receiptImage!,
            );

            await _productService!.updateWarranty(
              productId: productId,
              warrantyId: warrantyId,
              receiptImageUrl: receiptImageUrl,
            );
          } catch (e) {
            AppLogger.warning('[AddProduct] Failed to upload receipt image');
            if (mounted) {
              SnackBarUtils.showWarning(
                context,
                'Warranty added but receipt upload failed',
              );
            }
          }
        }
      }

      if (mounted) {
        // Keep loader visible briefly so users can perceive feedback
        // even when local storage returns immediately.
        const minLoaderDuration = Duration(milliseconds: 450);
        final elapsed = DateTime.now().difference(loadingStartedAt);
        if (elapsed < minLoaderDuration) {
          await Future.delayed(minLoaderDuration - elapsed);
        }

        // Record product added for rating service
        final ratingService = RatingService();
        await ratingService.recordProductAdded();

        // Check if we should show rating prompt
        _checkAndShowRatingPrompt();

        // Close the add product screen and return success
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        AppLogger.error('[AddProduct] Failed to add product', error: e);

        SnackBarUtils.showError(context, 'Failed to add product');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  /// Check if we should show rating prompt after adding product
  Future<void> _checkAndShowRatingPrompt() async {
    // Wait a bit to let the screen close
    await Future.delayed(const Duration(milliseconds: 800));

    if (!mounted) return;

    final ratingService = RatingService();

    // Check if we should show the prompt
    final shouldShow = await ratingService.shouldShowPrompt(
      currentVersion: '1.0.0',
    );

    if (shouldShow && mounted) {
      // Show the native rating dialog
      await ratingService.requestRating(currentVersion: '1.0.0');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hairline = scheme.outline.withValues(alpha: 0.14);
    final canSave = !_isLoading && _isFormValid;

    return PopScope(
      canPop: !_isLoading,
      child: Scaffold(
        body: Stack(
          children: [
            SafeArea(
              child: Column(
                children: [
                  // Header: Cancel | Add New Product | Scan
                  Container(
                    padding: const EdgeInsets.fromLTRB(6, 6, 12, 6),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      border: Border(bottom: BorderSide(color: hairline)),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 92,
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: _isLoading
                                  ? null
                                  : () => Navigator.pop(context),
                              icon: const Icon(Icons.close_rounded, size: 18),
                              label: const Text('Cancel', softWrap: false),
                              style: TextButton.styleFrom(
                                foregroundColor: scheme.onSurfaceVariant,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                minimumSize: const Size(0, 36),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                textStyle: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              Text(
                                'Add New Product',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: scheme.onSurface,
                                ),
                              ),
                              Text(
                                'Product & Warranties',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 86,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: Tooltip(
                              message: 'Scan Receipt',
                              child: TextButton.icon(
                                onPressed: _isLoading ? null : _scanReceipt,
                                icon: const Icon(
                                  Icons.document_scanner_outlined,
                                  size: 16,
                                ),
                                label: const Text('Scan', softWrap: false),
                                style: TextButton.styleFrom(
                                  backgroundColor: AppColors.primary.withValues(
                                    alpha: 0.1,
                                  ),
                                  foregroundColor: AppColors.primary,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                  minimumSize: const Size(0, 36),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  textStyle: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  Expanded(
                    child: Form(
                      key: _formKey,
                      child: ListView(
                        padding: const EdgeInsets.all(16),
                        children: [
                          _buildProductImagePicker(),
                          const SizedBox(height: 16),
                          _buildProductInfoCard(),
                          const SizedBox(height: 16),
                          _buildWarrantiesHeaderCard(),
                          const SizedBox(height: 12),
                          ..._buildWarrantyList(),
                          _buildAddWarrantyButton(),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ),

                  // Sticky save button
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).cardColor,
                      border: Border(top: BorderSide(color: hairline)),
                    ),
                    child: SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton.icon(
                        onPressed: canSave ? _saveProduct : null,
                        icon: const Icon(
                          Icons.check_circle_outline_rounded,
                          size: 18,
                        ),
                        label: const Text('Save Product & Warranties'),
                        style: ElevatedButton.styleFrom(
                          elevation: 0,
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: AppColors.primary.withValues(
                            alpha: 0.35,
                          ),
                          disabledForegroundColor: Colors.white.withValues(
                            alpha: 0.85,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_isLoading)
              ValueListenableBuilder<String>(
                valueListenable: _loadingMessageNotifier,
                builder: (context, message, _) => ProgressLockOverlay(
                  title: message,
                  subtitle: 'Saving to this device',
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductImagePicker() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: detailCardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EditFieldLabel(
            'Add Product Photo',
            trailing: Text(
              'Optional',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ),
          ),
          if (_productImage == null)
            _buildTapTile(
              icon: Icons.add_photo_alternate_outlined,
              title: 'Tap to select an image',
              subtitle: 'JPG or PNG product photo',
              onTap: _isLoading ? null : _pickProductImage,
            )
          else
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                children: [
                  Image.file(
                    _productImage!,
                    width: double.infinity,
                    height: 160,
                    fit: BoxFit.cover,
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.65),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: _isLoading
                            ? null
                            : () => setState(() => _productImage = null),
                        child: const Padding(
                          padding: EdgeInsets.all(7),
                          child: Icon(
                            Icons.close_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// Dashed-style "tap to select" tile used for photo and receipt pickers.
  Widget _buildTapTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback? onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: AppColors.primary.withValues(alpha: 0.03),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: scheme.outline.withValues(alpha: 0.3),
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: AppColors.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProductInfoCard() {
    return EditSectionCard(
      title: 'Product Information',
      children: [
        EditTextField(
          label: 'Product Name',
          required: true,
          controller: _nameController,
          enabled: !_isLoading,
          hint: 'e.g., iPhone 15 Pro',
          onChanged: (_) => _onFormChanged(),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Please enter product name';
            }
            return null;
          },
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: EditTextField(
                label: 'Brand',
                optional: true,
                controller: _brandController,
                enabled: !_isLoading,
                hint: 'e.g., Apple',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: EditTextField(
                label: 'Seller/Store',
                optional: true,
                controller: _sellerController,
                enabled: !_isLoading,
                hint: 'e.g., Amazon',
              ),
            ),
          ],
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: EditTextField(
                label: 'Model',
                optional: true,
                controller: _modelController,
                enabled: !_isLoading,
                hint: 'e.g., A2848',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: EditTextField(
                label: 'Serial Number',
                optional: true,
                controller: _serialNumberController,
                enabled: !_isLoading,
                hint: 'e.g., SN123456789',
              ),
            ),
          ],
        ),
        _buildCategorySelector(),
        EditDateField(
          label: 'Purchase Date',
          date: _purchaseDate,
          onTap: _isLoading
              ? null
              : () => _selectDate(
                  context,
                  initialDate: _purchaseDate,
                  onDateSelected: (date) =>
                      setState(() => _purchaseDate = date),
                ),
        ),
        EditTextField(
          label: 'Description',
          optional: true,
          controller: _descriptionController,
          enabled: !_isLoading,
          maxLines: 2,
          hint: 'Add product details or notes',
        ),
      ],
    );
  }

  Widget _buildCategorySelector() {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const EditFieldLabel('Category'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: ProductCategory.values.map((category) {
            final isSelected = _selectedCategory == category;
            return Material(
              color: isSelected
                  ? category.color.withValues(alpha: 0.12)
                  : scheme.onSurface.withValues(alpha: 0.035),
              shape: StadiumBorder(
                side: BorderSide(
                  color: isSelected
                      ? category.color
                      : scheme.outline.withValues(alpha: 0.22),
                  width: isSelected ? 1.5 : 1,
                ),
              ),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: _isLoading
                    ? null
                    : () => setState(() => _selectedCategory = category),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        category.icon,
                        size: 15,
                        color: isSelected
                            ? category.color
                            : scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        category.displayName,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isSelected
                              ? FontWeight.w700
                              : FontWeight.w600,
                          color: isSelected
                              ? category.color
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildWarrantiesHeaderCard() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: detailCardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Warranties (${_warranties.length})',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(width: 8),
              const EditTag(
                'Multiple',
                icon: Icons.star_rounded,
                color: AppColors.warning,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Add multiple warranties - general, motor, extended, etc.',
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildWarrantyList() {
    return List.generate(_warranties.length, (index) {
      final warranty = _warranties[index];
      return Padding(
        key: ValueKey(warranty.id),
        padding: const EdgeInsets.only(bottom: 12),
        child: _buildWarrantyCard(warranty, index),
      );
    });
  }

  Widget _buildReceiptPicker(WarrantyData warranty, int index) {
    final scheme = Theme.of(context).colorScheme;
    final file = warranty.receiptImage;
    if (file == null) {
      return _buildTapTile(
        icon: Icons.note_add_outlined,
        title: 'Tap to select image or PDF',
        subtitle: 'Take Photo, Gallery or PDF',
        onTap: _isLoading ? null : () => _pickReceiptImage(index),
      );
    }

    final isPdf = _isPDF(file);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.success.withValues(alpha: 0.35),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: isPdf
                ? const Icon(
                    Icons.picture_as_pdf_outlined,
                    color: AppColors.error,
                    size: 22,
                  )
                : Image.file(file, fit: BoxFit.cover),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isPdf ? 'PDF Document' : 'Image',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  file.path.split(Platform.pathSeparator).last,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          EditSlotButton(
            icon: Icons.close_rounded,
            tooltip: 'Remove attachment',
            destructive: true,
            onPressed: _isLoading
                ? null
                : () => setState(() => warranty.receiptImage = null),
          ),
        ],
      ),
    );
  }

  Widget _buildWarrantyCard(WarrantyData warranty, int index) {
    final scheme = Theme.of(context).colorScheme;
    // Include the warranty's current type even if it isn't one of the
    // known options yet (e.g. a custom type saved before this device synced
    // its custom types, or restored from an older backup), so the dropdown
    // always has a matching item for the current value.
    final typeOptions = <String>[
      ..._warrantyTypeOptions,
      if (warranty.type.isNotEmpty &&
          !_warrantyTypeOptions.contains(warranty.type))
        warranty.type,
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: detailCardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header: number badge + "Warranty N" + delete
          Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${index + 1}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Warranty ${index + 1}',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              if (_warranties.length > 1)
                IconButton(
                  tooltip: 'Delete Warranty ${index + 1}',
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  color: AppColors.error,
                  visualDensity: VisualDensity.compact,
                  onPressed: _isLoading ? null : () => _removeWarranty(index),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Divider(
              height: 1,
              color: scheme.outline.withValues(alpha: 0.14),
            ),
          ),

          const EditFieldLabel('Add Receipt/Certificate'),
          _buildReceiptPicker(warranty, index),
          const SizedBox(height: 14),

          const EditFieldLabel('Warranty Type', required: true),
          DropdownButtonFormField<String>(
            value: _selectedWarrantyTypeValue(warranty),
            isExpanded: true,
            menuMaxHeight: 320,
            borderRadius: BorderRadius.circular(14),
            icon: Icon(
              Icons.keyboard_arrow_down_rounded,
              color: scheme.onSurfaceVariant,
            ),
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
            onChanged: _isLoading
                ? null
                : (value) => _handleWarrantyTypeChanged(warranty, value),
            items: [
              ...typeOptions.map(
                (type) =>
                    DropdownMenuItem<String>(value: type, child: Text(type)),
              ),
              DropdownMenuItem<String>(
                value: kAddWarrantyTypeValue,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, size: 18, color: AppColors.primary),
                    const SizedBox(width: 6),
                    Text(
                      'Add New Type',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            decoration: editInputDecoration(
              context,
              hint: 'Select warranty type',
            ),
          ),
          const SizedBox(height: 14),

          const EditFieldLabel('Provider', optional: true),
          TextFormField(
            initialValue: warranty.provider,
            enabled: !_isLoading,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            onChanged: (value) {
              setState(() {
                warranty.provider = value;
              });
            },
            decoration: editInputDecoration(
              context,
              hint: 'e.g., Manufacturer, Extended Coverage Co.',
            ),
          ),
          const SizedBox(height: 14),

          EditDateField(
            label: 'Start Date',
            date: warranty.startDate,
            onTap: _isLoading
                ? null
                : () => _selectDate(
                    context,
                    initialDate: warranty.startDate,
                    onDateSelected: (date) {
                      setState(() {
                        warranty.startDate = date;
                        warranty.endDate = _addDuration(
                          warranty.startDate,
                          warranty.durationValue,
                          warranty.durationUnit,
                        );
                        warranty.dateError = null;
                      });
                    },
                  ),
          ),
          const SizedBox(height: 14),
          _buildWarrantyDurationInput(warranty),
          const SizedBox(height: 14),
          EditDateField(
            label: 'End Date',
            date: warranty.endDate,
            labelTrailing: const EditTag(
              'Auto',
              icon: Icons.lock_outline_rounded,
            ),
          ),
          if (warranty.dateError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Text(
                warranty.dateError!,
                style: const TextStyle(
                  color: AppColors.error,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const SizedBox(height: 14),

          const EditFieldLabel('Notes', optional: true),
          TextFormField(
            initialValue: warranty.notes,
            enabled: !_isLoading,
            maxLines: 2,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            onChanged: (value) {
              setState(() {
                warranty.notes = value;
              });
            },
            decoration: editInputDecoration(
              context,
              hint: 'Coverage details, terms, exclusions...',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddWarrantyButton() {
    return Material(
      color: AppColors.primary.withValues(alpha: 0.05),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: AppColors.primary.withValues(alpha: 0.4),
          width: 1.5,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: _isLoading ? null : _addWarranty,
        child: const SizedBox(
          height: 48,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.add_circle_outline,
                color: AppColors.primary,
                size: 20,
              ),
              SizedBox(width: 8),
              Text(
                'Add Another Warranty',
                style: TextStyle(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildWarrantyDurationInput(WarrantyData warranty) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const EditFieldLabel('Duration', required: true),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                key: ValueKey('duration-${warranty.id}'),
                initialValue: warranty.durationValue.toString(),
                keyboardType: TextInputType.number,
                enabled: !_isLoading,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
                decoration: editInputDecoration(context, hint: 'e.g., 12'),
                onChanged: (value) {
                  final parsed = int.tryParse(value.trim());
                  setState(() {
                    if (parsed == null || parsed <= 0) {
                      warranty.dateError = 'Enter a valid warranty duration';
                      return;
                    }
                    warranty.durationValue = parsed;
                    warranty.endDate = _addDuration(
                      warranty.startDate,
                      warranty.durationValue,
                      warranty.durationUnit,
                    );
                    warranty.dateError = null;
                  });
                },
              ),
            ),
            const SizedBox(width: 10),
            Builder(
              builder: (context) {
                final narrow = MediaQuery.sizeOf(context).width < 340;
                return SizedBox(
                  width: narrow ? 92 : 140,
                  child: EditSegmentedToggle<WarrantyDurationUnit>(
                    options: WarrantyDurationUnit.values,
                    selected: warranty.durationUnit,
                    labelOf: (u) => u == WarrantyDurationUnit.month
                        ? (narrow ? 'M' : 'Month')
                        : (narrow ? 'Y' : 'Year'),
                    onChanged: _isLoading
                        ? null
                        : (value) => setState(() {
                            warranty.durationUnit = value;
                            warranty.endDate = _addDuration(
                              warranty.startDate,
                              warranty.durationValue,
                              warranty.durationUnit,
                            );
                            warranty.dateError = null;
                          }),
                  ),
                );
              },
            ),
          ],
        ),
      ],
    );
  }
}
