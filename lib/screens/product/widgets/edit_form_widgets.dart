import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../utils/app_colors.dart';
import '../../../widgets/common/progress_lock_overlay.dart';
import 'product_detail_widgets.dart';

final DateFormat _editDateFmt = DateFormat('MMM d, y');

/// Full-screen edit form: "Cancel | title | Save" top bar, scrollable card
/// body and a sticky "Save Changes" button.
class EditFormScaffold extends StatelessWidget {
  final String title;
  final bool hasChanges;
  final bool isLoading;
  final String loadingText;
  final VoidCallback onSave;
  final List<Widget> children;

  const EditFormScaffold({
    super.key,
    required this.title,
    required this.hasChanges,
    required this.isLoading,
    required this.loadingText,
    required this.onSave,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final canSave = hasChanges && !isLoading;

    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    border: Border(
                      bottom: BorderSide(
                        color: scheme.outline.withValues(alpha: 0.14),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Material(
                        color: scheme.onSurface.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: isLoading
                              ? null
                              : () => Navigator.pop(context),
                          child: SizedBox(
                            width: 40,
                            height: 40,
                            child: Icon(
                              Icons.arrow_back_ios_new_rounded,
                              size: 18,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              title,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: scheme.onSurface,
                              ),
                            ),
                            if (hasChanges) ...[
                              const SizedBox(height: 2),
                              const _UnsavedPill(),
                            ],
                          ],
                        ),
                      ),
                      SizedBox(
                        height: 38,
                        child: TextButton(
                          onPressed: canSave ? onSave : null,
                          style: TextButton.styleFrom(
                            backgroundColor: canSave
                                ? AppColors.success
                                : scheme.onSurface.withValues(alpha: 0.06),
                            foregroundColor: Colors.white,
                            disabledForegroundColor: scheme.onSurface
                                .withValues(alpha: 0.35),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          child: const Text('Save'),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      for (var i = 0; i < children.length; i++) ...[
                        if (i > 0) const SizedBox(height: 16),
                        children[i],
                      ],
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).cardColor,
                    border: Border(
                      top: BorderSide(
                        color: scheme.outline.withValues(alpha: 0.14),
                      ),
                    ),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: canSave ? onSave : null,
                      icon: isLoading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_rounded, size: 18),
                      label: Text(
                        isLoading ? 'Saving changes...' : 'Save Changes',
                      ),
                      style: ElevatedButton.styleFrom(
                        elevation: 0,
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: scheme.onSurface.withValues(
                          alpha: 0.08,
                        ),
                        disabledForegroundColor: scheme.onSurface.withValues(
                          alpha: 0.35,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (isLoading)
            ProgressLockOverlay(
              title: loadingText,
              subtitle: 'Saving to this device',
            ),
        ],
      ),
    );
  }
}

class _UnsavedPill extends StatelessWidget {
  const _UnsavedPill();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: const BoxDecoration(
              color: AppColors.warning,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            'Unsaved changes',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: AppColors.warning.withValues(alpha: 0.95),
            ),
          ),
        ],
      ),
    );
  }
}

/// Rounded card with an uppercase section title.
class EditSectionCard extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final List<Widget> children;

  const EditSectionCard({
    super.key,
    required this.title,
    this.trailing,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: detailCardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title.toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
                  ),
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          for (final child in children) ...[const SizedBox(height: 14), child],
        ],
      ),
    );
  }
}

/// Small field label with an optional red asterisk.
class EditFieldLabel extends StatelessWidget {
  final String text;
  final bool required;
  final bool optional;
  final Widget? trailing;

  const EditFieldLabel(
    this.text, {
    super.key,
    this.required = false,
    this.optional = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final label = Text.rich(
      TextSpan(
        text: text,
        children: [
          if (required)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: AppColors.error),
            ),
          if (optional)
            TextSpan(
              text: ' (Optional)',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ),
        ],
      ),
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: scheme.onSurface.withValues(alpha: 0.8),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: trailing == null
          ? label
          : Row(
              children: [
                Expanded(child: label),
                trailing!,
              ],
            ),
    );
  }
}

InputDecoration editInputDecoration(BuildContext context, {String? hint}) {
  final scheme = Theme.of(context).colorScheme;
  OutlineInputBorder border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(
      fontSize: 13,
      color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
    ),
    isDense: true,
    filled: true,
    fillColor: scheme.onSurface.withValues(alpha: 0.035),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
    border: border(scheme.outline.withValues(alpha: 0.25)),
    enabledBorder: border(scheme.outline.withValues(alpha: 0.25)),
    focusedBorder: border(AppColors.success, 1.5),
    errorBorder: border(AppColors.error),
    focusedErrorBorder: border(AppColors.error, 1.5),
  );
}

/// Labelled text field in the edit-form style.
class EditTextField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final bool required;
  final bool optional;
  final String? hint;
  final int maxLines;
  final bool enabled;
  final bool monospace;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final FormFieldValidator<String>? validator;

  const EditTextField({
    super.key,
    required this.label,
    required this.controller,
    this.required = false,
    this.optional = false,
    this.hint,
    this.maxLines = 1,
    this.enabled = true,
    this.monospace = false,
    this.keyboardType,
    this.onChanged,
    this.validator,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EditFieldLabel(label, required: required, optional: optional),
        TextFormField(
          controller: controller,
          enabled: enabled,
          maxLines: maxLines,
          keyboardType: keyboardType,
          onChanged: onChanged,
          validator: validator,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            fontFamily: monospace ? 'monospace' : null,
          ),
          decoration: editInputDecoration(context, hint: hint),
        ),
      ],
    );
  }
}

