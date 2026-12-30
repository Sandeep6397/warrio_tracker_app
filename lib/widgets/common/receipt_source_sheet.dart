import 'package:flutter/material.dart';
import '../../utils/app_colors.dart';

/// "Select Receipt/Certificate" chooser. Resolves to 'camera', 'gallery',
/// 'pdf', or null when dismissed.
Future<String?> showReceiptSourceSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0xFF0F172A).withValues(alpha: 0.55),
    builder: (context) => const _ReceiptSourceSheet(),
  );
}

class _ReceiptSourceSheet extends StatelessWidget {
  const _ReceiptSourceSheet();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hairline = scheme.outline.withValues(alpha: 0.18);

    Widget option({
      required String value,
      required IconData icon,
      required Color color,
      required String title,
      required String subtitle,
    }) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Material(
          color: scheme.onSurface.withValues(alpha: 0.035),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: hairline),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.pop(context, value),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(icon, color: color, size: 20),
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
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: Border(top: BorderSide(color: hairline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outline.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Select Receipt/Certificate',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  InkResponse(
                    onTap: () => Navigator.pop(context),
                    radius: 18,
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: scheme.onSurface.withValues(alpha: 0.06),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        size: 17,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              option(
                value: 'camera',
                icon: Icons.photo_camera_outlined,
                color: AppColors.primary,
                title: 'Take Photo',
                subtitle: 'Capture printed warranty card or receipt',
              ),
              option(
                value: 'gallery',
                icon: Icons.image_outlined,
                color: AppColors.success,
                title: 'Choose from Gallery',
                subtitle: 'Select an existing photo or screenshot',
              ),
              option(
                value: 'pdf',
                icon: Icons.picture_as_pdf_outlined,
                color: AppColors.error,
                title: 'Choose PDF',
                subtitle: 'Attach a digital invoice or PDF certificate',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
