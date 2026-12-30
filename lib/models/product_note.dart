/// Product note categories
enum ProductNoteCategory {
  general,
  repair,
  service,
  maintenance,
  warranty,
  issue,
  other;

  String get displayName {
    switch (this) {
      case ProductNoteCategory.general:
        return 'General';
      case ProductNoteCategory.repair:
        return 'Repair';
      case ProductNoteCategory.service:
        return 'Service';
      case ProductNoteCategory.maintenance:
        return 'Maintenance';
      case ProductNoteCategory.warranty:
        return 'Warranty';
      case ProductNoteCategory.issue:
        return 'Issue';
      case ProductNoteCategory.other:
        return 'Other';
    }
  }

  String toJson() => name;

  static ProductNoteCategory fromString(String value) {
    return ProductNoteCategory.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ProductNoteCategory.general,
    );
  }
}

/// Product note model
class ProductNote {
  final String id;
  final String productId;
  final ProductNoteCategory category;
  final String note;
  final DateTime date;
  final DateTime createdAt;

  ProductNote({
    required this.id,
    required this.productId,
    required this.category,
    required this.note,
    required this.date,
    required this.createdAt,
  });

  /// Create ProductNote from JSON map
  factory ProductNote.fromJson(Map<String, dynamic> json) {
    final rawCreatedAt =
        json['createdAt'] as String? ?? DateTime.now().toIso8601String();
    final rawDate = json['date'] as String? ?? rawCreatedAt;
    final rawId = json['id'] as String?;

    return ProductNote(
      // Backward compatibility: use createdAt as fallback id for legacy notes.
      id: (rawId != null && rawId.isNotEmpty) ? rawId : rawCreatedAt,
      productId: json['productId'] ?? '',
      category: ProductNoteCategory.fromString(json['category'] ?? 'general'),
      note: json['note'] ?? '',
      date: DateTime.parse(rawDate),
      createdAt: DateTime.parse(rawCreatedAt),
    );
  }

  /// Convert to JSON
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'productId': productId,
      'category': category.toJson(),
      'note': note,
      'date': date.toIso8601String(),
      'createdAt': createdAt.toIso8601String(),
    };
  }

  /// Create a copy with updated fields
  ProductNote copyWith({
    String? id,
    String? productId,
    ProductNoteCategory? category,
    String? note,
    DateTime? date,
    DateTime? createdAt,
  }) {
    return ProductNote(
      id: id ?? this.id,
      productId: productId ?? this.productId,
      category: category ?? this.category,
      note: note ?? this.note,
      date: date ?? this.date,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
