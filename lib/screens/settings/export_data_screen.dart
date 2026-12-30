import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/product_model.dart';
import '../../services/data_export_service.dart';
import '../../services/product_service_v2.dart';
import '../../utils/app_logger.dart';
import '../../utils/snackbar_utils.dart';
import '../../widgets/common/subpage_header.dart';
import 'data_ui.dart';

enum _ExportFormat { zip, json, csv, text }

class ExportDataScreen extends StatefulWidget {
  const ExportDataScreen({super.key});

  @override
  State<ExportDataScreen> createState() => _ExportDataScreenState();
}

class _ExportDataScreenState extends State<ExportDataScreen> {
  _ExportFormat _format = _ExportFormat.json;
  bool _exporting = false;
  String? _lastFilePath;
  _ExportFormat? _lastFormat;

  String _ext(_ExportFormat f) => switch (f) {
    _ExportFormat.zip => 'zip',
    _ExportFormat.json => 'json',
    _ExportFormat.csv => 'csv',
    _ExportFormat.text => 'txt',
  };

  String _name(_ExportFormat f) => switch (f) {
    _ExportFormat.zip => 'ZIP',
    _ExportFormat.json => 'JSON',
    _ExportFormat.csv => 'CSV',
    _ExportFormat.text => 'Text',
  };

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    final service = DataExportService(
      productService: Provider.of<ProductServiceV2>(context, listen: false),
    );
    try {
      final path = switch (_format) {
        _ExportFormat.zip => await service.exportAsZip(),
        _ExportFormat.json => await service.exportAsJSON(),
        _ExportFormat.csv => await service.exportAsCSV(),
        _ExportFormat.text => await service.exportAsText(),
      };
      if (!mounted) return;
      setState(() {
        _lastFilePath = path;
        _lastFormat = _format;
      });
      AppLogger.info('[Export] Successfully exported data as ${_ext(_format)}');
      await service.shareExportFile(path, _name(_format));
    } catch (e, stackTrace) {
      AppLogger.error(
        '[Export] Failed to export data',
        error: e,
        stackTrace: stackTrace,
      );
      if (mounted) {
        SnackBarUtils.showError(context, 'Failed to export data: $e');
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _shareAgain() async {
    final path = _lastFilePath;
    final format = _lastFormat;
    if (path == null || format == null) return;
    final service = DataExportService(
      productService: Provider.of<ProductServiceV2>(context, listen: false),
    );
    try {
      await service.shareExportFile(path, _name(format));
    } catch (e) {
      if (mounted) SnackBarUtils.showError(context, 'Failed to share: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = DataUi(context);
    final productService = Provider.of<ProductServiceV2>(context);
    return Scaffold(
      body: SafeArea(
        child: StreamBuilder<List<Product>>(
          stream: productService.getProducts(),
          builder: (context, snapshot) {
            final products = snapshot.data ?? const <Product>[];
            final warranties = products.fold<int>(
              0,
              (s, p) => s + p.warranties.length,
            );
            final active = products.fold<int>(
              0,
              (s, p) => s + p.activeWarrantyCount,
            );
            final empty = snapshot.hasData && products.isEmpty;
            final photos = products.fold<int>(
              0,
              (s, p) =>
                  s +
                  (p.productImageUrl?.isNotEmpty == true ? 1 : 0) +
                  p.warranties
                      .where((w) => w.receiptImageUrl?.isNotEmpty == true)
                      .length,
            );
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                const SubpageHeader(title: 'Export My Data'),
                const SizedBox(height: 16),
                _summaryCard(ui, products.length, warranties, active),
                const SizedBox(height: 20),
                ui.label('Choose export format'),
                const SizedBox(height: 10),
                _formatCard(
                  ui,
                  _ExportFormat.zip,
                  icon: Icons.folder_zip_outlined,
                  title: 'ZIP',
                  badge: 'DATA + PHOTOS',
                  color: ui.accent,
                  description:
                      'JSON backup plus $photos product '
                      '${photos == 1 ? 'photo' : 'photos & receipts'} in one '
                      'file. Restorable via Import.',
                ),
                const SizedBox(height: 10),
                _formatCard(
                  ui,
                  _ExportFormat.json,
                  icon: Icons.data_object_rounded,
                  title: 'JSON',
                  badge: 'RESTORABLE',
                  color: ui.emerald,
                  description:
                      'Full backup with warranties & notes, without photos. '
                      'Can be imported back into Warrio.',
                ),
                const SizedBox(height: 10),
                _formatCard(
                  ui,
                  _ExportFormat.csv,
                  icon: Icons.table_chart_outlined,
                  title: 'CSV',
                  badge: 'SPREADSHEETS',
                  color: ui.sky,
                  description:
                      'One row per warranty. Opens in Excel, Google Sheets '
                      'or Numbers.',
                ),
                const SizedBox(height: 10),
                _formatCard(
                  ui,
                  _ExportFormat.text,
                  icon: Icons.description_outlined,
                  title: 'TXT',
                  badge: 'READABLE REPORT',
                  color: ui.amber,
                  description:
                      'Plain-text report with statistics, products, '
                      'warranties and notes.',
                ),
                const SizedBox(height: 20),
                _locationCard(ui),
                if (_lastFilePath != null) ...[
                  const SizedBox(height: 12),
                  _savedCard(ui),
                ],
                const SizedBox(height: 20),
                ui.primaryButton(
                  label: _exporting
                      ? 'Exporting...'
                      : 'Export & Share ${_name(_format)}',
                  icon: Icons.ios_share_rounded,
                  busy: _exporting,
                  onTap: _exporting || empty ? null : _export,
                ),
                if (empty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Add a product first — there is nothing to export yet.',
                    textAlign: TextAlign.center,
                    style: ui.caption(),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.info_outline_rounded, size: 13, color: ui.muted),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Exports are not encrypted. Only ZIP includes photos.',
                        style: TextStyle(fontSize: 10.5, color: ui.muted),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _summaryCard(DataUi ui, int products, int warranties, int active) {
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
                  color: ui.accentBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.file_download_outlined,
                  size: 20,
                  color: ui.accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Ready to Export', style: ui.title(15)),
                    const SizedBox(height: 2),
                    Text(
                      'Everything stored on this device',
                      style: ui.caption(),
                    ),
                  ],
                ),
              ),
              ui.tag('Schema v1.0', ui.accent),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: ui.statTile('$products', 'Products')),
              const SizedBox(width: 8),
              Expanded(child: ui.statTile('$warranties', 'Warranties')),
              const SizedBox(width: 8),
              Expanded(
                child: ui.statTile(
                  '$active',
                  'Active',
                  valueColor: ui.emerald,
                  tint: ui.emerald,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _formatCard(
    DataUi ui,
    _ExportFormat format, {
    required IconData icon,
    required String title,
    required String badge,
    required Color color,
    required String description,
  }) {
    final selected = _format == format;
    return Material(
      color: selected ? ui.accentBg : Theme.of(context).cardColor,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: _exporting ? null : () => setState(() => _format = format),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? ui.accent : ui.scheme.outlineVariant,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, size: 20, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(title, style: ui.title(14)),
                        ui.tag(badge, color, bordered: true),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(description, style: ui.caption()),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? ui.brand : Colors.transparent,
                  border: Border.all(
                    color: selected ? ui.brand : ui.scheme.outlineVariant,
                    width: 1.5,
                  ),
                ),
                child: selected
                    ? const Icon(Icons.check, size: 14, color: Colors.white)
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _locationCard(DataUi ui) {
    return ui.card(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.ios_share_rounded, size: 20, color: ui.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('How it\'s saved', style: ui.title(12.5)),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: ui.scheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'warrio_backup_<timestamp>.${_ext(_format)}',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10.5,
                      color: ui.sub,
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'The share sheet opens right after, so you can save it to '
                  'Downloads, Google Drive, email it, or send it anywhere '
                  'else you choose.',
                  style: ui.caption(10.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _savedCard(DataUi ui) {
    final fileName = _lastFilePath!.split('/').last;
    return ui.card(
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      color: ui.emerald.withValues(alpha: 0.08),
      borderColor: ui.emerald.withValues(alpha: 0.35),
      child: Row(
        children: [
          Icon(Icons.check_circle_rounded, size: 20, color: ui.emerald),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Saved & Shared',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: ui.emerald,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    color: ui.sub,
                  ),
                ),
              ],
            ),
          ),
          TextButton.icon(
            onPressed: _shareAgain,
            icon: Icon(Icons.share_outlined, size: 16, color: ui.accent),
            label: Text(
              'Share Again',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: ui.accent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
