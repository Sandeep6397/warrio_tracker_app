import 'product_category.dart';
import 'warranty_model.dart';
import 'product_note.dart';
import '../utils/sentinel.dart';
import 'warranty_status.dart';

/// Product with warranty information
class Product {
  final String id;
  final String userId;
  final String name;
  final String? brand;
  final String? description;
  final ProductCategory category;
  final DateTime purchaseDate;
  final String? productImageUrl;
  final List<Warranty> warranties;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? seller;
  final String? model;
  final String? serialNumber;
  final List<ProductNote> notes;

  Product({
    required this.id,
    required this.userId,
    required this.name,
    this.brand,
    this.description,
    required this.category,
    required this.purchaseDate,
    this.productImageUrl,
    this.warranties = const [],
    required this.createdAt,
    required this.updatedAt,
    this.seller,
    this.model,
    this.serialNumber,
    this.notes = const [],
  });

  /// Get the primary (most relevant) warranty
  /// Priority: Active/Expiring > Critical > Expired
  Warranty? get primaryWarranty {
    if (warranties.isEmpty) return null;

    // First, try to find active or expiring warranties
    final activeWarranties = warranties.where((w) => !w.isExpired).toList();
    if (activeWarranties.isNotEmpty) {
      // Sort by days remaining (ascending) to get the most urgent
      activeWarranties.sort(
        (a, b) => a.daysRemaining.compareTo(b.daysRemaining),
      );
      return activeWarranties.first;
    }

    // If all expired, return the most recently expired
    final expiredWarranties = warranties.where((w) => w.isExpired).toList();
    expiredWarranties.sort((a, b) => b.endDate.compareTo(a.endDate));
    return expiredWarranties.first;
  }

  /// Get warranty status based on primary warranty
  WarrantyStatus get warrantyStatus {
    final warranty = primaryWarranty;
    if (warranty == null) return WarrantyStatus.expired;
    return warranty.status;
  }

  /// Get days remaining from primary warranty
  int? get daysRemaining {
    return primaryWarranty?.daysRemaining;
  }

  /// Check if product has any active warranties
  bool get hasActiveWarranty {
    return warranties.any((w) => !w.isExpired);
  }

  /// Check if product has expiring warranties (within 90 days)
  bool get hasExpiringWarranty {
    return warranties.any((w) => w.isExpiringSoon);
  }

  /// Check if product has critical warranties (within 30 days)
  bool get hasCriticalWarranty {
    return warranties.any((w) => w.isCritical);
  }

  /// Count of active warranties
  int get activeWarrantyCount {
    return warranties.where((w) => !w.isExpired).length;
  }

  /// Create Product from JSON map
  factory Product.fromJson(Map<String, dynamic> json) {
    return Product(
      id: json['id'] ?? '',
      userId: json['userId'] ?? '',
      name: json['name'] ?? '',
      brand: json['brand'],
      description: json['description'],
      category: ProductCategory.fromString(json['category'] ?? 'other'),
      purchaseDate: _parseDate(json['purchaseDate']),
      productImageUrl: json['productImageUrl'],
      warranties:
          (json['warranties'] as List<dynamic>?)
              ?.map((w) => Warranty.fromJson(w as Map<String, dynamic>))
              .toList() ??
          [],
      createdAt: _parseDate(json['createdAt']),
      updatedAt: _parseDate(json['updatedAt']),
      seller: json['seller'],
      model: json['model'],
      serialNumber: json['serialNumber'],
      notes:
          (json['notes'] as List<dynamic>?)
              ?.map((n) => ProductNote.fromJson(n as Map<String, dynamic>))
              .toList() ??
          [],
    );
  }

  /// Parse date from an ISO string or DateTime
  static DateTime _parseDate(dynamic value) {
    if (value is String) {
      return DateTime.parse(value);
    } else if (value is DateTime) {
      return value;
    }
    throw ArgumentError('Invalid date format: $value');
  }

  /// Convert to JSON (dates stored as ISO strings)
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'userId': userId,
      'name': name,
      'brand': brand,
      'description': description,
      'category': category.toJson(),
      'purchaseDate': purchaseDate.toIso8601String(),
      'productImageUrl': productImageUrl,
      'warranties': warranties.map((w) => w.toJson()).toList(),
      'notes': notes.map((n) => n.toJson()).toList(),
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
      'seller': seller,
      'model': model,
      'serialNumber': serialNumber,
    };
  }

  /// Create a copy with updated fields
  Product copyWith({
    String? id,
    String? userId,
    String? name,
    Object? brand = unset,
    Object? description = unset,
    ProductCategory? category,
    DateTime? purchaseDate,
    Object? productImageUrl = unset,
    List<Warranty>? warranties,
    DateTime? createdAt,
    DateTime? updatedAt,
    Object? seller = unset,
    Object? model = unset,
    Object? serialNumber = unset,
    List<ProductNote>? notes,
  }) {
    return Product(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      name: name ?? this.name,
      brand: brand is Unset ? this.brand : brand as String?,
      description: description is Unset
          ? this.description
          : description as String?,
      category: category ?? this.category,
      purchaseDate: purchaseDate ?? this.purchaseDate,
      productImageUrl: productImageUrl is Unset
          ? this.productImageUrl
          : productImageUrl as String?,
      warranties: warranties ?? this.warranties,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      seller: seller is Unset ? this.seller : seller as String?,
      model: model is Unset ? this.model : model as String?,
      serialNumber: serialNumber is Unset
          ? this.serialNumber
          : serialNumber as String?,
      notes: notes ?? this.notes,
    );
  }
}
