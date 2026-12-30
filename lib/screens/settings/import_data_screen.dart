import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../services/data_import_service.dart';
import '../../services/product_service_v2.dart';
import '../../services/storage_manager.dart';
import '../../utils/app_logger.dart';
import '../../widgets/common/subpage_header.dart';
import 'data_ui.dart';

class ImportDataScreen extends StatefulWidget {
  const ImportDataScreen({super.key});

  @override
  State<ImportDataScreen> createState() => _ImportDataScreenState();
}

class _ImportDataScreenState extends State<ImportDataScreen> {
  bool _importing = false;
  ImportResult? _result;

  Future<void> _import() async {
    if (_importing) return;
    setState(() => _importing = true);
    final storage = Provider.of<StorageManager>(context, listen: false);
    final service = DataImportService(
      productService: Provider.of<ProductServiceV2>(context, listen: false),
      imageWriter: (fileName, bytes) => storage.imageService.writeImageBytes(
        userId: storage.userId,
        fileName: fileName,
        bytes: bytes,
      ),
    );
    ImportResult result;
    try {
      result = await service.importFromFile();
    } catch (e, stackTrace) {
      AppLogger.error(
        '[Import] Failed to import data',
        error: e,
        stackTrace: stackTrace,
      );
      result = ImportResult.error('Failed to import data: $e');
    }
    if (!mounted) return;
    setState(() {
      _importing = false;
      if (!result.cancelled) _result = result;
    });
    if (result.success) AppLogger.info('[Import] Successfully imported data');
  }

  @override
  Widget build(BuildContext context) {
    final ui = DataUi(context);
    final result = _result;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const SubpageHeader(title: 'Import My Data'),
            const SizedBox(height: 16),
            _rulesCard(ui),
            const SizedBox(height: 16),
            _pickerCard(ui),
            if (result != null) ...[
              const SizedBox(height: 16),
              result.success
                  ? _successCard(ui, result)
                  : _errorCard(ui, result),
            ],
          ],
        ),
      ),
    );
  }

  Widget _rulesCard(DataUi ui) {
    Widget rule(IconData icon, Color color, String text) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: ui.caption(11.5))),
        ],
      ),
    );
    return ui.card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: ui.emerald.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.verified_user_outlined,
                  size: 20,
                  color: ui.emerald,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Safe Non-Destructive Import', style: ui.title(14.5)),
                    const SizedBox(height: 2),
                    Text(
                      'Your existing data is never overwritten',
                      style: ui.caption(),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          rule(
            Icons.add_circle_outline_rounded,
            ui.emerald,
            'Adds products with their warranties, notes and photos (ZIP).',
          ),
          rule(
            Icons.content_copy_rounded,
            ui.amber,
            'Products with the same name & purchase date are skipped.',
          ),
          rule(
            Icons.data_object_rounded,
            ui.accent,
            'Warrio .zip (with photos) or .json backups are supported.',
          ),
        ],
      ),
    );
  }

  Widget _pickerCard(DataUi ui) {
    return CustomPaint(
      painter: _DashedBorderPainter(color: ui.scheme.outlineVariant),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 16),
        decoration: BoxDecoration(
          color: Theme.of(context).cardColor,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: ui.accentBg,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(
                Icons.upload_file_rounded,
                size: 26,
                color: ui.accent,
              ),
            ),
            const SizedBox(height: 12),
            Text('Select a Warrio .zip or .json backup', style: ui.title(14)),
            const SizedBox(height: 4),
            Text(
              'Usually wherever you saved it when exporting (Downloads, '
              'Drive, email, etc.)',
              textAlign: TextAlign.center,
              style: ui.caption(),
            ),
            const SizedBox(height: 16),
            ui.primaryButton(
              label: _importing
                  ? 'Validating & Importing...'
                  : 'Choose Backup File & Import',
              icon: Icons.folder_open_rounded,
              busy: _importing,
              onTap: _importing ? null : _import,
            ),
          ],
        ),
      ),
    );
  }

  Widget _errorCard(DataUi ui, ImportResult result) {
    return ui.card(
      color: ui.rose.withValues(alpha: 0.08),
      borderColor: ui.rose.withValues(alpha: 0.35),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, size: 22, color: ui.rose),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Import Failed',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: ui.rose,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  result.errorMessage ?? 'Import failed',
                  style: ui.caption(11.5),
                ),
                const SizedBox(height: 4),
                Text('No data was changed.', style: ui.caption(11)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _successCard(DataUi ui, ImportResult result) {
    final color = result.hasErrors ? ui.amber : ui.emerald;
    final size = result.fileSizeBytes;
    return ui.card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                result.hasErrors
                    ? Icons.warning_amber_rounded
                    : Icons.check_circle_rounded,
                size: 22,
                color: color,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      result.hasErrors
                          ? 'Import Completed with Issues'
                          : 'Import Complete',
                      style: ui.title(14.5),
                    ),
                    if (result.fileName != null)
                      Text(
                        size == null
                            ? result.fileName!
                            : '${result.fileName!} · ${_formatSize(size)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          color: ui.sub,
                        ),
                      ),
                    if (result.photosImported > 0)
                      Text(
                        '${result.photosImported} '
                        '${result.photosImported == 1 ? 'photo' : 'photos'} '
                        'restored',
                        style: ui.caption(),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ui.statTile(
                  '${result.productsImported}',
                  'Imported',
                  valueColor: ui.emerald,
                  tint: ui.emerald,
                  footnote: '${result.warrantiesImported} warranties',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ui.statTile(
                  '${result.skipped}',
                  'Skipped',
                  valueColor: ui.amber,
                  tint: ui.amber,
                  footnote: 'duplicates',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ui.statTile(
                  '${result.errors}',
                  'Failed',
                  valueColor: result.errors > 0 ? ui.rose : null,
                  tint: result.errors > 0 ? ui.rose : null,
                  footnote: 'errors',
                ),
              ),
            ],
          ),
          if (result.items.isNotEmpty) ...[
            const SizedBox(height: 16),
            ui.label('Item breakdown'),
            const SizedBox(height: 8),
            for (final item in result.items) _itemRow(ui, item),
          ],
        ],
      ),
    );
  }

  Widget _itemRow(DataUi ui, ImportItemResult item) {
    final (color, icon, text) = switch (item.status) {
      ImportItemStatus.imported => (
        ui.emerald,
        Icons.check_rounded,
        'IMPORTED',
      ),
      ImportItemStatus.skipped => (ui.amber, Icons.redo_rounded, 'SKIPPED'),
      ImportItemStatus.failed => (ui.rose, Icons.close_rounded, 'FAILED'),
    };
    final details = <String>[
      if (item.purchaseDate != null)
        DateFormat('d MMM yyyy').format(item.purchaseDate!),
      if (item.status == ImportItemStatus.imported)
        '${item.warrantyCount} '
            '${item.warrantyCount == 1 ? 'warranty' : 'warranties'}',
      if (item.reason != null) item.reason!,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: ui.scheme.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 16, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui.title(12.5),
                  ),
                  if (details.isNotEmpty)
                    Text(
                      details,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: ui.caption(10.5),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ui.tag(text, color),
          ],
        ),
      ),
    );
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _DashedBorderPainter extends CustomPainter {
  final Color color;
  _DashedBorderPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(24)),
      );
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + 6), paint);
        distance += 11;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.color != color;
}
