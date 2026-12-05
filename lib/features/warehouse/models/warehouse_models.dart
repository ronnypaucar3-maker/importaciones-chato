import 'package:cloud_firestore/cloud_firestore.dart';

class WarehouseOrder {
  const WarehouseOrder({
    required this.id,
    required this.orderNumber,
    required this.productId,
    required this.productName,
    required this.sku,
    required this.quantity,
    required this.receivedQuantity,
    required this.supplier,
    this.supplierId = '',
    required this.reference,
    required this.status,
    required this.createdByName,
    required this.createdAt,
    this.costSeparated = false,
    this.quotedUnitCost,
    this.expectedDeliveryAt,
  });

  final String id;
  final String orderNumber;
  final String productId;
  final String productName;
  final String sku;
  final int quantity;
  final int receivedQuantity;
  final String supplier;
  final String supplierId;
  final String reference;
  final String status;
  final String createdByName;
  final DateTime createdAt;
  final bool costSeparated;
  final double? quotedUnitCost;
  final DateTime? expectedDeliveryAt;

  int get remainingQuantity => quantity - receivedQuantity;

  WarehouseOrder copyWith({
    bool? costSeparated,
    double? quotedUnitCost,
    DateTime? expectedDeliveryAt,
  }) {
    return WarehouseOrder(
      id: id,
      orderNumber: orderNumber,
      productId: productId,
      productName: productName,
      sku: sku,
      quantity: quantity,
      receivedQuantity: receivedQuantity,
      supplier: supplier,
      supplierId: supplierId,
      reference: reference,
      status: status,
      createdByName: createdByName,
      createdAt: createdAt,
      costSeparated: costSeparated ?? this.costSeparated,
      quotedUnitCost: quotedUnitCost ?? this.quotedUnitCost,
      expectedDeliveryAt: expectedDeliveryAt ?? this.expectedDeliveryAt,
    );
  }

  factory WarehouseOrder.fromSnapshot(
    QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data();
    final quantity = _requiredBalanceQuantity(data, snapshot.id, 'quantity');
    final receivedQuantity = _requiredBalanceQuantity(
      data,
      snapshot.id,
      'receivedQuantity',
    );
    if (receivedQuantity > quantity) {
      throw StateError(
        'La orden ${snapshot.id} tiene una recepción superior a la cantidad '
        'solicitada.',
      );
    }
    return WarehouseOrder(
      id: snapshot.id,
      orderNumber: data['orderNumber'] as String? ?? snapshot.id,
      productId: data['productId'] as String? ?? '',
      productName: data['productName'] as String? ?? 'Producto',
      sku: data['sku'] as String? ?? '',
      quantity: quantity,
      receivedQuantity: receivedQuantity,
      supplier: data['supplier'] as String? ?? '',
      supplierId: data['supplierId'] as String? ?? '',
      reference: data['reference'] as String? ?? '',
      status: data['status'] as String? ?? 'pending',
      createdByName: data['createdByName'] as String? ?? 'Gerencia',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime(1970),
      costSeparated: data['costSeparated'] == true,
      quotedUnitCost: (data['quotedUnitCost'] as num?)?.toDouble(),
      expectedDeliveryAt: (data['expectedDeliveryAt'] as Timestamp?)?.toDate(),
    );
  }
}

class SupplierProfile {
  const SupplierProfile({required this.id, required this.name});

  final String id;
  final String name;

  factory SupplierProfile.fromSnapshot(
    QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data();
    return SupplierProfile(
      id: snapshot.id,
      name: data['name'] as String? ?? '',
    );
  }
}

class WarehouseLocation {
  const WarehouseLocation({
    required this.code,
    required this.name,
    required this.active,
    this.zoneType = 'warehouse',
  });

  final String code;
  final String name;
  final bool active;
  final String zoneType;

  factory WarehouseLocation.fromSnapshot(
    QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data();
    return WarehouseLocation(
      code: data['code'] as String? ?? snapshot.id,
      name: data['name'] as String? ?? '',
      active: data['active'] == true,
      zoneType: data['zoneType'] as String? ?? 'warehouse',
    );
  }

