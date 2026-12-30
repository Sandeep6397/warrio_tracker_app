import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import '../services/ocr_service.dart';
import '../utils/app_colors.dart';
import '../utils/app_text_styles.dart';
import '../utils/snackbar_utils.dart';
import '../utils/app_logger.dart';

/// Widget to demonstrate OCR functionality
/// Can be used to scan receipts and extract information
/// Supports both images (JPEG, PNG) and PDF files
class OcrReceiptScanner extends StatefulWidget {
  /// Callback when receipt info is extracted
  final Function(Map<String, dynamic> receiptInfo)? onReceiptScanned;

  const OcrReceiptScanner({super.key, this.onReceiptScanned});

  @override
  State<OcrReceiptScanner> createState() => _OcrReceiptScannerState();
}

class _OcrReceiptScannerState extends State<OcrReceiptScanner> {
  final OcrService _ocrService = OcrService();
  final ImagePicker _imagePicker = ImagePicker();

  File? _selectedImage;
  bool _isProcessing = false;
  Map<String, dynamic>? _extractedInfo;
  String? _rawText;

  @override
  void initState() {
    super.initState();
    _ocrService.initialize();
  }

  @override
  void dispose() {
    _ocrService.dispose();
    super.dispose();
  }

  /// Pick image from camera
  Future<void> _takePhoto() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
      );

      if (image != null) {
        setState(() {
          _selectedImage = File(image.path);
          _extractedInfo = null;
          _rawText = null;
        });

        await _processImage();
      }
    } catch (e) {
      AppLogger.error('[OCR] Failed to take photo', error: e);
      if (mounted) {
        SnackBarUtils.showError(context, 'Failed to take photo');
      }
    }
  }

  /// Pick image from gallery
  Future<void> _pickFromGallery() async {
    try {
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );

      if (image != null) {
        setState(() {
          _selectedImage = File(image.path);
          _extractedInfo = null;
          _rawText = null;
        });

        await _processImage();
      }
    } catch (e) {
      AppLogger.error('[OCR] Failed to pick image', error: e);
      if (mounted) {
        SnackBarUtils.showError(context, 'Failed to pick image');
      }
    }
  }

  /// Pick PDF file from storage
  Future<void> _pickPDF() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (result != null && result.files.single.path != null) {
        setState(() {
          _selectedImage = File(result.files.single.path!);
          _extractedInfo = null;
          _rawText = null;
        });

        await _processImage();
      }
    } catch (e) {
      AppLogger.error('[OCR] Failed to pick PDF', error: e);
      if (mounted) {
        SnackBarUtils.showError(context, 'Failed to pick PDF');
      }
    }
  }

  /// Process image with OCR
  Future<void> _processImage() async {
    if (_selectedImage == null) return;

    setState(() => _isProcessing = true);

    try {
      // Extract structured receipt information (supports PDF and images)
      final receiptInfo = await _ocrService.extractReceiptInfo(_selectedImage!);

      // Also get raw text for display
      final fullResult = await _ocrService.extractTextFromFile(_selectedImage!);

      setState(() {
        _extractedInfo = receiptInfo;
        _rawText = fullResult['rawText'] as String;
        _isProcessing = false;
      });

      if (mounted) {
        SnackBarUtils.showSuccess(context, 'Receipt scanned successfully!');
      }

      // Callback with extracted info
      if (widget.onReceiptScanned != null && receiptInfo.isNotEmpty) {
        widget.onReceiptScanned!(receiptInfo);
      }
    } catch (e) {
      AppLogger.error('[OCR] File processing failed', error: e);
      setState(() => _isProcessing = false);

      if (mounted) {
        SnackBarUtils.showError(
          context,
          'Failed to scan receipt. Please try again.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Receipt'),
        backgroundColor: AppColors.primary,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Instructions
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.primary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Icon(Icons.receipt_long, size: 48, color: AppColors.primary),
                  const SizedBox(height: 12),
                  Text(
                    'Scan Your Receipt',
                    style: AppTextStyles.h3.copyWith(color: AppColors.primary),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Take a photo or upload a PDF/image of your receipt to extract warranty information automatically',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.bodyMedium.copyWith(
                      color: Colors.grey[700],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // Action buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isProcessing ? null : _takePhoto,
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Take Photo'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isProcessing ? null : _pickFromGallery,
                    icon: const Icon(Icons.photo_library),
                    label: const Text('Gallery'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 12),

            // PDF button
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isProcessing ? null : _pickPDF,
                icon: const Icon(Icons.picture_as_pdf),
                label: const Text('Upload PDF Receipt'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.secondary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),

            if (_isProcessing) ...[
              const SizedBox(height: 32),
              const Center(
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('Scanning receipt...'),
                  ],
                ),
              ),
            ],

            if (_selectedImage != null && !_isProcessing) ...[
              const SizedBox(height: 24),

              // Image preview
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey[300]!),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.file(
                    _selectedImage!,
                    fit: BoxFit.cover,
                    height: 200,
                  ),
                ),
              ),

              const SizedBox(height: 24),

              // Extracted information
              if (_extractedInfo != null) ...[
                // Confidence Score Header
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Extracted Information',
                        style: AppTextStyles.h3,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _buildConfidenceBadge(
                      _extractedInfo!['confidencePercent'] ?? 0,
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                _buildInfoCard(
                  icon: Icons.store,
                  label: 'Store Name',
                  value: _extractedInfo!['storeName'],
                ),

                _buildInfoCard(
                  icon: Icons.calendar_today,
                  label: 'Purchase Date',
                  value: _extractedInfo!['date'],
                ),

                _buildInfoCard(
                  icon: Icons.attach_money,
                  label: 'Amount',
                  value: _extractedInfo!['amount'],
                ),

                _buildInfoCard(
                  icon: Icons.shield,
                  label: 'Warranty Duration',
                  value: _extractedInfo!['warrantyDuration'],
                ),

                if (_extractedInfo!['products'] != null &&
                    (_extractedInfo!['products'] as List).isNotEmpty) ...[
                  _buildInfoCard(
                    icon: Icons.shopping_bag,
                    label: 'Products',
                    value: (_extractedInfo!['products'] as List).join(', '),
                  ),
                ],
              ],

              // Raw text (expandable)
              if (_rawText != null && _rawText!.isNotEmpty) ...[
                const SizedBox(height: 24),
                ExpansionTile(
                  title: Text(
                    'Raw Text (${_rawText!.length} characters)',
                    style: AppTextStyles.bodyLarge.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.grey[100],
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: SelectableText(
                        _rawText!,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: Colors.grey[800],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],

            const SizedBox(height: 100),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard({
    required IconData icon,
    required String label,
    required String? value,
  }) {
    if (value == null) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppColors.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: AppColors.primary, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: AppTextStyles.bodySmall.copyWith(
                    color: Colors.grey[600],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  value,
                  style: AppTextStyles.bodyLarge.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConfidenceBadge(int confidencePercent) {
    // Determine color based on confidence level
    Color badgeColor;
    IconData badgeIcon;

    if (confidencePercent >= 75) {
      badgeColor = Colors.green;
      badgeIcon = Icons.check_circle;
    } else if (confidencePercent >= 50) {
      badgeColor = Colors.orange;
      badgeIcon = Icons.warning_rounded;
    } else {
      badgeColor = Colors.red;
      badgeIcon = Icons.error_outline;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: badgeColor.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: badgeColor.withOpacity(0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(badgeIcon, size: 14, color: badgeColor),
          const SizedBox(width: 4),
          Text(
            '$confidencePercent%',
            style: AppTextStyles.bodySmall.copyWith(
              color: badgeColor,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}
