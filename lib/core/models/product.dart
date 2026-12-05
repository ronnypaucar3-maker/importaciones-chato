import 'package:cloud_firestore/cloud_firestore.dart';

class Product {
  const Product({
    required this.id,
    required this.sku,
    required this.name,
    required this.description,
    required this.category,
    required this.price,
    required this.stock,
    required this.minStock,
    required this.lotTrackedStock,
    required this.maxStock,
    required this.active,
    this.imageUrl,
    this.imageBase64,
  });

  final String id;
  final String sku;
  final String name;
  final String description;
  final String category;
  final double price;
  final int stock;
  final int minStock;
  final int? lotTrackedStock;
  final int? maxStock;
  final bool active;
  final String? imageUrl;
  final String? imageBase64;

  factory Product.fromSnapshot(
    QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    return Product.fromData(id: snapshot.id, data: snapshot.data());
  }

  factory Product.fromData({
    required String id,
    required Map<String, dynamic> data,
  }) {
    final stock = _requiredCounter(data, id, 'stock');
    final lotTrackedStock = _optionalCounter(data, id, 'lotTrackedStock');
    final minStock = _requiredCounter(data, id, 'minStock');
    final maxStock = _optionalCounter(data, id, 'maxStock');
    if (lotTrackedStock != null && lotTrackedStock > stock) {
      throw ProductIntegrityException(
        productId: id,
        field: 'lotTrackedStock',
        message:
            'El producto $id tiene stock por lote superior al stock '
            'agregado; requiere conciliación física.',
      );
    }
    if (maxStock != null && maxStock > 0 && maxStock < minStock) {
      throw ProductIntegrityException(
        productId: id,
        field: 'maxStock',
        message: 'El producto $id tiene límites de stock inconsistentes.',
      );
    }
    return Product(
      id: id,
      sku: data['sku'] as String? ?? '',
      name: data['name'] as String? ?? '',
      description: data['description'] as String? ?? '',
      category: data['category'] as String? ?? 'Sin categoría',
      price: _asDouble(data['price']),
      stock: stock,
      minStock: minStock,
      lotTrackedStock: lotTrackedStock,
      maxStock: maxStock,
      active: data['active'] == true,
      imageUrl: data['imageUrl'] as String?,
      imageBase64: data['imageBase64'] as String?,
    );
  }

  static double _asDouble(Object? value) => value is num ? value.toDouble() : 0;

  static int _requiredCounter(
    Map<String, dynamic> data,
    String documentId,
    String field,
  ) {
    final value = data[field];
    if (value is! int || value < 0) {
      throw ProductIntegrityException(
        productId: documentId,
        field: field,
        message:
            'El producto $documentId tiene el contador "$field" ausente '
            'o inválido; revisa el dato almacenado antes de modificar stock.',
      );
    }
    return value;
  }

  static int? _optionalCounter(
    Map<String, dynamic> data,
    String documentId,
    String field,
  ) {
    if (!data.containsKey(field)) return null;
    return _requiredCounter(data, documentId, field);
  }

  bool get isLowStock => stock <= minStock;

  bool get isOverMaxStock {
    final maximum = maxStock;
    return maximum != null && maximum > 0 && stock > maximum;
  }

  bool get hasConsistentLotTracking {
    final tracked = lotTrackedStock;
    return tracked != null && stock >= 0 && tracked >= 0 && tracked <= stock;
  }

  bool get hasLegacyLotTracking => lotTrackedStock == null;

  bool get canAttemptUnassignedMovement =>
      hasLegacyLotTracking || hasConsistentLotTracking;

  int? get unassignedStock {
    final tracked = lotTrackedStock;
    if (tracked == null || !hasConsistentLotTracking) return null;
    return stock - tracked;
  }
}

class ProductIntegrityException extends StateError {
  ProductIntegrityException({
    required this.productId,
    required this.field,
    required String message,
  }) : super(message);

  final String productId;
  final String field;
}

class ProductCatalogIssue {
  const ProductCatalogIssue({
    required this.productId,
    required this.field,
    required this.message,
    this.name,
    this.sku,
    this.category,
    this.stock,
    this.active,
  });

  final String productId;
  final String field;
  final String message;
  final String? name;
  final String? sku;
  final String? category;
  final int? stock;
  final bool? active;
}

class ProductCatalog {
  const ProductCatalog({required this.products, required this.issues});

  final List<Product> products;
  final List<ProductCatalogIssue> issues;

  List<Product> get legacyLotTrackingProducts => products
      .where((product) => product.lotTrackedStock == null)
      .toList(growable: false);

  factory ProductCatalog.fromEntries(
    Iterable<MapEntry<String, Map<String, dynamic>>> entries,
  ) {
    final products = <Product>[];
    final issues = <ProductCatalogIssue>[];
    for (final entry in entries) {
      try {
        products.add(Product.fromData(id: entry.key, data: entry.value));
      } on ProductIntegrityException catch (error) {
        issues.add(
          ProductCatalogIssue(
            productId: error.productId,
            field: error.field,
            message: error.message.toString(),
            name: _optionalString(entry.value['name']),
            sku: _optionalString(entry.value['sku']),
            category: _optionalString(entry.value['category']),
            stock: _optionalCounter(entry.value['stock']),
            active: entry.value['active'] is bool
                ? entry.value['active'] as bool
                : null,
          ),
        );
      }
    }
    return ProductCatalog(products: products, issues: issues);
  }

  String get warningMessage {
    return 'Se omitieron ${issues.length} productos con datos de stock '
        'incompletos o inconsistentes; revisa esos datos antes de operar. No se '
        'asignaron valores ni se modificaron existencias.';
  }

  static String? _optionalString(Object? value) =>
      value is String ? value : null;

  static int? _optionalCounter(Object? value) =>
      value is int && value >= 0 ? value : null;
}