  String get label => '$code · $name';
}

class WarehouseStock {
  const WarehouseStock({
    required this.locationId,
    required this.locationCode,
    required this.locationName,
    required this.productId,
    required this.productName,
    required this.sku,
    required this.quantity,
    required this.trackedQuantity,
  });

  final String locationId;
  final String locationCode;
  final String locationName;
  final String productId;
  final String productName;
  final String sku;
  final int quantity;
  final int trackedQuantity;

  bool get hasConsistentTracking =>
      quantity >= 0 && trackedQuantity >= 0 && trackedQuantity <= quantity;

  int get unassignedQuantity => quantity - trackedQuantity;

  factory WarehouseStock.fromSnapshot(
    QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    return WarehouseStock.fromData(id: snapshot.id, data: snapshot.data());
  }

  factory WarehouseStock.fromData({
    required String id,
    required Map<String, dynamic> data,
  }) {
    final locationId = _requiredBalanceString(data, id, 'locationId');
    final productId = _requiredBalanceString(data, id, 'productId');
    if (id != '${locationId}_$productId') {
      throw StateError(
        'La existencia de ubicación $id no coincide con su producto y '
        'ubicación; requiere conciliación.',
      );
    }
    final quantity = _requiredBalanceQuantity(data, id, 'quantity');
    final trackedQuantity = _requiredBalanceQuantity(
      data,
      id,
      'trackedQuantity',
    );
    if (trackedQuantity > quantity) {
      throw StateError(
        'La existencia de ubicación $id es menor que su saldo conciliado; '
        'requiere conciliación física.',
      );
    }
    return WarehouseStock(
      locationId: locationId,
      locationCode: _requiredBalanceString(data, id, 'locationCode'),
      locationName: _requiredBalanceString(data, id, 'locationName'),
      productId: productId,
      productName: _requiredBalanceString(data, id, 'productName'),
      sku: _requiredBalanceString(data, id, 'sku'),
      quantity: quantity,
      trackedQuantity: trackedQuantity,
    );
  }
}

class WarehouseTransfer {
  const WarehouseTransfer({
    required this.id,
    required this.productName,
    required this.sku,
    this.lotCode = '',
    required this.quantity,
    required this.fromLocationCode,
    required this.toLocationCode,
    required this.actorName,
    required this.actorRole,
    required this.createdAt,
  });

  final String id;
  final String productName;
  final String sku;
  final String lotCode;
  final int quantity;
  final String fromLocationCode;
  final String toLocationCode;
  final String actorName;
  final String actorRole;
  final DateTime createdAt;

  factory WarehouseTransfer.fromSnapshot(
    QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data();
    return WarehouseTransfer(
      id: snapshot.id,
      productName: data['productName'] as String? ?? 'Producto',
      sku: data['sku'] as String? ?? '',
      lotCode: data['lotCode'] as String? ?? '',
      quantity: (data['quantity'] as num?)?.toInt() ?? 0,
      fromLocationCode: data['fromLocationCode'] as String? ?? '',
      toLocationCode: data['toLocationCode'] as String? ?? '',
      actorName: data['actorName'] as String? ?? '',
      actorRole: data['actorRole'] as String? ?? 'Sin dato',
      createdAt: (data['createdAt'] as Timestamp?)?.toDate() ?? DateTime(1970),
    );
  }
}

class WarehouseLotBalance {
  const WarehouseLotBalance({
    required this.id,
    this.receiptId,
    this.reconciliationId,
    this.reconciliationLineIndex,
    String? sourceId,
    this.sourceType = 'receipt',
    required this.productId,
    required this.productName,
    required this.sku,
    required this.lotCode,
    this.expirationDate,
    required this.locationId,
    required this.locationCode,
    required this.locationName,
    required this.remainingQuantity,
  }) : sourceId = sourceId ?? receiptId ?? '';

  final String id;
  final String? receiptId;
  final String? reconciliationId;
  final int? reconciliationLineIndex;
  final String sourceId;
  final String sourceType;
  final String productId;
  final String productName;
  final String sku;
  final String lotCode;
  final DateTime? expirationDate;
  final String locationId;
  final String locationCode;
  final String locationName;
  final int remainingQuantity;

