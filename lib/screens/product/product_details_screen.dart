import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import '../../models/product_category.dart';
import '../../models/product_model.dart';
import '../../models/warranty_model.dart';
import '../../models/product_note.dart';
import '../../services/product_service_v2.dart';
import '../../services/local_image_service.dart';
import '../../services/storage_manager.dart';
import '../../utils/app_colors.dart';
import '../../utils/app_text_styles.dart';
import '../../utils/snackbar_utils.dart';
import '../../utils/image_picker_utils.dart';
import '../../widgets/app_image.dart';
import '../../widgets/common/confirm_sheet.dart';
import '../../widgets/common/progress_lock_overlay.dart';
import '../../widgets/common/shimmer_loading.dart';
import '../../utils/app_logger.dart';
import '../../utils/warranty_types.dart';
import 'add_note_drawer.dart';
import 'widgets/edit_form_widgets.dart';
import 'widgets/product_detail_widgets.dart';
import '../../widgets/common/receipt_source_sheet.dart';
import '../../widgets/common/add_warranty_type_dialog.dart';

/// ViewModel for managing product details state
class ProductDetailsViewModel extends ChangeNotifier {
  Product _product;
  bool _isLoading = false;
  final ProductServiceV2 productService;

  ProductDetailsViewModel(this._product, this.productService);

  Product get product => _product;
  bool get isLoading => _isLoading;

  /// Refresh product data from local storage
  Future<void> refreshProduct() async {
    _isLoading = true;
    notifyListeners();

    try {
      final updatedProduct = await productService.getProduct(_product.id);

      if (updatedProduct != null) {
        _product = updatedProduct;
      }
    } catch (e) {
      // Error handled in UI
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Update product locally and refresh from server
  Future<bool> updateProduct() async {
    return await refreshProduct().then((_) => true).catchError((_) => false);
  }
}

/// Product details screen showing full product and warranty information
class ProductDetailsScreen extends StatefulWidget {
  final Product product;

  const ProductDetailsScreen({super.key, required this.product});

  @override
  State<ProductDetailsScreen> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  late ProductDetailsViewModel _viewModel;
  bool _isDeleting = false;
  String _deleteMessage = 'Deleting...';
  bool _productModified =
      false; // Track if product, warranties, or notes were changed

  @override
  void initState() {
    super.initState();
    final productService = Provider.of<ProductServiceV2>(
      context,
      listen: false,
    );
    _viewModel = ProductDetailsViewModel(widget.product, productService);
    _viewModel.addListener(_onViewModelChanged);

    // Automatically refresh product data when screen opens to ensure latest data
    // (especially important for newly added products with images)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _viewModel.refreshProduct();
    });
  }

  @override
  void dispose() {
    _viewModel.removeListener(_onViewModelChanged);
    _viewModel.dispose();
    super.dispose();
  }

