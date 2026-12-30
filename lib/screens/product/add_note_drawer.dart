import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models/product_note.dart';
import '../../services/product_service_v2.dart';
import '../../utils/app_colors.dart';
import '../../utils/snackbar_utils.dart';
import '../../utils/app_logger.dart';
import '../../widgets/common/progress_lock_overlay.dart';
import 'widgets/edit_form_widgets.dart';

class AddNoteDrawer extends StatefulWidget {
  final String productId;
  final ProductNote? noteToEdit;
  final Function() onNoteSaved;

  const AddNoteDrawer({
    super.key,
    required this.productId,
    this.noteToEdit,
    required this.onNoteSaved,
  });

  @override
  State<AddNoteDrawer> createState() => _AddNoteDrawerState();
}

class _AddNoteDrawerState extends State<AddNoteDrawer> {
  late ProductNoteCategory _selectedCategory;
  late TextEditingController _noteController;
  late DateTime _selectedDate;
  bool _isLoading = false;

  // Store original values for change detection
  late ProductNoteCategory _originalCategory;
  late String _originalNote;
  late DateTime _originalDate;

  @override
  void initState() {
    super.initState();
    _selectedCategory =
        widget.noteToEdit?.category ?? ProductNoteCategory.general;
    _noteController = TextEditingController(
      text: widget.noteToEdit?.note ?? '',
    );
    _selectedDate = widget.noteToEdit?.date ?? DateTime.now();

    // Store original values
    _originalCategory = _selectedCategory;
    _originalNote = widget.noteToEdit?.note ?? '';
    _originalDate = _selectedDate;

    // Listen to text changes
    _noteController.addListener(() {
      setState(() {}); // Trigger rebuild to update button state
    });
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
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

  /// Check if there are any changes from the original note
  bool _hasChanges() {
    if (widget.noteToEdit == null) {
      // For new notes, always allow saving if there's text
      return true;
    }

    // Check if anything changed
    return _selectedCategory != _originalCategory ||
        _noteController.text.trim() != _originalNote ||
        !_isSameDay(_selectedDate, _originalDate);
  }

  /// Compare two dates (ignoring time)
  bool _isSameDay(DateTime date1, DateTime date2) {
    return date1.year == date2.year &&
        date1.month == date2.month &&
        date1.day == date2.day;
  }

  Future<void> _saveNote() async {
    // Dismiss keyboard
    FocusScope.of(context).unfocus();

    if (_noteController.text.trim().isEmpty) {
      SnackBarUtils.showError(context, 'Please enter a note');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final productService = Provider.of<ProductServiceV2>(
        context,
        listen: false,
      );

      if (widget.noteToEdit != null) {
        // Update existing note
        await productService.updateNote(
          productId: widget.productId,
          noteId: widget.noteToEdit!.id,
          category: _selectedCategory,
          note: _noteController.text.trim(),
          date: _selectedDate,
        );
      } else {
        // Add new note
        await productService.addNote(
          productId: widget.productId,
          category: _selectedCategory,
          note: _noteController.text.trim(),
          date: _selectedDate,
        );
      }

      widget.onNoteSaved();

      if (mounted) {
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        AppLogger.error('[AddNote] Failed to add or update note', error: e);
        SnackBarUtils.showError(
          context,
          'Failed to ${widget.noteToEdit != null ? 'update' : 'add'} note',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.noteToEdit != null;
    final hasNoteText = _noteController.text.trim().isNotEmpty;
    final scheme = Theme.of(context).colorScheme;
    final canSave = !_isLoading && hasNoteText && (!isEditing || _hasChanges());
    final bannerColors = isEditing
        ? const [Color(0xFFD97706), Color(0xFFEA580C), Color(0xFFB45309)]
        : const [Color(0xFF4F46E5), Color(0xFF2563EB), Color(0xFF4338CA)];

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: Stack(
        children: [
          Container(
            color: Theme.of(context).cardColor,
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  // Header (coloured banner)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20, 10, 16, 18),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: bannerColors),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.35),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                isEditing
                                    ? Icons.edit_note_rounded
                                    : Icons.note_add_outlined,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isEditing ? 'Edit Note' : 'Add Note',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 17,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Track repairs, maintenance, and more',
                                    style: TextStyle(
                                      color: Colors.white.withValues(
                                        alpha: 0.85,
                                      ),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Material(
                              color: Colors.white.withValues(alpha: 0.15),
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: _isLoading
                                    ? null
                                    : () => Navigator.pop(context),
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
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Body
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                      physics: const AlwaysScrollableScrollPhysics(),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const EditFieldLabel('Category'),
                          Wrap(
                            spacing: 6,
                            runSpacing: 8,
                            children: ProductNoteCategory.values
                                .map(_buildCategoryChip)
                                .toList(),
                          ),
                          const SizedBox(height: 18),

                          const EditFieldLabel('Date'),
                          InkWell(
                            onTap: _isLoading ? null : _pickDate,
                            borderRadius: BorderRadius.circular(12),
                            child: InputDecorator(
                              decoration: editInputDecoration(context),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.calendar_today_rounded,
                                    size: 16,
                                    color: AppColors.primary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      DateFormat(
                                        'MMM d, y',
                                      ).format(_selectedDate),
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: scheme.onSurface,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '2000 – Today',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: scheme.onSurfaceVariant.withValues(
                                        alpha: 0.7,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 18),

                          const EditFieldLabel('Note'),
                          TextField(
                            controller: _noteController,
                            enabled: !_isLoading,
                            minLines: 5,
                            maxLines: 8,
                            textCapitalization: TextCapitalization.sentences,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              height: 1.4,
                            ),
                            decoration:
                                editInputDecoration(
                                  context,
                                  hint: 'Enter your note here...',
                                ).copyWith(
                                  contentPadding: const EdgeInsets.all(14),
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Buttons
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    decoration: BoxDecoration(
                      color: scheme.onSurface.withValues(alpha: 0.025),
                      border: Border(
                        top: BorderSide(
                          color: scheme.outline.withValues(alpha: 0.14),
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: OutlinedButton(
                              onPressed: _isLoading
                                  ? null
                                  : () => Navigator.pop(context),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: Theme.of(context).cardColor,
                                foregroundColor: scheme.onSurface,
                                side: BorderSide(
                                  color: scheme.outline.withValues(alpha: 0.3),
                                ),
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
                          child: SizedBox(
                            height: 48,
                            child: ElevatedButton(
                              onPressed: canSave ? _saveNote : null,
                              style: ElevatedButton.styleFrom(
                                elevation: 0,
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                disabledBackgroundColor: scheme.onSurface
                                    .withValues(alpha: 0.08),
                                disabledForegroundColor: scheme.onSurface
                                    .withValues(alpha: 0.38),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                textStyle: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              child: Text(isEditing ? 'Update' : 'Add'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_isLoading)
            ProgressLockOverlay(
              title: isEditing ? 'Updating note...' : 'Adding note...',
              subtitle: 'Saving to this device',
            ),
        ],
      ),
    );
  }

  Widget _buildCategoryChip(ProductNoteCategory category) {
    final scheme = Theme.of(context).colorScheme;
    final color = _getNoteColor(category);
    final selected = _selectedCategory == category;
    return Material(
      color: selected ? color : color.withValues(alpha: 0.08),
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? color : color.withValues(alpha: 0.3),
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: _isLoading
            ? null
            : () => setState(() => _selectedCategory = category),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _getNoteIcon(category),
                size: 15,
                color: selected ? Colors.white : color,
              ),
              const SizedBox(width: 6),
              Text(
                category.displayName,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w700,
                  color: selected
                      ? Colors.white
                      : Color.lerp(color, scheme.onSurface, 0.25),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2000),
      // Never before an already-saved date, or the picker throws.
      lastDate: _latest(DateTime.now(), _selectedDate),
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }
}

DateTime _latest(DateTime a, DateTime b) => a.isAfter(b) ? a : b;