  factory WarehouseLotBalance.fromReceipt({
    required String receiptId,
    required String productId,
    required String productName,
    required String sku,
    required String lotCode,
    required DateTime expirationDate,
    required String locationId,
    required String locationCode,
    required String locationName,
    required int receivedQuantity,
  }) {
    if (receivedQuantity <= 0) {
      throw ArgumentError.value(receivedQuantity, 'receivedQuantity');
    }
    return WarehouseLotBalance(
      id: '${receiptId}__$locationId',
      receiptId: receiptId,
      sourceId: receiptId,
      sourceType: 'receipt',
      productId: productId,
      productName: productName,
      sku: sku,
      lotCode: lotCode,
      expirationDate: expirationDate,
      locationId: locationId,
      locationCode: locationCode,
      locationName: locationName,
      remainingQuantity: receivedQuantity,
    );
  }

  factory WarehouseLotBalance.fromSnapshot(
    QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    return WarehouseLotBalance.fromData(id: snapshot.id, data: snapshot.data());
  }

  factory WarehouseLotBalance.fromData({
    required String id,
    required Map<String, dynamic> data,
  }) {
    final receiptId = data['receiptId'] as String?;
    final reconciliationId = data['reconciliationId'] as String?;
    final lineIndex = data['lineIndex'];
    if (lineIndex != null && (lineIndex is! int || lineIndex < 0)) {
      throw StateError('El balance de lote $id tiene un índice inválido.');
    }
    final locationId = _requiredBalanceString(data, id, 'locationId');
    final sourceId = data['sourceId'] as String? ??
        (receiptId ??
            (reconciliationId != null && lineIndex is int
                ? '${reconciliationId}_$lineIndex'
                : null));
    if (sourceId == null ||
        (receiptId == null && (reconciliationId == null || lineIndex is! int)) ||
        (receiptId != null && reconciliationId != null) ||
        (receiptId != null && sourceId != receiptId) ||
        (reconciliationId != null &&
            sourceId != '${reconciliationId}_$lineIndex') ||
        id != '${sourceId}__$locationId') {
      throw StateError(
        'El balance de lote $id no coincide con su origen y ubicación; '
        'requiere conciliación.',
      );
    }
    final expirationDate = data['expirationDate'];
    if (expirationDate != null && expirationDate is! Timestamp) {
      throw StateError(
        'El balance de lote $id tiene una fecha de vencimiento inválida; '
        'requiere conciliación.',
      );
    }
    if (expirationDate == null && receiptId != null) {
      throw StateError(
        'El balance de lote $id tiene una fecha de vencimiento inválida; '
        'requiere conciliación.',
      );
    }
    final sourceType = data['sourceType'] as String? ??
        (receiptId == null ? 'reconciliation' : 'receipt');
    if ((receiptId != null && sourceType != 'receipt') ||
        (receiptId == null && sourceType != 'reconciliation')) {
      throw StateError('El balance de lote $id tiene un origen inválido.');
    }
    return WarehouseLotBalance(
      id: id,
      receiptId: receiptId,
      reconciliationId: reconciliationId,
      reconciliationLineIndex: lineIndex as int?,
      sourceId: sourceId,
      sourceType: sourceType,
      productId: _requiredBalanceString(data, id, 'productId'),
      productName: _requiredBalanceString(data, id, 'productName'),
      sku: _requiredBalanceString(data, id, 'sku'),
      lotCode: _requiredBalanceString(data, id, 'lotCode'),
      expirationDate: (expirationDate as Timestamp?)?.toDate(),
      locationId: locationId,
      locationCode: _requiredBalanceString(data, id, 'locationCode'),
      locationName: _requiredBalanceString(data, id, 'locationName'),
      remainingQuantity: _requiredBalanceQuantity(
        data,
        id,
        'remainingQuantity',
      ),
    );
  }