  void _onViewModelChanged() {
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final product = _viewModel.product;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        automaticallyImplyLeading: false,
        titleSpacing: 16,
        title: Row(
          children: [
            NavSquareButton(
              icon: Icons.chevron_left_rounded,
              tooltip: 'Back',
              onPressed: () => Navigator.pop(context, _productModified),
            ),
            Expanded(
              child: Text(
                'Product Details',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
            ),
            NavSquareButton(
              icon: Icons.edit_outlined,
              label: 'Edit',
              tooltip: 'Edit Product',
              onPressed: () => _showEditProductDialog(context),
            ),
            const SizedBox(width: 6),
            NavSquareButton(
              icon: Icons.delete_outline_rounded,
              tooltip: 'Delete Product',
              foreground: Theme.of(context).colorScheme.error,
              background: Theme.of(
                context,
              ).colorScheme.error.withValues(alpha: 0.10),
              onPressed: _showDeleteConfirmation,
            ),
          ],
        ),
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            children: [
              ProductHeroCard(
                product: product,
                attachments: _attachments(product),
                onOpenFile: (url) => _showReceiptImage(context, url),
              ),

              const SizedBox(height: 20),

              // Warranties
              DetailSectionHeader(
                title: 'Warranties',
                count: product.warranties.length,
                trailing: product.warranties.isEmpty
                    ? null
                    : SolidPillButton(
                        icon: Icons.add_rounded,
                        label: 'Add Warranty',
                        onPressed: () => _showAddWarrantyDialog(context),
                      ),
              ),
              const SizedBox(height: 12),

              if (product.warranties.isEmpty)
                EmptyWarrantyCard(onAdd: () => _showAddWarrantyDialog(context))
              else
                for (final warranty in _sortedWarranties(product))
                  Padding(
                    key: ValueKey(
                      '${warranty.id}_${warranty.receiptImageUrl ?? "no_receipt"}',
                    ),
                    padding: const EdgeInsets.only(bottom: 12),
                    child: WarrantyDetailCard(
                      warranty: warranty,
                      onViewReceipt: warranty.receiptImageUrl != null
                          ? () => _showReceiptImage(
                              context,
                              warranty.receiptImageUrl!,
                            )
                          : null,
                      onExport: () =>
                          _showWarrantyDownloadOptions(context, warranty),
                      onEdit: () => _showEditWarrantyDialog(context, warranty),
                      onDelete: () =>
                          _showDeleteWarrantyDialog(context, warranty),
                      onExtend: () => _showAddWarrantyDialog(context),
                    ),
                  ),

              const SizedBox(height: 8),

              // Notes
              Container(
                padding: const EdgeInsets.all(16),
                decoration: detailCardDecoration(context),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DetailSectionHeader(
                      title: 'Notes',
                      icon: Icons.edit_note_rounded,
                      count: product.notes.length,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (product.notes.isNotEmpty) ...[
                            TintPillButton(
                              label: 'Delete All',
                              color: Theme.of(context).colorScheme.error,
                              filled: false,
                              onPressed: _showDeleteAllNotesDialog,
                            ),
                            const SizedBox(width: 4),
                          ],
                          TintPillButton(
                            icon: Icons.add_rounded,
                            label: 'Add Note',
                            color: AppColors.primary,
                            onPressed: () => _showAddNoteDialog(context),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (product.notes.isEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 16,
                          horizontal: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurface.withValues(alpha: 0.03),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Theme.of(
                              context,
                            ).colorScheme.outline.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Text(
                          'No notes saved for this product.\n'
                          'Track repairs, service, and maintenance.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.5,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    else
                      ..._buildNotesList(product.notes),
                  ],
                ),
              ),
            ],
          ),

          // Loading overlay
          if (_viewModel.isLoading)
            const ProgressLockOverlay(title: 'Updating...'),

          // Deleting overlay
          if (_isDeleting)
            ProgressLockOverlay(
              title: _deleteMessage,
              color: Theme.of(context).colorScheme.error,
            ),
        ],
      ),
    );
  }

  /// Most relevant warranty first (soonest to expire), expired ones last.
  List<Warranty> _sortedWarranties(Product product) {
    final list = [...product.warranties];
    list.sort((a, b) {
      if (a.isExpired != b.isExpired) return a.isExpired ? 1 : -1;
      return a.isExpired
          ? b.endDate.compareTo(a.endDate)
          : a.endDate.compareTo(b.endDate);
    });
    return list;
  }

  List<DetailAttachment> _attachments(Product product) {
    final items = <DetailAttachment>[
      if (product.productImageUrl != null)
        DetailAttachment(
          label: 'Product Photo',
          url: product.productImageUrl!,
          isPhoto: true,
        ),
    ];
    final withReceipts = _sortedWarranties(
      product,
    ).where((w) => w.receiptImageUrl != null).toList();
    for (final w in withReceipts) {
      items.add(
        DetailAttachment(
          label: withReceipts.length > 1 ? '${w.type} Receipt' : 'Receipt',
          url: w.receiptImageUrl!,
        ),
      );
    }
    return items;
  }

  // Build notes list grouped by category
  List<Widget> _buildNotesList(List<ProductNote> notes) {
    final scheme = Theme.of(context).colorScheme;
    final Map<ProductNoteCategory, List<ProductNote>> groupedNotes = {};
    for (final note in notes) {
      groupedNotes.putIfAbsent(note.category, () => []).add(note);
    }
    for (final list in groupedNotes.values) {
      list.sort((a, b) => b.date.compareTo(a.date));
    }

    final widgets = <Widget>[];
    for (final category in ProductNoteCategory.values) {
      final categoryNotes = groupedNotes[category];
      if (categoryNotes == null || categoryNotes.isEmpty) continue;
      final color = _getNoteColor(category);

      widgets.add(
        Padding(
          padding: EdgeInsets.only(top: widgets.isEmpty ? 0 : 8, bottom: 6),
          child: Row(
            children: [
              Icon(_getNoteIcon(category), size: 15, color: color),
              const SizedBox(width: 6),
              Text(
                category.displayName.toUpperCase(),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${categoryNotes.length}',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                onPressed: () => _showDeleteCategoryNotesDialog(
                  category,
                  categoryNotes.length,
                ),
                icon: Icon(
                  Icons.delete_sweep_outlined,
                  size: 17,
                  color: scheme.error.withValues(alpha: 0.8),
                ),
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(),
                padding: const EdgeInsets.all(4),
                tooltip: 'Delete ${category.displayName} notes',
              ),
            ],
          ),
        ),
      );

      for (final note in categoryNotes) {
        widgets.add(_buildNoteCard(note));
      }
    }

    return widgets;
  }

  Widget _buildNoteCard(ProductNote note) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.035),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.12)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  note.note,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  DateFormat('MMM d, y').format(note.date),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.edit_outlined,
              size: 16,
              color: scheme.onSurfaceVariant,
            ),
            tooltip: 'Edit note',
            onPressed: () => _showEditNoteDialog(context, note),
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(),
          ),
          IconButton(
            icon: Icon(Icons.close_rounded, size: 16, color: scheme.error),
            tooltip: 'Delete note',
            onPressed: () => _showDeleteNoteDialog(context, note),
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(4),
            constraints: const BoxConstraints(),
          ),
        ],
      ),
    );
  }

  IconData _getNoteIcon(ProductNoteCategory category) {
    switch (category) {
      case ProductNoteCategory.general:
        return Icons.note_outlined;
      case ProductNoteCategory.repair:
        return Icons.build_outlined;
      case ProductNoteCategory.service:
        return Icons.room_service_outlined;
      case ProductNoteCategory.maintenance:
        return Icons.settings_outlined;
      case ProductNoteCategory.warranty:
        return Icons.shield_outlined;
      case ProductNoteCategory.issue:
        return Icons.warning_outlined;
      case ProductNoteCategory.other:
        return Icons.more_horiz_outlined;
    }
  }

  Color _getNoteColor(ProductNoteCategory category) {
    switch (category) {
      case ProductNoteCategory.general:
        return Colors.blue;
      case ProductNoteCategory.repair:
        return Colors.orange;
      case ProductNoteCategory.service:
        return Colors.purple;
      case ProductNoteCategory.maintenance:
        return Colors.teal;
      case ProductNoteCategory.warranty:
        return Colors.green;
      case ProductNoteCategory.issue:
        return Colors.red;
      case ProductNoteCategory.other:
        return Colors.grey;
    }
  }

  void _showWarrantyDownloadOptions(BuildContext context, Warranty warranty) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Theme.of(context).cardColor,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.7,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) => SingleChildScrollView(
          controller: scrollController,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.download_rounded,
                        color: AppColors.primary,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Download Warranty',
                      style: AppTextStyles.h4.copyWith(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Text(
                  '${_viewModel.product.name} - ${warranty.type}',
                  style: AppTextStyles.bodyMedium.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 24),

                // Save as PDF
                ListTile(
                  onTap: () {
                    Navigator.pop(context);
                    _saveWarrantyAsPDF(warranty);
                  },
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.download_rounded,
                      color: Colors.red,
                      size: 24,
                    ),
                  ),
                  title: Text(
                    'Save as PDF',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'Download PDF to device storage',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 16,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                // Share as PDF
                ListTile(
                  onTap: () {
                    Navigator.pop(context);
                    _shareWarrantyAsPDF(warranty);
                  },
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.blue.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.picture_as_pdf_rounded,
                      color: Colors.blue,
                      size: 24,
                    ),
                  ),
                  title: Text(
                    'Share as PDF',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'Share warranty PDF via apps',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 16,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                // Share as Text
                ListTile(
                  onTap: () {
                    Navigator.pop(context);
                    _shareWarrantyAsText(warranty);
                  },
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.text_snippet_rounded,
                      color: AppColors.primary,
                      size: 24,
                    ),
                  ),
                  title: Text(
                    'Share as Text',
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: Theme.of(context).colorScheme.onSurface,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    'Share warranty details as text',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  trailing: Icon(
                    Icons.arrow_forward_ios_rounded,
                    size: 16,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                // Bottom safe area padding
                SizedBox(height: MediaQuery.of(context).padding.bottom + 10),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Generate PDF document (shared method)
  Future<pw.Document> _generateWarrantyPDF(Warranty warranty) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Container(
                padding: const pw.EdgeInsets.all(20),
                decoration: pw.BoxDecoration(
                  color: PdfColors.blue50,
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(10),
                  ),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'WARRANTY CERTIFICATE',
                      style: pw.TextStyle(
                        fontSize: 24,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.blue900,
                      ),
                    ),
                    pw.SizedBox(height: 8),
                    pw.Text(
                      'Generated on ${DateFormat('MMM d, y').format(DateTime.now())}',
                      style: const pw.TextStyle(
                        fontSize: 12,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 30),

              // Product Information
              pw.Text(
                'Product Information',
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.grey900,
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Container(
                padding: const pw.EdgeInsets.all(15),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey300),
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(8),
                  ),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _buildPDFRow('Product Name', _viewModel.product.name),
                    _buildPDFRow(
                      'Category',
                      _viewModel.product.category.displayName,
                    ),
                    if (_viewModel.product.brand != null)
                      _buildPDFRow('Brand', _viewModel.product.brand!),
                    if (_viewModel.product.seller != null)
                      _buildPDFRow('Seller/Store', _viewModel.product.seller!),
                    if (_viewModel.product.model != null)
                      _buildPDFRow('Model', _viewModel.product.model!),
                    if (_viewModel.product.serialNumber != null)
                      _buildPDFRow(
                        'Serial Number',
                        _viewModel.product.serialNumber!,
                      ),
                    _buildPDFRow(
                      'Purchase Date',
                      DateFormat(
                        'MMM d, y',
                      ).format(_viewModel.product.purchaseDate),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 30),

              // Warranty Details
              pw.Text(
                'Warranty Details',
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.grey900,
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Container(
                padding: const pw.EdgeInsets.all(15),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey300),
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(8),
                  ),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    _buildPDFRow('Warranty Type', warranty.type),
                    if (warranty.provider != null)
                      _buildPDFRow('Provider', warranty.provider!),
                    _buildPDFRow(
                      'Start Date',
                      DateFormat('MMM d, y').format(warranty.startDate),
                    ),
                    _buildPDFRow(
                      'End Date',
                      DateFormat('MMM d, y').format(warranty.endDate),
                    ),
                    _buildPDFRow('Status', warranty.status.displayName),
                    if (!warranty.isExpired)
                      _buildPDFRow(
                        'Days Remaining',
                        '${warranty.daysRemaining} days',
                      ),
                    if (warranty.notes != null && warranty.notes!.isNotEmpty)
                      pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.SizedBox(height: 10),
                          pw.Text(
                            'Notes:',
                            style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          pw.SizedBox(height: 5),
                          pw.Text(
                            warranty.notes!,
                            style: const pw.TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                  ],
                ),
              ),

              pw.Spacer(),

              // Footer
              pw.Container(
                padding: const pw.EdgeInsets.all(15),
                decoration: pw.BoxDecoration(
                  color: PdfColors.grey100,
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(8),
                  ),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'Important Information',
                      style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 12,
                      ),
                    ),
                    pw.SizedBox(height: 5),
                    pw.Text(
                      'This is a digital copy of your warranty certificate. Keep this document safe for future reference. For warranty claims, please contact the warranty provider directly.',
                      style: const pw.TextStyle(
                        fontSize: 10,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf;
  }

  // Save PDF to device storage
  Future<void> _saveWarrantyAsPDF(Warranty warranty) async {
    try {
      // Show loading
      if (mounted) {
        SnackBarUtils.showInfo(context, 'Generating PDF...');
      }

      // Generate PDF
      final pdf = await _generateWarrantyPDF(warranty);
      final bytes = await pdf.save();

      // Create filename - simplified to avoid special characters
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final productName = _viewModel.product.name
          .replaceAll(RegExp(r'[^\w\s]'), '')
          .replaceAll(' ', '_');
      final warrantyType = warranty.type
          .replaceAll(RegExp(r'[^\w\s]'), '')
          .replaceAll(' ', '_');
      final filename = 'Warranty_${productName}_${warrantyType}_$timestamp.pdf';

      if (Platform.isAndroid) {
        try {
          // For Android, write directly to public Downloads directory
          // Get the external storage directory
          final downloadsPath = '/storage/emulated/0/Download/WarrioTracker';
          final directory = Directory(downloadsPath);

          // Create directory if it doesn't exist
          if (!await directory.exists()) {
            await directory.create(recursive: true);
          }

          // Write the PDF file
          final filePath = '$downloadsPath/$filename';
          final file = File(filePath);
          await file.writeAsBytes(bytes, flush: true);

          // Verify file was created
          if (!await file.exists()) {
            throw Exception('Failed to create PDF file');
          }

          if (mounted) {
            SnackBarUtils.showSuccess(
              context,
              'PDF saved to Downloads/WarrioTracker',
            );
          }
        } catch (e) {
          if (mounted) {
            AppLogger.error('[ProductDetails] Error saving PDF', error: e);
            SnackBarUtils.showError(context, 'Error saving PDF');
          }
        }
      } else if (Platform.isIOS) {
        // For iOS, save to app documents directory
        final directory = await getApplicationDocumentsDirectory();
        final filePath = '${directory.path}/$filename';
        final file = File(filePath);
        await file.writeAsBytes(bytes);

        if (mounted) {
          SnackBarUtils.showSuccess(context, 'PDF saved to Files app');
        }
      } else {
        // For other platforms
        final directory = await getDownloadsDirectory();
        if (directory != null) {
          final filePath = '${directory.path}/$filename';
          final file = File(filePath);
          await file.writeAsBytes(bytes);

          if (mounted) {
            SnackBarUtils.showSuccess(context, 'PDF saved successfully');
          }
        } else {
          throw Exception('Could not access downloads directory');
        }
      }
    } catch (e) {
      if (mounted) {
        AppLogger.error('[ProductDetails] Failed to save PDF', error: e);
        SnackBarUtils.showError(context, 'Failed to save PDF');
      }
    }
  }

  // Share PDF via share dialog
  Future<void> _shareWarrantyAsPDF(Warranty warranty) async {
    try {
      // Show loading
      if (mounted) {
        SnackBarUtils.showInfo(context, 'Generating PDF...');
      }

      // Generate PDF
      final pdf = await _generateWarrantyPDF(warranty);

      // Share PDF
      await Printing.sharePdf(
        bytes: await pdf.save(),
        filename: 'Warranty_${_viewModel.product.name}_${warranty.type}.pdf'
            .replaceAll(' ', '_')
            .replaceAll(RegExp(r'[^\w\s.-]'), ''),
      );
    } catch (e) {
      if (mounted) {
        AppLogger.error('[ProductDetails] Failed to generate PDF', error: e);
        SnackBarUtils.showError(context, 'Failed to generate PDF');
      }
    }
  }

  pw.Widget _buildPDFRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 8),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 120,
            child: pw.Text(
              '$label:',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12),
            ),
          ),
          pw.Expanded(
            child: pw.Text(value, style: const pw.TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Future<void> _shareWarrantyAsText(Warranty warranty) async {
    try {
      final warrantyInfo =
          '''
Warranty Details

Product: ${_viewModel.product.name}
Category: ${_viewModel.product.category.displayName}
${_viewModel.product.brand != null ? 'Brand: ${_viewModel.product.brand}\n' : ''}${_viewModel.product.seller != null ? 'Seller/Store: ${_viewModel.product.seller}\n' : ''}${_viewModel.product.model != null ? 'Model: ${_viewModel.product.model}\n' : ''}${_viewModel.product.serialNumber != null ? 'Serial Number: ${_viewModel.product.serialNumber}\n' : ''}Purchase Date: ${DateFormat('MMM d, y').format(_viewModel.product.purchaseDate)}

Warranty Type: ${warranty.type}
${warranty.provider != null ? 'Provider: ${warranty.provider}\n' : ''}Start Date: ${DateFormat('MMM d, y').format(warranty.startDate)}
End Date: ${DateFormat('MMM d, y').format(warranty.endDate)}
Status: ${warranty.status.displayName}
${!warranty.isExpired ? 'Days Remaining: ${warranty.daysRemaining} days\n' : ''}
${warranty.notes != null && warranty.notes!.isNotEmpty ? '\nNotes: ${warranty.notes}' : ''}
      ''';

      await Share.share(
        warrantyInfo,
        subject: 'Warranty Details - ${_viewModel.product.name}',
      );
    } catch (e) {
      if (mounted) {
        AppLogger.error('[ProductDetails] Failed to share warranty', error: e);
        SnackBarUtils.showError(context, 'Failed to share warranty');
      }
    }
  }

  Future<void> _downloadReceipt(String receiptUrl) async {
    File? tempFile;
    try {
      // Show loading
      if (mounted) {
        SnackBarUtils.showInfo(context, 'Downloading receipt...');
      }

      late Uint8List fileBytes;
      String fileExtension = '.jpg'; // default

      // Receipts are stored on the device; read the saved file
      final sourceFile = File(receiptUrl);
      if (!await sourceFile.exists()) {
        throw Exception('Receipt file not found');
      }
      fileBytes = await sourceFile.readAsBytes();
      if (fileBytes.isEmpty) {
        throw Exception('Receipt file is empty');
      }

      // Try to determine extension from URL or content type
      if (receiptUrl.toLowerCase().endsWith('.pdf')) {
        fileExtension = '.pdf';
      } else if (receiptUrl.toLowerCase().contains('.png')) {
        fileExtension = '.png';
      }

      // Create safe filename with proper extension
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final productName = _viewModel.product.name
          .replaceAll(RegExp(r'[^\w\s-]'), '')
          .replaceAll(RegExp(r'\s+'), '_');
      final filename = 'Receipt_${productName}_$timestamp$fileExtension';

      if (Platform.isAndroid) {
        final bool isPdf = fileExtension.toLowerCase() == '.pdf';

        // Create temp file
        final tempDir = await getTemporaryDirectory();
        tempFile = File('${tempDir.path}/$filename');

        // Write data with flush to ensure it's written to disk
        await tempFile.writeAsBytes(fileBytes, flush: true);

        // Verify temp file was created successfully
        if (!await tempFile.exists()) {
          throw Exception('Failed to create temporary file');
        }

        try {
          // Save both PDFs and images to Downloads folder
          final downloadsPath =
              '/storage/emulated/0/Download/WarrioTracker/Receipts';
          final downloadsDir = Directory(downloadsPath);

          // Create directory if it doesn't exist
          if (!await downloadsDir.exists()) {
            try {
              await downloadsDir.create(recursive: true);
            } catch (e) {
              // If we can't access Downloads, fall back to external storage
              final directory = await getExternalStorageDirectory();
              if (directory == null) {
                throw Exception('Could not access storage directory');
              }

              final fallbackDir = Directory(
                '${directory.path}/WarrioTracker/Receipts',
              );
              if (!await fallbackDir.exists()) {
                await fallbackDir.create(recursive: true);
              }

              final filePath = '${fallbackDir.path}/$filename';
              await tempFile.copy(filePath);

              if (mounted) {
                SnackBarUtils.showSuccess(
                  context,
                  isPdf
                      ? 'PDF saved to app folder'
                      : 'Receipt saved to app folder',
                );
              }
              return;
            }
          }

          // Copy file to Downloads directory
          final filePath = '${downloadsDir.path}/$filename';
          await tempFile.copy(filePath);

          if (mounted) {
            SnackBarUtils.showSuccess(
              context,
              isPdf
                  ? 'PDF saved to Downloads/WarrioTracker/Receipts'
                  : 'Receipt saved to Downloads/WarrioTracker/Receipts',
            );
          }
        } catch (saveError) {
          throw Exception('Save error: $saveError');
        } finally {
          // Clean up temp file
          try {
            if (await tempFile.exists()) {
              await tempFile.delete();
            }
          } catch (_) {
            // Ignore cleanup errors
          }
        }
      } else if (Platform.isIOS) {
        // For iOS, save to app documents directory
        final directory = await getApplicationDocumentsDirectory();
        final filePath = '${directory.path}/$filename';
        final file = File(filePath);
        await file.writeAsBytes(fileBytes, flush: true);

        if (mounted) {
          SnackBarUtils.showSuccess(context, 'Receipt saved to Files app');
        }
      } else {
        // For other platforms
        final directory = await getDownloadsDirectory();
        if (directory != null) {
          final filePath = '${directory.path}/$filename';
          final file = File(filePath);
          await file.writeAsBytes(fileBytes, flush: true);

          if (mounted) {
            SnackBarUtils.showSuccess(context, 'Receipt saved successfully');
          }
        } else {
          throw Exception('Could not access downloads directory');
        }
      }
    } catch (e) {
      if (mounted) {
        AppLogger.error(
          '[ProductDetails] Failed to download receipt',
          error: e,
        );
        SnackBarUtils.showError(context, 'Failed to download receipt');
      }
    }
  }

  // Show delete warranty confirmation dialog
  Future<void> _showDeleteWarrantyDialog(
    BuildContext context,
    Warranty warranty,
  ) async {
    final confirmed = await showConfirmSheet(
      context,
      icon: Icons.gpp_bad_outlined,
      title: 'Delete Warranty?',
      message:
          'Expiry reminders for this warranty will stop. '
          'This action cannot be undone.',
      summary: ConfirmSummary(
        title: warranty.type,
        subtitle: warranty.isExpired
            ? 'Expired on ${DateFormat('MMM d, y').format(warranty.endDate)}'
            : 'Valid until ${DateFormat('MMM d, y').format(warranty.endDate)}',
        badge: warranty.status.displayName,
        badgeColor: warranty.status.colorOf(context),
      ),
      confirmLabel: 'Delete Warranty',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _deleteMessage = 'Deleting Warranty...';
      _isDeleting = true;
    });
    await _deleteWarranty(warranty);
  }

  // Delete warranty
  Future<void> _deleteWarranty(Warranty warranty) async {
    try {
      // Delete receipt image from local storage if it exists
      if (warranty.receiptImageUrl != null) {
        try {
          final storageManager = Provider.of<StorageManager>(
            context,
            listen: false,
          );
          final imageService = storageManager.imageService;
          await imageService.deleteImage(warranty.receiptImageUrl!);
        } catch (e) {
          // Log but continue - image deletion failure shouldn't block warranty deletion
          AppLogger.warning('[ProductDetails] Failed to delete receipt image');
        }
      }

      // Delete warranty
      final productService = Provider.of<ProductServiceV2>(
        context,
        listen: false,
      );
      await productService.deleteWarranty(_viewModel.product.id, warranty.id);

      // Refresh product data
      await _viewModel.refreshProduct();

      // Mark that warranty was modified
      setState(() {
        _productModified = true;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDeleting = false;
          _deleteMessage = 'Deleting...';
        });
        AppLogger.error('[ProductDetails] Failed to delete warranty', error: e);
        SnackBarUtils.showError(context, 'Failed to delete warranty');
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isDeleting = false;
        _deleteMessage = 'Deleting...';
      });
    }
  }

  bool _isPDF(String? filePath) {
    if (filePath == null) return false;
    final lowerPath = filePath.toLowerCase();
    // Check if URL contains .pdf (handles local file paths)
    return lowerPath.contains('.pdf');
  }

  void _showReceiptImage(BuildContext context, String imageUrl) {
    // Check if it's a PDF
    if (_isPDF(imageUrl)) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.picture_as_pdf, color: Colors.red),
              const SizedBox(width: 8),
              const Text('PDF Document'),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.picture_as_pdf, size: 80, color: Colors.red),
              const SizedBox(height: 16),
              const Text(
                'This is a PDF document.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              const Text(
                'Use the download button to save and view it.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(context);
                _downloadReceipt(imageUrl);
              },
              icon: const Icon(Icons.download_rounded),
              label: const Text('Download'),
            ),
          ],
        ),
      );
      return;
    }

    // Show image viewer for image files
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: Stack(
          children: [
            InteractiveViewer(
              child: AppImage(
                imageUrl: imageUrl,
                fit: BoxFit.contain,
                placeholder: (context, url) => ShimmerLoading.shimmer(
                  context: context,
                  child: Container(color: Colors.white.withValues(alpha: 0.1)),
                ),
                errorWidget: (context, url, error) => Center(
                  child: Icon(
                    Icons.error,
                    color: Theme.of(context).colorScheme.onPrimary,
                    size: 48,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 10,
              right: 10,
              child: Row(
                children: [
                  // Download button in viewer
                  IconButton(
                    icon: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.7),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.download_rounded,
                        color: Theme.of(context).colorScheme.surface,
                      ),
                    ),
                    onPressed: () {
                      Navigator.pop(context);
                      _downloadReceipt(imageUrl);
                    },
                  ),
                  const SizedBox(width: 8),
                  // Close button
                  IconButton(
                    icon: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withValues(alpha: 0.7),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.close,
                        color: Theme.of(context).colorScheme.surface,
                      ),
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Add Note Dialog
  void _showAddNoteDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return AnimatedPadding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          duration: const Duration(milliseconds: 100),
          curve: Curves.decelerate,
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.85,
            child: AddNoteDrawer(
              productId: _viewModel.product.id,
              onNoteSaved: () async {
                await _viewModel.refreshProduct();
                setState(() {
                  _productModified = true;
                });
              },
            ),
          ),
        );
      },
    );
  }

  // Edit Note Dialog
  void _showEditNoteDialog(BuildContext context, ProductNote note) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return AnimatedPadding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          duration: const Duration(milliseconds: 100),
          curve: Curves.decelerate,
          child: SizedBox(
            height: MediaQuery.of(context).size.height * 0.85,
            child: AddNoteDrawer(
              productId: _viewModel.product.id,
              noteToEdit: note,
              onNoteSaved: () async {
                await _viewModel.refreshProduct();
                setState(() {
                  _productModified = true;
                });
              },
            ),
          ),
        );
      },
    );
  }

  Future<void> _showDeleteAllNotesDialog() async {
    final confirmed = await showConfirmSheet(
      context,
      icon: Icons.delete_sweep_outlined,
      title: 'Delete All Notes?',
      message:
          'All notes for this product will be permanently deleted. '
          'This action cannot be undone.',
      confirmLabel: 'Delete All',
      destructive: true,
    );
    if (confirmed) await _deleteAllNotes();
  }

  Future<void> _showDeleteCategoryNotesDialog(
    ProductNoteCategory category,
    int count,
  ) async {
    final confirmed = await showConfirmSheet(
      context,
      icon: Icons.delete_sweep_outlined,
      title: 'Delete Category Notes?',
      message:
          'Delete all $count note(s) in ${category.displayName}? '
          'This action cannot be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (confirmed) await _deleteNotesByCategory(category, count);
  }

  Future<void> _deleteAllNotes() async {
    if (!mounted) return;

    setState(() {
      _deleteMessage = 'Deleting notes...';
      _isDeleting = true;
    });

    try {
      final productService = Provider.of<ProductServiceV2>(
        context,
        listen: false,
      );
      await productService.deleteAllNotes(_viewModel.product.id);

      await _viewModel.refreshProduct();
      if (mounted) {
        setState(() {
          _productModified = true;
        });
        SnackBarUtils.showSuccess(context, 'All notes deleted');
      }
    } catch (e) {
      if (mounted) {
        AppLogger.error(
          '[ProductDetails] Failed to delete all notes',
          error: e,
        );
        SnackBarUtils.showError(context, 'Failed to delete all notes');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isDeleting = false;
          _deleteMessage = 'Deleting...';
        });
      }
    }
  }

  Future<void> _deleteNotesByCategory(
    ProductNoteCategory category,
    int deletedCount,
  ) async {
    if (!mounted) return;

    setState(() {
      _deleteMessage = 'Deleting notes...';
      _isDeleting = true;
    });

    try {
      final productService = Provider.of<ProductServiceV2>(
        context,
        listen: false,
      );
      await productService.deleteNotesByCategory(
        _viewModel.product.id,
        category,
      );

      await _viewModel.refreshProduct();
      if (mounted) {
        setState(() {
          _productModified = true;
        });
        SnackBarUtils.showSuccess(
          context,
          '$deletedCount note(s) deleted from ${category.displayName}',
        );
      }
    } catch (e) {
      if (mounted) {
        AppLogger.error(
          '[ProductDetails] Failed to delete notes by category',
          error: e,
        );
        SnackBarUtils.showError(context, 'Failed to delete notes by category');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isDeleting = false;
          _deleteMessage = 'Deleting...';
        });
      }
    }
  }

  // Delete Note Dialog
  Future<void> _showDeleteNoteDialog(
    BuildContext context,
    ProductNote note,
  ) async {
    final confirmed = await showConfirmSheet(
      context,
      icon: Icons.delete_outline_rounded,
      title: 'Delete Note?',
      message: 'This note will be permanently deleted.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    try {
      final productService = Provider.of<ProductServiceV2>(
        this.context,
        listen: false,
      );
      await productService.deleteNote(_viewModel.product.id, note.id);

      await _viewModel.refreshProduct();
      if (!mounted) return;
      setState(() {
        _productModified = true;
      });
      SnackBarUtils.showSuccess(this.context, 'Note deleted successfully');
    } catch (e) {
      if (mounted) {
        AppLogger.error('[ProductDetails] Failed to delete note', error: e);
        SnackBarUtils.showError(this.context, 'Failed to delete note');
      }
    }
  }

  Future<void> _showDeleteConfirmation() async {
    final product = _viewModel.product;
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
    if (confirmed && mounted) await _deleteProduct();
  }

  Future<void> _deleteProduct() async {
    // Show deleting overlay
    setState(() {
      _deleteMessage = 'Deleting Product...';
      _isDeleting = true;
    });

    try {
      // Removes the product, its warranties and locally stored images.
      final productService = Provider.of<ProductServiceV2>(
        context,
        listen: false,
      );
      await productService.deleteProduct(_viewModel.product.id);

      if (mounted) {
        SnackBarUtils.showSuccess(context, 'Product deleted successfully');
        // Go back to previous screen with result to trigger refresh
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isDeleting = false;
          _deleteMessage = 'Deleting...';
        });
        AppLogger.error('[ProductDetails] Failed to delete product', error: e);
        SnackBarUtils.showError(context, 'Failed to delete product');
      }
    }
  }

  void _showEditProductDialog(BuildContext context) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => EditProductDialog(product: _viewModel.product),
        fullscreenDialog: true,
      ),
    );

    // Refresh the product data if edited
    if (result == true && mounted) {
      try {
        await _viewModel.refreshProduct();
        setState(() {
          _productModified = true;
        });
      } catch (e) {
        if (mounted) {
          AppLogger.error('[ProductDetails] Failed to refresh', error: e);
          SnackBarUtils.showError(context, 'Failed to refresh');
        }
      }
    }
  }

  void _showAddWarrantyDialog(BuildContext context) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) => AddWarrantyDialog(product: _viewModel.product),
        fullscreenDialog: true,
      ),
    );

    // Refresh the product data if warranty was added
    if (result == true && mounted) {
      try {
        await _viewModel.refreshProduct();
        if (mounted) {
          setState(() {
            _productModified = true;
          });
        }
      } catch (e) {
        if (mounted) {
          AppLogger.error('[ProductDetails] Failed to refresh', error: e);
          SnackBarUtils.showError(context, 'Failed to refresh');
        }
      }
    }
  }

  void _showEditWarrantyDialog(BuildContext context, Warranty warranty) async {
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (context) =>
            EditWarrantyDialog(product: _viewModel.product, warranty: warranty),
        fullscreenDialog: true,
      ),
    );

    // Refresh the product data if warranty was edited
    if (result == true && mounted) {
      try {
        await _viewModel.refreshProduct();
        if (mounted) {
          setState(() {
            _productModified = true;
          });
        }
      } catch (e) {
        if (mounted) {
          AppLogger.error('[ProductDetails] Failed to refresh', error: e);
          SnackBarUtils.showError(context, 'Failed to refresh');
        }
      }
    }
  }
}

