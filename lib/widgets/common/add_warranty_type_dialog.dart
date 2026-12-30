import 'package:flutter/material.dart';
import '../../screens/product/widgets/edit_form_widgets.dart';
import '../../services/storage_manager.dart';
import '../../utils/app_colors.dart';
import '../../utils/warranty_types.dart';

/// Shows a dialog for creating a new warranty type (replaces the old
/// free-text "Other" option in warranty type pickers): a name field, an
/// icon picker and a color accent picker. Also lets the user remove
/// previously added custom types. Returns the newly created/selected type
/// name, or `null` if the user cancelled without creating one.
Future<String?> showAddWarrantyTypeDialog(
  BuildContext context, {
  required StorageManager storageManager,
  required List<String> existingTypes,
}) {
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => _AddWarrantyTypeDialog(
      storageManager: storageManager,
      existingTypes: existingTypes,
    ),
  );
}

class _AddWarrantyTypeDialog extends StatefulWidget {
  final StorageManager storageManager;
  final List<String> existingTypes;

  const _AddWarrantyTypeDialog({
    required this.storageManager,
    required this.existingTypes,
  });

  @override
  State<_AddWarrantyTypeDialog> createState() => _AddWarrantyTypeDialogState();
}

class _AddWarrantyTypeDialogState extends State<_AddWarrantyTypeDialog> {
  // Owned by this State so Flutter disposes it only once the dialog route
  // (and its closing animation) has actually finished, instead of racing
  // with the still-mounted TextFormField if disposed right after pop().
  final _controller = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  late List<CustomWarrantyType> _customTypes;
  String _selectedIcon = kDefaultWarrantyTypeIconKey;
  String _selectedColor = kDefaultWarrantyTypeColorKey;

  @override
  void initState() {
    super.initState();
    // Passed in directly rather than read via Provider.of, so this is safe
    // to use immediately without waiting for didChangeDependencies().
    _customTypes = widget.storageManager.customWarrantyTypes;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool _isDuplicate(String trimmed) {
    final lower = trimmed.toLowerCase();
    return widget.existingTypes.any((t) => t.toLowerCase() == lower) ||
        _customTypes.any((t) => t.name.toLowerCase() == lower);
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final name = _controller.text.trim();
    await widget.storageManager.addCustomWarrantyType(
      name,
      icon: _selectedIcon,
      color: _selectedColor,
    );
    if (!mounted) return;
    Navigator.pop(context, name);
  }

  Future<void> _confirmDelete(CustomWarrantyType type) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete warranty type?'),
        content: Text(
          'Remove "${type.name}" from your warranty type list? '
          'Products already using it keep showing it.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.storageManager.removeCustomWarrantyType(type.name);
    if (!mounted) return;
    setState(() {
      _customTypes = widget.storageManager.customWarrantyTypes;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      title: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              Icons.auto_awesome_rounded,
              color: AppColors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'New Warranty Type',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                ),
                Text(
                  'Saved to your list for future products',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const EditFieldLabel('Type Name', required: true),
                TextFormField(
                  controller: _controller,
                  autofocus: true,
                  maxLength: 28,
                  textCapitalization: TextCapitalization.words,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                  decoration: editInputDecoration(
                    context,
                    hint: 'e.g., Battery, Software',
                  ),
                  validator: (value) {
                    final trimmed = (value ?? '').trim();
                    if (trimmed.isEmpty) {
                      return 'Please enter a warranty type';
                    }
                    if (_isDuplicate(trimmed)) {
                      return 'This warranty type already exists';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  'Icon',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: kWarrantyTypeIconChoices.entries.map((entry) {
                    final isSelected = _selectedIcon == entry.key;
                    final color = warrantyTypeColorFor(_selectedColor);
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _selectedIcon = entry.key),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? color.withValues(alpha: 0.15)
                              : AppColors.surfaceVariant,
                          borderRadius: BorderRadius.circular(12),
                          border: isSelected
                              ? Border.all(color: color, width: 1.5)
                              : null,
                        ),
                        child: Icon(
                          entry.value,
                          size: 18,
                          color: isSelected ? color : AppColors.textMuted,
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                Text(
                  'Tag Color',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: kWarrantyTypeColorChoices.entries.map((entry) {
                    final isSelected = _selectedColor == entry.key;
                    return InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => setState(() => _selectedColor = entry.key),
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: entry.value,
                          shape: BoxShape.circle,
                          border: isSelected
                              ? Border.all(
                                  color: AppColors.textPrimary,
                                  width: 2,
                                )
                              : null,
                        ),
                        child: isSelected
                            ? const Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    );
                  }).toList(),
                ),
                if (_customTypes.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 12),
                  Text(
                    'Your custom types',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _customTypes.map((type) {
                      final color = warrantyTypeColorFor(type.color);
                      return Container(
                        padding: const EdgeInsets.only(
                          left: 10,
                          right: 4,
                          top: 4,
                          bottom: 4,
                        ),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: color.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              warrantyTypeIconFor(type.icon),
                              size: 14,
                              color: color,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              type.name,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: color,
                              ),
                            ),
                            InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => _confirmDelete(type),
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Icon(
                                  Icons.close_rounded,
                                  size: 14,
                                  color: color,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save & Select')),
      ],
    );
  }
}