/// Labelled, tappable date box. Read-only when [onTap] is null.
class EditDateField extends StatelessWidget {
  final String label;
  final DateTime? date;
  final VoidCallback? onTap;
  final bool required;
  final String placeholder;
  final Widget? labelTrailing;

  const EditDateField({
    super.key,
    required this.label,
    required this.date,
    this.onTap,
    this.required = false,
    this.placeholder = '',
    this.labelTrailing,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final readOnly = onTap == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EditFieldLabel(label, required: required, trailing: labelTrailing),
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: InputDecorator(
            decoration: editInputDecoration(context).copyWith(
              fillColor: readOnly
                  ? scheme.onSurface.withValues(alpha: 0.07)
                  : null,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    date == null ? placeholder : _editDateFmt.format(date!),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: date == null ? scheme.onSurfaceVariant : null,
                    ),
                  ),
                ),
                Icon(
                  readOnly
                      ? Icons.lock_outline_rounded
                      : Icons.calendar_today_rounded,
                  size: 15,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Grid of selectable pills (category / warranty type).
class EditChoiceGrid<T> extends StatelessWidget {
  final List<T> options;
  final T? selected;
  final String Function(T) labelOf;
  final IconData Function(T) iconOf;
  final ValueChanged<T>? onSelected;
  final int columns;
  final Color accent;

  const EditChoiceGrid({
    super.key,
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.iconOf,
    required this.onSelected,
    this.columns = 2,
    this.accent = AppColors.success,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, c) {
        const gap = 8.0;
        final w = (c.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final option in options)
              SizedBox(
                width: w,
                height: 42,
                child: _choice(context, scheme, option, option == selected),
              ),
          ],
        );
      },
    );
  }

  Widget _choice(
    BuildContext context,
    ColorScheme scheme,
    T option,
    bool active,
  ) {
    return Material(
      color: active
          ? accent.withValues(alpha: 0.12)
          : scheme.onSurface.withValues(alpha: 0.03),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: active ? accent : scheme.outline.withValues(alpha: 0.22),
          width: active ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onSelected == null ? null : () => onSelected!(option),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            mainAxisAlignment: columns > 2
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
            children: [
              Icon(
                iconOf(option),
                size: 15,
                color: active ? accent : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  labelOf(option),
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                    color: active ? scheme.onSurface : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Two-option segmented toggle (e.g. Months / Years).
class EditSegmentedToggle<T> extends StatelessWidget {
  final List<T> options;
  final T selected;
  final String Function(T) labelOf;
  final ValueChanged<T>? onChanged;

  const EditSegmentedToggle({
    super.key,
    required this.options,
    required this.selected,
    required this.labelOf,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final option in options)
            Expanded(
              child: GestureDetector(
                onTap: onChanged == null ? null : () => onChanged!(option),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: option == selected
                        ? Theme.of(context).cardColor
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: option == selected
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 3,
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    labelOf(option),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: option == selected
                          ? FontWeight.w700
                          : FontWeight.w600,
                      color: option == selected
                          ? scheme.onSurface
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Attachment row: thumbnail, title/subtitle and small square actions.
class EditFileSlot extends StatelessWidget {
  final Widget thumbnail;
  final String title;
  final String subtitle;
  final List<Widget> actions;

  const EditFileSlot({
    super.key,
    required this.thumbnail,
    required this.title,
    required this.subtitle,
    required this.actions,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.035),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.18)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(width: 56, height: 56, child: thumbnail),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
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
          for (final a in actions) ...[const SizedBox(width: 6), a],
        ],
      ),
    );
  }
}

class EditSlotButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool destructive;

  const EditSlotButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.destructive = false,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Theme.of(context).cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: scheme.outline.withValues(alpha: 0.25)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onPressed,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(
              icon,
              size: 17,
              color: destructive ? AppColors.error : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// Placeholder thumbnail (icon on a tinted background).
class EditThumbIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String? caption;

  const EditThumbIcon({
    super.key,
    required this.icon,
    required this.color,
    this.caption,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: color.withValues(alpha: 0.12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 24, color: color),
          if (caption != null)
            Text(
              caption!,
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
        ],
      ),
    );
  }
}

/// Live "Active • N days left / Ends ..." preview of the chosen dates.
class CoveragePreviewStrip extends StatelessWidget {
  final DateTime start;
  final DateTime end;

  const CoveragePreviewStrip({
    super.key,
    required this.start,
    required this.end,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final endDay = DateTime(end.year, end.month, end.day);
    final daysLeft = endDay.difference(today).inDays;
    final total = end.difference(start).inSeconds;
    final elapsed = now.difference(start).inSeconds;
    final fraction = total <= 0 ? 1.0 : (elapsed / total).clamp(0.0, 1.0);

    final Color color;
    final String status;
    if (daysLeft < 0) {
      color = AppColors.error;
      status = 'Expired \u2022 ${-daysLeft} days ago';
    } else if (daysLeft <= 30) {
      color = AppColors.warning;
      status =
          'Expiring \u2022 $daysLeft ${daysLeft == 1 ? 'day' : 'days'} left';
    } else {
      color = AppColors.success;
      status = 'Active \u2022 $daysLeft days left';
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  status,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              Text(
                'Ends ${_editDateFmt.format(end)}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 7,
              color: color,
              backgroundColor: Theme.of(
                context,
              ).cardColor.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

/// Small rounded tag used next to field labels (e.g. "Auto", "Other").
class EditTag extends StatelessWidget {
  final String text;
  final IconData? icon;
  final Color? color;

  const EditTag(this.text, {super.key, this.icon, this.color});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = color ?? scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color == null
            ? scheme.onSurface.withValues(alpha: 0.06)
            : color!.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: fg),
            const SizedBox(width: 3),
          ],
          Text(
            text,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