  Map<String, dynamic> toFirestore({
    required String updatedBy,
    required Object updatedAt,
    String? lastReceiptId,
    String? lastTransferId,
  }) {
    final data = <String, dynamic>{
      if (receiptId != null) 'receiptId': receiptId,
      'sourceType': sourceType,
      'sourceId': sourceId,
      if (reconciliationId != null) 'reconciliationId': reconciliationId,
      if (reconciliationLineIndex != null)
        'lineIndex': reconciliationLineIndex,
      'productId': productId,
      'productName': productName,
      'sku': sku,
      'lotCode': lotCode,
      'expirationDate': expirationDate == null
          ? null
          : Timestamp.fromDate(expirationDate!),
      'locationId': locationId,
      'locationCode': locationCode,
      'locationName': locationName,
      'remainingQuantity': remainingQuantity,
      'updatedBy': updatedBy,
      'updatedAt': updatedAt,
    };
    if (lastReceiptId != null) data['lastReceiptId'] = lastReceiptId;
    if (lastTransferId != null) data['lastTransferId'] = lastTransferId;
    return data;
  }
}

class WarehouseLotBalanceIssue {
  const WarehouseLotBalanceIssue({
    required this.documentId,
    required this.message,
    this.productId,
  });

  final String documentId;
  final String message;
  final String? productId;
}

class WarehouseLotBalanceScan {
  const WarehouseLotBalanceScan({
    required this.balances,
    required this.issues,
  });

  final List<WarehouseLotBalance> balances;
  final List<WarehouseLotBalanceIssue> issues;
}

String _requiredBalanceString(
  Map<String, dynamic> data,
  String documentId,
  String field,
) {
  final value = data[field];
  if (value is! String || value.trim().isEmpty) {
    throw StateError(
      'El registro $documentId tiene el campo "$field" inválido; '
      'requiere conciliación.',
    );
  }
  return value;
}

int _requiredBalanceQuantity(
  Map<String, dynamic> data,
  String documentId,
  String field,
) {
  final value = data[field];
  if (value is! int || value < 0) {
    throw StateError(
      'El registro $documentId tiene la cantidad "$field" inválida; '
      'requiere conciliación.',
    );
  }
  return value;
}

class WarehouseReceipt {
  const WarehouseReceipt({
    required this.id,
    required this.deliveryDocument,
    required this.orderNumber,
    required this.productName,
    required this.quantity,
    required this.lotCode,
    required this.expirationDate,
    required this.locationCode,
    required this.locationName,
    required this.actorName,
    required this.receivedAt,
  });

  final String id;
  final String deliveryDocument;
  final String orderNumber;
  final String productName;
  final int quantity;
  final String lotCode;
  final DateTime expirationDate;
  final String locationCode;
  final String locationName;
  final String actorName;
  final DateTime receivedAt;

  factory WarehouseReceipt.fromSnapshot(
    QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    return WarehouseReceipt.fromData(id: snapshot.id, data: snapshot.data());
  }

  factory WarehouseReceipt.fromData({
    required String id,
    required Map<String, dynamic> data,
  }) {
    return WarehouseReceipt(
      id: id,
      deliveryDocument: data['deliveryDocument'] as String? ?? id,
      orderNumber: data['orderNumber'] as String? ?? '',
      productName: data['productName'] as String? ?? 'Producto',
      quantity: (data['quantity'] as num?)?.toInt() ?? 0,
      lotCode: data['lotCode'] as String? ?? '',
      expirationDate:
          (data['expirationDate'] as Timestamp?)?.toDate() ?? DateTime(1970),
      locationCode: data['locationCode'] as String? ?? '',
      locationName: data['locationName'] as String? ?? '',
      actorName: data['actorName'] as String? ?? '',
      receivedAt:
          (data['receivedAt'] as Timestamp?)?.toDate() ?? DateTime(1970),
    );
  }
}

class WarehouseReceiptResult {
  const WarehouseReceiptResult({
    required this.deliveryDocument,
    required this.beforeStock,
    required this.afterStock,
    required this.receivedQuantity,
  });

  final String deliveryDocument;
  final int beforeStock;
  final int afterStock;
  final int receivedQuantity;
}