enum WarrantyDurationUnitOption { month, year }

DateTime _addDurationToDate(
  DateTime startDate,
  int durationValue,
  WarrantyDurationUnitOption durationUnit,
) {
  final totalMonths = durationUnit == WarrantyDurationUnitOption.year
      ? durationValue * 12
      : durationValue;
  return _addMonthsToDate(startDate, totalMonths);
}

DateTime _addMonthsToDate(DateTime date, int monthsToAdd) {
  final targetMonthIndex = (date.month - 1) + monthsToAdd;
  final targetYear = date.year + (targetMonthIndex ~/ 12);
  final targetMonth = (targetMonthIndex % 12) + 1;
  final maxDay = _daysInMonthForDate(targetYear, targetMonth);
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

int _daysInMonthForDate(int year, int month) {
  if (month == 12) {
    return DateTime(year + 1, 1, 0).day;
  }
  return DateTime(year, month + 1, 0).day;
}

int _monthDifference(DateTime start, DateTime end) {
  var months = (end.year - start.year) * 12 + (end.month - start.month);
  if (end.day < start.day) {
    months -= 1;
  }
  if (months < 1) {
    months = 1;
  }
  return months;
}

/// Dialog for adding a new warranty to a product
class AddWarrantyDialog extends StatefulWidget {
  final Product product;

  const AddWarrantyDialog({super.key, required this.product});

  @override
  State<AddWarrantyDialog> createState() => _AddWarrantyDialogState();
}

class _AddWarrantyDialogState extends State<AddWarrantyDialog> {
  final _formKey = GlobalKey<FormState>();
  final _typeController = TextEditingController();
  final _customTypeController = TextEditingController();
  final _providerController = TextEditingController();
  final _notesController = TextEditingController();
  final _durationController = TextEditingController(text: '1');
  String? _selectedWarrantyType;
  DateTime? _startDate;
  DateTime? _endDate;
  WarrantyDurationUnitOption _durationUnit = WarrantyDurationUnitOption.year;
  String? _receiptImageUrl;
  bool _isLoading = false;
  String? _dateError;

  late ProductServiceV2 _productService;
  late StorageManager _storageManager;
  late LocalImageService _imageService;
  bool _initialized = false;

  /// All selectable warranty types: built-in defaults plus any custom ones
  /// the user has added (persisted per-account, backed up to Drive).
  List<String> get _warrantyTypeOptions => [
    ...kDefaultWarrantyTypes,
    ..._storageManager.customWarrantyTypeNames,
  ];

  @override
  void dispose() {
    _typeController.dispose();
    _customTypeController.dispose();
    _providerController.dispose();
    _notesController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _productService = Provider.of<ProductServiceV2>(context, listen: false);
      _storageManager = Provider.of<StorageManager>(context, listen: false);
      _imageService = _storageManager.imageService;
      _initialized = true;
    }
  }

  List<DropdownMenuItem<String>> _buildWarrantyTypeItems() {
    return [
      ..._warrantyTypeOptions.map(
        (type) => DropdownMenuItem<String>(value: type, child: Text(type)),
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
    ];
  }

  Future<void> _handleWarrantyTypeSelected(String? value) async {
    if (value == kAddWarrantyTypeValue) {
      final newType = await showAddWarrantyTypeDialog(
        context,
        storageManager: _storageManager,
        existingTypes: _warrantyTypeOptions,
      );
      if (newType == null || !mounted) return;
      _selectWarrantyType(newType);
      return;
    }
    _selectWarrantyType(value);
  }

  bool _isPDF(String? filePath) {
    if (filePath == null) return false;
    final lowerPath = filePath.toLowerCase();
    // Check if URL contains .pdf (handles local file paths)
    return lowerPath.contains('.pdf');
  }

  Future<void> _pickReceiptImage() async {
    try {
      // Show dialog to choose between Camera, Gallery, or PDF
      final choice = await showReceiptSourceSheet(context);

      if (choice == null) return;

      setState(() => _isLoading = true);

      if (choice == 'camera' || choice == 'gallery') {
        final source = choice == 'camera'
            ? ImageSource.camera
            : ImageSource.gallery;
        final XFile? image = await ImagePickerUtils.pickImageFromSource(
          context,
          source,
          maxWidth: 1920,
          maxHeight: 1080,
          imageQuality: 85,
          validateSize: true,
        );

        if (image != null) {
          setState(() {
            _receiptImageUrl = image.path;
            _isLoading = false;
          });
        } else {
          setState(() => _isLoading = false);
        }
      } else if (choice == 'pdf') {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['pdf'],
        );

        if (result != null && result.files.single.path != null) {
          // Check file size (max 1MB)
          final pdfFile = File(result.files.single.path!);
          final int fileSizeBytes = await pdfFile.length();
          const int maxFileSizeBytes = 1 * 1024 * 1024; // 1MB

          if (fileSizeBytes > maxFileSizeBytes) {
            final double fileSizeMB = fileSizeBytes / (1024 * 1024);
            setState(() => _isLoading = false);
            if (mounted) {
              SnackBarUtils.showError(
                context,
                'PDF size (${fileSizeMB.toStringAsFixed(2)} MB) exceeds 1 MB limit. Please choose a smaller file.',
              );
            }
            return;
          }

          setState(() {
            _receiptImageUrl = result.files.single.path;
            _isLoading = false;
          });

          if (mounted) {}
        } else {
          setState(() => _isLoading = false);
        }
      }
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        AppLogger.error('[ProductDetails] Failed to select file', error: e);
        SnackBarUtils.showError(context, 'Failed to select file');
      }
    }
  }

  void _syncEndDateFromDuration() {
    if (_startDate == null) {
      _endDate = null;
      _dateError = null;
      return;
    }

    final durationValue = int.tryParse(_durationController.text.trim());
    if (durationValue == null || durationValue <= 0) {
      _dateError = 'Enter a valid warranty duration';
      return;
    }

    _endDate = _addDurationToDate(_startDate!, durationValue, _durationUnit);
    _dateError = null;
  }

  Future<void> _selectStartDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _startDate ?? DateTime.now(),
      firstDate: DateTime(2000),
      // Never before an already-saved date, or the picker throws.
      lastDate: _latest(DateTime.now(), (_startDate ?? DateTime.now())),
    );

    if (picked != null) {
      setState(() {
        _startDate = picked;
        _syncEndDateFromDuration();
      });
    }
  }

  Widget _buildReceiptPicker() {
    final scheme = Theme.of(context).colorScheme;
    final path = _receiptImageUrl;
    final isPdf = _isPDF(path);

    if (path == null) {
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
          onTap: _isLoading ? null : _pickReceiptImage,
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
                  child: const Icon(
                    Icons.note_add_outlined,
                    color: AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tap to select image or PDF',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Camera photo, gallery image, or PDF certificate',
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      );
    }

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
                : Image.file(File(path), fit: BoxFit.cover),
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
                  path.split(Platform.pathSeparator).last,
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
                : () => setState(() => _receiptImageUrl = null),
          ),
        ],
      ),
    );
  }

  Widget _buildWarrantyDurationInput() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const EditFieldLabel('Duration', required: true),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextFormField(
                controller: _durationController,
                keyboardType: TextInputType.number,
                enabled: !_isLoading,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
                decoration: editInputDecoration(context, hint: 'e.g., 12'),
                onChanged: (_) {
                  setState(_syncEndDateFromDuration);
                },
                validator: (value) {
                  final durationValue = int.tryParse((value ?? '').trim());
                  if (durationValue == null || durationValue <= 0) {
                    return 'Enter valid duration';
                  }
                  return null;
                },
              ),
            ),
            const SizedBox(width: 10),
            LayoutBuilder(
              builder: (context, _) {
                final narrow = MediaQuery.sizeOf(context).width < 340;
                return SizedBox(
                  width: narrow ? 92 : 140,
                  child: EditSegmentedToggle<WarrantyDurationUnitOption>(
                    options: WarrantyDurationUnitOption.values,
                    selected: _durationUnit,
                    labelOf: (u) => u == WarrantyDurationUnitOption.month
                        ? (narrow ? 'M' : 'Month')
                        : (narrow ? 'Y' : 'Year'),
                    onChanged: _isLoading
                        ? null
                        : (value) => setState(() {
                            _durationUnit = value;
                            _syncEndDateFromDuration();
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

  Future<void> _saveWarranty() async {
    // Dismiss keyboard
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    if (_startDate == null || _endDate == null) {
      SnackBarUtils.showWarning(
        context,
        'Please select start date and valid duration',
      );
      return;
    }

    // Date validation is now handled inline
    if (_dateError != null) {
      return;
    }

    final loadingStartedAt = DateTime.now();
    setState(() => _isLoading = true);

    try {
      // Generate warranty ID
      final warrantyId = DateTime.now().millisecondsSinceEpoch.toString();

      // Upload receipt image if selected
      String? receiptImageUrl;
      if (_receiptImageUrl != null) {
        try {
          // Save image locally
          receiptImageUrl = await _imageService.saveReceiptImage(
            userId: widget.product.userId,
            productId: widget.product.id,
            warrantyId: warrantyId,
            imageFile: File(_receiptImageUrl!),
          );
        } catch (e) {
          if (mounted) {
            SnackBarUtils.showWarning(
              context,
              'Image upload failed, but proceeding',
            );
          }
        }
      }

      // Add warranty using ProductService
      await _productService.addWarranty(
        productId: widget.product.id,
        type: _typeController.text.trim(),
        startDate: _startDate!,
        endDate: _endDate!,
        provider: _providerController.text.trim().isEmpty
            ? null
            : _providerController.text.trim(),
        receiptImageUrl: receiptImageUrl,
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
      );

      if (mounted) {
        const minLoaderDuration = Duration(milliseconds: 450);
        final elapsed = DateTime.now().difference(loadingStartedAt);
        if (elapsed < minLoaderDuration) {
          await Future.delayed(minLoaderDuration - elapsed);
        }
        Navigator.pop(context, true); // Return true to indicate success
      }
    } catch (e) {
      if (mounted) {
        AppLogger.error('[ProductDetails] Failed to add warranty', error: e);
        SnackBarUtils.showError(context, 'Failed to add warranty');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _selectWarrantyType(String? value) {
    setState(() {
      _selectedWarrantyType = value;
      _typeController.text = value ?? '';
      _customTypeController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hairline = scheme.outline.withValues(alpha: 0.14);

    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
                // Header: Cancel | Add Warranty + product | New
                Container(
                  padding: const EdgeInsets.fromLTRB(6, 6, 14, 6),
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
                              'Add Warranty',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: scheme.onSurface,
                              ),
                            ),
                            Text(
                              widget.product.name,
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
                      const SizedBox(
                        width: 78,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: EditTag('New', color: AppColors.primary),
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
                        // Warranty type, custom type, provider
                        EditSectionCard(
                          title: 'Warranty Details',
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const EditFieldLabel(
                                  'Warranty Type',
                                  required: true,
                                ),
                                DropdownButtonFormField<String>(
                                  value: _selectedWarrantyType,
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
                                  items: _buildWarrantyTypeItems(),
                                  onChanged: _isLoading
                                      ? null
                                      : _handleWarrantyTypeSelected,
                                  decoration: editInputDecoration(
                                    context,
                                    hint: 'Select warranty type',
                                  ),
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return 'Please select warranty type';
                                    }
                                    return null;
                                  },
                                ),
                              ],
                            ),
                            EditTextField(
                              label: 'Provider',
                              optional: true,
                              controller: _providerController,
                              enabled: !_isLoading,
                              hint: 'e.g., Samsung, AppleCare',
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Start date, duration, auto end date
                        EditSectionCard(
                          title: 'Coverage Dates & Duration',
                          trailing: const EditTag('Default: 1 Year'),
                          children: [
                            EditDateField(
                              label: 'Start Date',
                              required: true,
                              date: _startDate,
                              placeholder: 'Select start date',
                              onTap: _isLoading ? null : _selectStartDate,
                            ),
                            _buildWarrantyDurationInput(),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                EditDateField(
                                  label: 'End Date',
                                  required: true,
                                  date: _endDate,
                                  placeholder: 'Select start date and duration',
                                  labelTrailing: const EditTag(
                                    'Auto',
                                    icon: Icons.lock_outline_rounded,
                                  ),
                                ),
                                if (_dateError != null)
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      top: 6,
                                      left: 4,
                                    ),
                                    child: Text(
                                      _dateError!,
                                      style: TextStyle(
                                        color: scheme.error,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),

                        // Receipt and notes
                        EditSectionCard(
                          title: 'Proof & Notes',
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const EditFieldLabel(
                                  'Add Receipt/Certificate',
                                  trailing: EditTag('Image or PDF'),
                                ),
                                _buildReceiptPicker(),
                              ],
                            ),
                            EditTextField(
                              label: 'Notes',
                              optional: true,
                              controller: _notesController,
                              enabled: !_isLoading,
                              maxLines: 3,
                              hint: 'Add any additional notes',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                // Sticky actions: Cancel | Add Warranty
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    border: Border(top: BorderSide(color: hairline)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 4,
                        child: SizedBox(
                          height: 50,
                          child: TextButton(
                            onPressed: _isLoading
                                ? null
                                : () => Navigator.pop(context),
                            style: TextButton.styleFrom(
                              backgroundColor: scheme.onSurface.withValues(
                                alpha: 0.07,
                              ),
                              foregroundColor: scheme.onSurface,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              textStyle: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            child: const Text('Cancel'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 8,
                        child: SizedBox(
                          height: 50,
                          child: ElevatedButton.icon(
                            onPressed: _isLoading ? null : _saveWarranty,
                            icon: const Icon(
                              Icons.add_moderator_outlined,
                              size: 18,
                            ),
                            label: const Text('Add Warranty'),
                            style: ElevatedButton.styleFrom(
                              elevation: 0,
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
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
              ],
            ),
          ),
          if (_isLoading)
            const ProgressLockOverlay(
              title: 'Adding warranty...',
              subtitle: 'Saving to this device',
            ),
        ],
      ),
    );
  }
}

/// Dialog for editing product details
class EditProductDialog extends StatefulWidget {
  final Product product;

  const EditProductDialog({super.key, required this.product});

  @override
  State<EditProductDialog> createState() => _EditProductDialogState();
}

class _EditProductDialogState extends State<EditProductDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _brandController = TextEditingController();
  final _sellerController = TextEditingController();
  final _modelController = TextEditingController();
  final _serialNumberController = TextEditingController();
  final _descriptionController = TextEditingController();

  late ProductCategory _selectedCategory;
  late DateTime _purchaseDate;
  String? _productImageUrl;
  bool _isLoading = false;

  late StorageManager _storageManager;
  late LocalImageService _imageService;
  bool _initialized = false;
  bool _hasChanges = false;

  @override
  void initState() {
    super.initState();
    // Initialize with current product values
    _nameController.text = widget.product.name;
    _brandController.text = widget.product.brand ?? '';
    _sellerController.text = widget.product.seller ?? '';
    _modelController.text = widget.product.model ?? '';
    _serialNumberController.text = widget.product.serialNumber ?? '';
    _descriptionController.text = widget.product.description ?? '';
    _selectedCategory = widget.product.category;
    _purchaseDate = widget.product.purchaseDate;
    _productImageUrl = widget.product.productImageUrl;

    // Add listeners to detect changes
    _nameController.addListener(_checkForChanges);
    _brandController.addListener(_checkForChanges);
    _sellerController.addListener(_checkForChanges);
    _modelController.addListener(_checkForChanges);
    _serialNumberController.addListener(_checkForChanges);
    _descriptionController.addListener(_checkForChanges);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _storageManager = Provider.of<StorageManager>(context, listen: false);
      _imageService = _storageManager.imageService;
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _brandController.dispose();
    _sellerController.dispose();
    _modelController.dispose();
    _serialNumberController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _checkForChanges() {
    final hasChanges =
        _nameController.text != widget.product.name ||
        _brandController.text != (widget.product.brand ?? '') ||
        _sellerController.text != (widget.product.seller ?? '') ||
        _modelController.text != (widget.product.model ?? '') ||
        _serialNumberController.text != (widget.product.serialNumber ?? '') ||
        _descriptionController.text != (widget.product.description ?? '') ||
        _selectedCategory != widget.product.category ||
        _purchaseDate != widget.product.purchaseDate ||
        _productImageUrl != widget.product.productImageUrl;

    if (_hasChanges != hasChanges) {
      setState(() {
        _hasChanges = hasChanges;
      });
    }
  }

  Future<void> _pickProductImage() async {
    try {
      final XFile? image = await ImagePickerUtils.pickImage(
        context,
        maxWidth: 1920,
        maxHeight: 1080,
        imageQuality: 85,
      );

      if (image != null) {
        setState(() {
          _productImageUrl = image.path; // Store local path temporarily
        });
        _checkForChanges();
      }
    } catch (e) {
      if (mounted) {
        AppLogger.error('[ProductDetails] Failed to pick image', error: e);
        SnackBarUtils.showError(context, 'Failed to pick image');
      }
    }
  }

  Future<void> _selectPurchaseDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _purchaseDate,
      firstDate: DateTime(2000),
      // Never before an already-saved date, or the picker throws.
      lastDate: _latest(DateTime.now(), _purchaseDate),
    );

    if (picked != null && picked != _purchaseDate) {
      setState(() {
        _purchaseDate = picked;
      });
      _checkForChanges();
    }
  }

  Future<void> _saveProduct() async {
    // Dismiss keyboard
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    try {
      String? imageUrl = widget.product.productImageUrl;

      // Check if user deleted the image
      if (_productImageUrl == null && widget.product.productImageUrl != null) {
        // User deleted the image - remove from local storage
        try {
          await _imageService.deleteImage(widget.product.productImageUrl!);
        } catch (e) {
          // Log but continue
          AppLogger.warning('[ProductDetails] Failed to delete product image');
        }
        imageUrl = null;
      } else if (_productImageUrl != null &&
          _productImageUrl!.startsWith('/') &&
          _productImageUrl != widget.product.productImageUrl) {
        // User selected a genuinely new image (different from the one
        // already saved) - delete the old one first if it exists.
        if (widget.product.productImageUrl != null) {
          try {
            await _imageService.deleteImage(widget.product.productImageUrl!);
          } catch (e) {
            // Log but continue
            AppLogger.warning(
              '[ProductDetails] Failed to delete old product image',
            );
          }
        }

        // Save new image locally
        final imageFile = File(_productImageUrl!);
        imageUrl = await _imageService.saveProductImage(
          userId: widget.product.userId,
          productId: widget.product.id,
          imageFile: imageFile,
        );
      }

      // Update product using ProductService
      final productService = Provider.of<ProductServiceV2>(
        context,
        listen: false,
      );
      await productService.updateProduct(
        productId: widget.product.id,
        name: _nameController.text.trim(),
        brand: _brandController.text.trim().isEmpty
            ? null
            : _brandController.text.trim(),
        seller: _sellerController.text.trim().isEmpty
            ? null
            : _sellerController.text.trim(),
        model: _modelController.text.trim().isEmpty
            ? null
            : _modelController.text.trim(),
        serialNumber: _serialNumberController.text.trim().isEmpty
            ? null
            : _serialNumberController.text.trim(),
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        category: _selectedCategory,
        purchaseDate: _purchaseDate,
        productImageUrl: imageUrl,
      );

      if (mounted) {
        Navigator.pop(context, true); // Return true to indicate success
      }
    } catch (e) {
      if (mounted) {
        AppLogger.error('[ProductDetails] Failed to update product', error: e);
        SnackBarUtils.showError(context, 'Failed to update product');
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Widget _productThumbnail() {
    final url = _productImageUrl!;
    if (url.startsWith('/')) {
      return Image.file(
        File(url),
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => const Icon(Icons.error),
      );
    }
    return AppImage(
      imageUrl: url,
      fit: BoxFit.cover,
      placeholder: (context, url) => ShimmerLoading.shimmer(
        context: context,
        child: Container(color: Colors.grey),
      ),
      errorWidget: (context, url, error) => const Icon(Icons.error),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = _productImageUrl != null;
    return EditFormScaffold(
      title: 'Edit Product',
      hasChanges: _hasChanges,
      isLoading: _isLoading,
      loadingText: 'Updating product...',
      onSave: _saveProduct,
      children: [
        EditSectionCard(
          title: 'Product Photo',
          trailing: Text(
            'JPG, PNG',
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          children: [
            EditFileSlot(
              thumbnail: hasPhoto
                  ? _productThumbnail()
                  : EditThumbIcon(
                      icon: _selectedCategory.icon,
                      color: AppColors.primary,
                    ),
              title: hasPhoto ? 'Product photo' : 'No photo added',
              subtitle: hasPhoto
                  ? 'Replace or remove this photo'
                  : 'Add a photo of your product',
              actions: [
                EditSlotButton(
                  icon: hasPhoto
                      ? Icons.refresh_rounded
                      : Icons.add_photo_alternate_outlined,
                  tooltip: hasPhoto ? 'Replace photo' : 'Add photo',
                  onPressed: _isLoading ? null : _pickProductImage,
                ),
                if (hasPhoto)
                  EditSlotButton(
                    icon: Icons.delete_outline_rounded,
                    tooltip: 'Remove photo',
                    destructive: true,
                    onPressed: _isLoading
                        ? null
                        : () {
                            setState(() => _productImageUrl = null);
                            _checkForChanges();
                          },
                  ),
              ],
            ),
          ],
        ),
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EditSectionCard(
                title: 'Basic Information',
                children: [
                  EditTextField(
                    label: 'Product Name',
                    required: true,
                    controller: _nameController,
                    hint: 'Enter product name',
                    enabled: !_isLoading,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter product name';
                      }
                      return null;
                    },
                  ),
                  EditTextField(
                    label: 'Brand / Manufacturer',
                    controller: _brandController,
                    hint: 'Enter brand name',
                    enabled: !_isLoading,
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const EditFieldLabel('Category', required: true),
                      EditChoiceGrid<ProductCategory>(
                        options: ProductCategory.values,
                        selected: _selectedCategory,
                        labelOf: (c) => c.displayName,
                        iconOf: (c) => c.icon,
                        onSelected: _isLoading
                            ? null
                            : (value) {
                                setState(() => _selectedCategory = value);
                                _checkForChanges();
                              },
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              EditSectionCard(
                title: 'Purchase & Identification',
                children: [
                  EditTextField(
                    label: 'Serial Number',
                    controller: _serialNumberController,
                    hint: 'e.g., SN123456789',
                    monospace: true,
                    enabled: !_isLoading,
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: EditTextField(
                          label: 'Model No.',
                          controller: _modelController,
                          hint: 'e.g., A2848',
                          monospace: true,
                          enabled: !_isLoading,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: EditDateField(
                          label: 'Purchase Date',
                          required: true,
                          date: _purchaseDate,
                          onTap: _isLoading ? null : _selectPurchaseDate,
                        ),
                      ),
                    ],
                  ),
                  EditTextField(
                    label: 'Seller / Store',
                    controller: _sellerController,
                    hint: 'e.g., Amazon, Best Buy',
                    enabled: !_isLoading,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              EditSectionCard(
                title: 'Description',
                children: [
                  TextFormField(
                    controller: _descriptionController,
                    enabled: !_isLoading,
                    maxLines: 3,
                    style: const TextStyle(fontSize: 13, height: 1.45),
                    decoration: editInputDecoration(
                      context,
                      hint: 'Add product description',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Dialog for editing warranty details
class EditWarrantyDialog extends StatefulWidget {
  final Product product;
  final Warranty warranty;

  const EditWarrantyDialog({
    super.key,
    required this.product,
    required this.warranty,
  });

  @override
  State<EditWarrantyDialog> createState() => _EditWarrantyDialogState();
}

class _EditWarrantyDialogState extends State<EditWarrantyDialog> {
  final _formKey = GlobalKey<FormState>();
  final _typeController = TextEditingController();
  final _customTypeController = TextEditingController();
  final _providerController = TextEditingController();
  final _notesController = TextEditingController();
  final _durationController = TextEditingController();
  String? _selectedWarrantyType;
  late DateTime _startDate;
  late DateTime _endDate;
  late WarrantyDurationUnitOption _durationUnit;
  String? _receiptImageUrl;
  bool _isLoading = false;
  bool _hasChanges = false;
  String? _dateError;

  late ProductServiceV2 _productService;
  late StorageManager _storageManager;
  late LocalImageService _imageService;
  bool _initialized = false;

  /// All selectable warranty types: built-in defaults plus any custom ones
  /// the user has added (persisted per-account, backed up to Drive), plus
  /// this warranty's current type if it isn't among them yet (e.g. a
  /// custom type saved on another device before syncing, or from an older
  /// backup) so the dropdown always has a matching item for it.
  List<String> get _warrantyTypeOptions {
    final options = [
      ...kDefaultWarrantyTypes,
      ..._storageManager.customWarrantyTypeNames,
    ];
    final current = widget.warranty.type;
    if (current.isNotEmpty && !options.contains(current)) {
      options.add(current);
    }
    return options;
  }

  @override
  void initState() {
    super.initState();
    // Pre-populate with existing warranty data
    _typeController.text = widget.warranty.type;
    _selectedWarrantyType = widget.warranty.type.isEmpty
        ? null
        : widget.warranty.type;
    _providerController.text = widget.warranty.provider ?? '';
    _notesController.text = widget.warranty.notes ?? '';
    _startDate = widget.warranty.startDate;
    _endDate = widget.warranty.endDate;
    _receiptImageUrl = widget.warranty.receiptImageUrl;

    final months = _monthDifference(_startDate, _endDate);
    if (months % 12 == 0) {
      _durationUnit = WarrantyDurationUnitOption.year;
      _durationController.text = (months ~/ 12).toString();
    } else {
      _durationUnit = WarrantyDurationUnitOption.month;
      _durationController.text = months.toString();
    }

    // Add listeners to track changes
    _typeController.addListener(_checkForChanges);
    _providerController.addListener(_checkForChanges);
    _notesController.addListener(_checkForChanges);
    _durationController.addListener(_checkForChanges);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _productService = Provider.of<ProductServiceV2>(context, listen: false);
      _storageManager = Provider.of<StorageManager>(context, listen: false);
      _imageService = _storageManager.imageService;
      _initialized = true;
    }
  }

  @override
  void dispose() {
    _typeController.dispose();
    _customTypeController.dispose();
    _providerController.dispose();
    _notesController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  void _checkForChanges() {
    final hasChanges =
        _typeController.text != widget.warranty.type ||
        _providerController.text != (widget.warranty.provider ?? '') ||
        _notesController.text != (widget.warranty.notes ?? '') ||
        _startDate != widget.warranty.startDate ||
        _endDate != widget.warranty.endDate ||
        _receiptImageUrl != widget.warranty.receiptImageUrl;

    if (_hasChanges != hasChanges) {
      setState(() {
        _hasChanges = hasChanges;
      });
    }
  }

  bool _isPDF(String? filePath) {
    if (filePath == null) return false;
    final lowerPath = filePath.toLowerCase();
    // Check if URL contains .pdf (handles local file paths)
    return lowerPath.contains('.pdf');
  }

  Future<void> _pickReceiptImage() async {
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
          maxWidth: 1920,
          maxHeight: 1080,
          imageQuality: 85,
          validateSize: true,
        );

        if (image != null) {
          setState(() {
            _receiptImageUrl = image.path;
          });
          _checkForChanges();

          if (mounted) {}
        }
      } else if (choice == 'pdf') {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: ['pdf'],
        );

        if (result != null && result.files.single.path != null) {
          // Check file size (max 1MB)
          final pdfFile = File(result.files.single.path!);
          final int fileSizeBytes = await pdfFile.length();
          const int maxFileSizeBytes = 1 * 1024 * 1024; // 1MB

          if (fileSizeBytes > maxFileSizeBytes) {
            final double fileSizeMB = fileSizeBytes / (1024 * 1024);
            if (mounted) {
              SnackBarUtils.showError(
                context,
                'PDF size (${fileSizeMB.toStringAsFixed(2)} MB) exceeds 1 MB limit. Please choose a smaller file.',
              );
            }
            return;
          }

          setState(() {
            _receiptImageUrl = result.files.single.path;
          });
          _checkForChanges();

          if (mounted) {}
        }
      }
    } catch (e) {
      if (mounted) {
        AppLogger.error('[ProductDetails] Failed to select file', error: e);
        SnackBarUtils.showError(context, 'Failed to select file');
      }
    }
  }

  void _syncEndDateFromDuration() {
    final durationValue = int.tryParse(_durationController.text.trim());
    if (durationValue == null || durationValue <= 0) {
      _dateError = 'Enter a valid warranty duration';
      return;
    }

    _endDate = _addDurationToDate(_startDate, durationValue, _durationUnit);
    _dateError = null;
  }

  Future<void> _selectStartDate() async {
    final DateTime? picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2000),
      // Never before an already-saved date, or the picker throws.
      lastDate: _latest(DateTime.now(), _startDate),
    );

    if (picked != null) {
      setState(() {
        _startDate = picked;
        _syncEndDateFromDuration();
      });
      _checkForChanges();
    }
  }

  Widget _buildReceiptPreviewContent() {
    if (_isPDF(_receiptImageUrl)) {
      return Container(
        width: double.infinity,
        height: double.infinity,
        color: Theme.of(context).colorScheme.surfaceVariant,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.picture_as_pdf, size: 48, color: Colors.red),
              const SizedBox(height: 8),
              Text(
                'PDF Document',
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (_receiptImageUrl!.startsWith('/')) {
      return Image.file(
        File(_receiptImageUrl!),
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) {
          return const Icon(Icons.error);
        },
      );
    }

    return AppImage(
      imageUrl: _receiptImageUrl!,
      fit: BoxFit.cover,
      placeholder: (context, url) => ShimmerLoading.shimmer(
        context: context,
        child: Container(color: Colors.grey),
      ),
      errorWidget: (context, url, error) => const Icon(Icons.error),
    );
  }

  Future<void> _saveWarranty() async {
    // Dismiss keyboard
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) return;

    // Date validation is now handled inline
    if (_dateError != null) {
      return;
    }

    final loadingStartedAt = DateTime.now();
    setState(() => _isLoading = true);

    try {
      String? receiptImageUrl = widget.warranty.receiptImageUrl;

      // Check if user deleted the receipt
      if (_receiptImageUrl == null && widget.warranty.receiptImageUrl != null) {
        // User deleted the receipt, remove old image from local storage
        try {
          await _imageService.deleteImage(widget.warranty.receiptImageUrl!);
        } catch (e) {
          // Log but continue - deletion failure shouldn't block update
          print('Failed to delete old receipt image: $e');
        }
        receiptImageUrl = null;
      } else if (_receiptImageUrl != null &&
          _receiptImageUrl!.startsWith('/') &&
          _receiptImageUrl != widget.warranty.receiptImageUrl) {
        // User selected a genuinely new receipt image (different from the
        // one already saved) - delete the old one first if it exists.
        if (widget.warranty.receiptImageUrl != null) {
          try {
            await _imageService.deleteImage(widget.warranty.receiptImageUrl!);
          } catch (e) {
            // Log but continue
            print('Failed to delete old receipt image: $e');
          }
        }

        // Save new image locally
        try {
          receiptImageUrl = await _imageService.saveReceiptImage(
            userId: widget.product.userId,
            productId: widget.product.id,
            warrantyId: widget.warranty.id,
            imageFile: File(_receiptImageUrl!),
          );
        } catch (e) {
          if (mounted) {
            SnackBarUtils.showWarning(
              context,
              'Image upload failed, but proceeding',
            );
          }
        }
      }

      // Update warranty using ProductService
      await _productService.updateWarranty(
        productId: widget.product.id,
        warrantyId: widget.warranty.id,
        type: _typeController.text.trim(),
        startDate: _startDate,
        endDate: _endDate,
        provider: _providerController.text.trim().isEmpty
            ? null
            : _providerController.text.trim(),
        receiptImageUrl: receiptImageUrl,
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
      );

      if (mounted) {
        const minLoaderDuration = Duration(milliseconds: 450);
        final elapsed = DateTime.now().difference(loadingStartedAt);
        if (elapsed < minLoaderDuration) {
          await Future.delayed(minLoaderDuration - elapsed);
        }
        Navigator.pop(context, true); // Return true to indicate success
      }
    } catch (e) {
      if (mounted) {
        print('Failed to update warranty: $e');
        SnackBarUtils.showError(context, 'Failed to update warranty');
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  static IconData _warrantyTypeIcon(String type) {
    switch (type) {
      case 'Manufacturer':
        return Icons.factory_outlined;
      case 'Extended':
        return Icons.add_moderator_outlined;
      case 'Motor':
        return Icons.directions_car_outlined;
      case 'Insurance':
        return Icons.health_and_safety_outlined;
      case 'Service':
        return Icons.build_outlined;
      case 'Accidental Damage':
        return Icons.umbrella_outlined;
      case kAddWarrantyTypeValue:
        return Icons.add_rounded;
      default:
        return Icons.verified_user_outlined;
    }
  }

  void _selectWarrantyType(String value) {
    setState(() {
      _selectedWarrantyType = value;
      _typeController.text = value;
      _customTypeController.clear();
    });
    _checkForChanges();
  }

  Future<void> _handleWarrantyTypeSelected(String value) async {
    if (value == kAddWarrantyTypeValue) {
      final newType = await showAddWarrantyTypeDialog(
        context,
        storageManager: _storageManager,
        existingTypes: _warrantyTypeOptions,
      );
      if (newType == null || !mounted) return;
      _selectWarrantyType(newType);
      return;
    }
    _selectWarrantyType(value);
  }

  Widget _buildReceiptSlot() {
    final url = _receiptImageUrl;
    final hasFile = url != null;
    final isPdf = _isPDF(url);
    final Widget thumbnail;
    if (!hasFile) {
      thumbnail = const EditThumbIcon(
        icon: Icons.receipt_long_outlined,
        color: AppColors.primary,
      );
    } else if (isPdf) {
      thumbnail = const EditThumbIcon(
        icon: Icons.picture_as_pdf_outlined,
        color: AppColors.error,
        caption: 'PDF',
      );
    } else {
      thumbnail = _buildReceiptPreviewContent();
    }

    return EditFileSlot(
      thumbnail: thumbnail,
      title: hasFile ? url.split('/').last : 'No receipt or certificate',
      subtitle: hasFile
          ? (isPdf ? 'PDF document' : 'Image')
          : 'Add an image or PDF',
      actions: [
        EditSlotButton(
          icon: hasFile ? Icons.refresh_rounded : Icons.add_rounded,
          tooltip: hasFile ? 'Replace' : 'Add receipt',
          onPressed: _isLoading ? null : _pickReceiptImage,
        ),
        if (hasFile)
          EditSlotButton(
            icon: Icons.close_rounded,
            tooltip: 'Remove',
            destructive: true,
            onPressed: _isLoading
                ? null
                : () {
                    setState(() => _receiptImageUrl = null);
                    _checkForChanges();
                  },
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return EditFormScaffold(
      title: 'Edit Warranty',
      hasChanges: _hasChanges,
      isLoading: _isLoading,
      loadingText: 'Updating warranty...',
      onSave: _saveWarranty,
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              EditSectionCard(
                title: 'Warranty Identity',
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const EditFieldLabel('Warranty Type', required: true),
                      EditChoiceGrid<String>(
                        options: [
                          ..._warrantyTypeOptions,
                          kAddWarrantyTypeValue,
                        ],
                        selected: _selectedWarrantyType,
                        labelOf: (t) =>
                            t == kAddWarrantyTypeValue ? 'Add New' : t,
                        iconOf: _warrantyTypeIcon,
                        accent: AppColors.primary,
                        onSelected: _isLoading
                            ? null
                            : _handleWarrantyTypeSelected,
                      ),
                    ],
                  ),
                  EditTextField(
                    label: 'Provider',
                    controller: _providerController,
                    hint: 'Company or provider name',
                    enabled: !_isLoading,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              EditSectionCard(
                title: 'Coverage Period & Duration',
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: EditDateField(
                          label: 'Start Date',
                          required: true,
                          date: _startDate,
                          onTap: _isLoading ? null : _selectStartDate,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: EditDateField(
                          label: 'Expiration Date',
                          date: _endDate,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: EditTextField(
                          label: 'Duration',
                          required: true,
                          controller: _durationController,
                          hint: 'e.g., 12',
                          keyboardType: TextInputType.number,
                          enabled: !_isLoading,
                          onChanged: (_) {
                            setState(_syncEndDateFromDuration);
                            _checkForChanges();
                          },
                          validator: (value) {
                            final v = int.tryParse((value ?? '').trim());
                            if (v == null || v <= 0) {
                              return 'Enter valid duration';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: EditSegmentedToggle<WarrantyDurationUnitOption>(
                          options: WarrantyDurationUnitOption.values,
                          selected: _durationUnit,
                          labelOf: (u) => u == WarrantyDurationUnitOption.month
                              ? 'Months'
                              : 'Years',
                          onChanged: _isLoading
                              ? null
                              : (value) {
                                  setState(() {
                                    _durationUnit = value;
                                    _syncEndDateFromDuration();
                                  });
                                  _checkForChanges();
                                },
                        ),
                      ),
                    ],
                  ),
                  if (_dateError != null)
                    Row(
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 15,
                          color: AppColors.error,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _dateError!,
                          style: const TextStyle(
                            color: AppColors.error,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    )
                  else
                    CoveragePreviewStrip(start: _startDate, end: _endDate),
                ],
              ),
              const SizedBox(height: 16),
              EditSectionCard(
                title: 'Warranty Proof & Notes',
                children: [
                  _buildReceiptSlot(),
                  EditTextField(
                    label: 'Notes',
                    controller: _notesController,
                    hint: 'Add any additional notes',
                    maxLines: 3,
                    enabled: !_isLoading,
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

DateTime _latest(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
