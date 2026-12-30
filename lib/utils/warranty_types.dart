import 'package:flutter/material.dart';

/// Built-in warranty type choices offered in every "Warranty Type" picker,
/// before any user-defined custom types.
const List<String> kDefaultWarrantyTypes = [
  'General',
  'Manufacturer',
  'Extended',
  'Motor',
  'Insurance',
  'Service',
  'Accidental Damage',
];

/// A user-defined warranty type: a name plus the icon/color accent picked
/// for it in the "Add New Warranty Type" dialog. Persisted per-account and
/// included in Google Drive backups.
class CustomWarrantyType {
  final String name;
  final String icon;
  final String color;

  const CustomWarrantyType({
    required this.name,
    this.icon = kDefaultWarrantyTypeIconKey,
    this.color = kDefaultWarrantyTypeColorKey,
  });

  Map<String, dynamic> toJson() => {'name': name, 'icon': icon, 'color': color};

  factory CustomWarrantyType.fromJson(Map<String, dynamic> json) {
    return CustomWarrantyType(
      name: (json['name'] as String?)?.trim() ?? '',
      icon: (json['icon'] as String?) ?? kDefaultWarrantyTypeIconKey,
      color: (json['color'] as String?) ?? kDefaultWarrantyTypeColorKey,
    );
  }
}

const String kDefaultWarrantyTypeIconKey = 'label';
const String kDefaultWarrantyTypeColorKey = 'indigo';

/// Icon choices offered in the custom warranty type picker.
const Map<String, IconData> kWarrantyTypeIconChoices = {
  'label': Icons.label_rounded,
  'shield': Icons.shield_rounded,
  'verified': Icons.verified_rounded,
  'bolt': Icons.bolt_rounded,
  'build': Icons.build_rounded,
  'security': Icons.security_rounded,
};

/// Color accent choices offered in the custom warranty type picker.
const Map<String, Color> kWarrantyTypeColorChoices = {
  'indigo': Colors.indigo,
  'emerald': Colors.green,
  'amber': Colors.amber,
  'rose': Colors.pink,
  'purple': Colors.purple,
  'teal': Colors.teal,
};

IconData warrantyTypeIconFor(String key) =>
    kWarrantyTypeIconChoices[key] ??
    kWarrantyTypeIconChoices[kDefaultWarrantyTypeIconKey]!;

Color warrantyTypeColorFor(String key) =>
    kWarrantyTypeColorChoices[key] ??
    kWarrantyTypeColorChoices[kDefaultWarrantyTypeColorKey]!;

/// Sentinel dropdown value representing the "+ Add new type" action item
/// that replaces the old free-text "Other" option. Selecting it should
/// never be treated as an actual warranty type - it just opens a prompt to
/// create and persist a new one.
const String kAddWarrantyTypeValue = '__add_new_warranty_type__';

/// Whether [value] is a real, usable warranty type value (i.e. not the
/// "+ Add new type" action sentinel).
bool isRealWarrantyTypeValue(String? value) =>
    value != null && value.isNotEmpty && value != kAddWarrantyTypeValue;
