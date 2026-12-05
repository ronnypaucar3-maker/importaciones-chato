import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/models/user_roles.dart';

void requireLotReconciliationAdministrator(String actorRole) {
  if (UserRoles.canonicalize(actorRole) != UserRoles.administrator) {
    throw StateError('Solo Administrador puede aprobar o rechazar.');
  }
}

class LotReconciliationLine {
  const LotReconciliationLine({
    required this.lotCode,
    required this.quantity,
    required this.locationId,
    required this.locationCode,
    required this.locationName,
    this.expirationDate,
  });

  final String lotCode;
  final int quantity;
  final DateTime? expirationDate;
  final String locationId;
  final String locationCode;
  final String locationName;

  Map<String, Object?> toFirestore() => {
    'lotCode': lotCode,
    'quantity': quantity,
    'expirationDate': expirationDate == null
        ? null
        : Timestamp.fromDate(expirationDate!),
    'locationId': locationId,
    'locationCode': locationCode,
    'locationName': locationName,
  };

  factory LotReconciliationLine.fromData(Map<String, dynamic> data) {
    final expiration = data['expirationDate'];
    if (expiration != null && expiration is! Timestamp) {
      throw StateError('Una línea de conciliación tiene vencimiento inválido.');
    }
    final quantity = data['quantity'];
    if (quantity is! int || quantity <= 0) {
      throw StateError('Una línea de conciliación tiene cantidad inválida.');
    }
    return LotReconciliationLine(
      lotCode: _requiredString(data, 'lotCode'),
      quantity: quantity,
      expirationDate: (expiration as Timestamp?)?.toDate(),
      locationId: _requiredString(data, 'locationId'),
      locationCode: _requiredString(data, 'locationCode'),
      locationName: _requiredString(data, 'locationName'),
    );
  }
}

class LotReconciliationDraft {
  const LotReconciliationDraft({
    required this.totalQuantity,
    required this.locationTotals,
  });

  static const maxLines = 100;
  static const maxLocations = 8;

  final int totalQuantity;
  final Map<String, int> locationTotals;

  factory LotReconciliationDraft.validate({
    required int productStock,
    required Iterable<LotReconciliationLine> lines,
  }) {
    final items = lines.toList(growable: false);
    if (productStock <= 0) {
      throw StateError('El producto no tiene stock que conciliar.');
    }
    if (items.isEmpty || items.length > maxLines) {
      throw StateError(
        'Registra entre 1 y $maxLines lotes comprobados físicamente.',
      );
    }

    var total = 0;
    final locationTotals = <String, int>{};
    final uniqueLots = <String>{};
    for (final line in items) {
      if (!_isValidWarehouseCode(line.lotCode) ||
          !_isValidWarehouseCode(line.locationId) ||
          line.locationCode != line.locationId ||
          line.locationName.trim().isEmpty ||
          line.locationName.length > 80 ||
          line.quantity <= 0 ||
          line.quantity > productStock) {
        throw StateError('Hay datos inválidos en una línea de conciliación.');
      }
      final expirationKey = line.expirationDate == null
          ? 'none'
          : '${line.expirationDate!.year}-'
                '${line.expirationDate!.month}-'
                '${line.expirationDate!.day}';
      final key = '${line.locationId}|${line.lotCode}|$expirationKey';
      if (!uniqueLots.add(key)) {
        throw StateError(
          'El mismo lote y vencimiento están repetidos en una ubicación.',
        );
      }
      total += line.quantity;
      if (total > productStock) {
        throw StateError(
          'La suma de lotes supera el stock agregado de $productStock u.',
        );
      }
      locationTotals.update(
        line.locationId,
        (quantity) => quantity + line.quantity,
        ifAbsent: () => line.quantity,
      );
    }
    if (locationTotals.length > maxLocations) {
      throw StateError(
        'Una conciliación puede incluir hasta $maxLocations ubicaciones.',
      );
    }
    if (total != productStock) {
      throw StateError(
        'La suma física es $total u.; debe coincidir con las '
        '$productStock u. del producto.',
      );
    }
    return LotReconciliationDraft(
      totalQuantity: total,
      locationTotals: Map.unmodifiable(locationTotals),
    );
  }
}

class LotReconciliationStockSnapshot {
  const LotReconciliationStockSnapshot({
    required this.locationId,
    required this.quantity,
    required this.trackedQuantity,
    required this.locationCode,
    required this.locationName,
    required this.fields,
  });

  static const _allowedFields = {
    'locationId',
    'locationCode',
    'locationName',
    'productId',
    'productName',
    'sku',
    'quantity',
    'trackedQuantity',
    'lastReceiptId',
    'lastTransferId',
    'lastMovementId',
    'lastReconciliationId',
    'updatedBy',
    'updatedAt',
  };

  final String locationId;
  final int quantity;
  final int trackedQuantity;
  final String locationCode;
  final String locationName;
  final Map<String, Object?> fields;

  factory LotReconciliationStockSnapshot.fromDocument({
    required String documentId,
    required String productId,
    required Map<String, dynamic> data,
  }) {
    final locationId = _requiredString(data, 'locationId');
    final quantity = data['quantity'];
    final trackedQuantity = data['trackedQuantity'];
    final locationCode = _requiredString(data, 'locationCode');
    final locationName = _requiredString(data, 'locationName');
    if (documentId != '${locationId}_$productId' ||
        data['productId'] != productId ||
        quantity is! int ||
        quantity < 0 ||
        trackedQuantity is! int ||
        trackedQuantity < 0 ||
        trackedQuantity > quantity ||
        data.keys.any((key) => !_allowedFields.contains(key))) {
      throw StateError(
        'El saldo por ubicación $documentId no se puede verificar; '
        'requiere revisión antes de conciliar.',
      );
    }
    return LotReconciliationStockSnapshot(
      locationId: locationId,
      quantity: quantity,
      trackedQuantity: trackedQuantity,
      locationCode: locationCode,
      locationName: locationName,
      fields: Map.unmodifiable({
        for (final entry in data.entries) entry.key: entry.value as Object?,
      }),
    );
  }

  factory LotReconciliationStockSnapshot.fromStoredData({
    required String locationId,
    required String productId,
    required Map<String, dynamic> data,
  }) => LotReconciliationStockSnapshot.fromDocument(
    documentId: '${locationId}_$productId',
    productId: productId,
    data: data,
  );

  Map<String, Object?> toFirestore() => Map.unmodifiable(fields);

  Map<String, Object> toMovementAllocation({required int quantityAfter}) => {
    'locationCode': locationCode,
    'locationName': locationName,
    'quantityBefore': quantity,
    'quantityAfter': quantityAfter,
    'trackedQuantityBefore': trackedQuantity,
    'trackedQuantityAfter': quantityAfter,
  };

  bool hasSameFields(LotReconciliationStockSnapshot other) {
    if (fields.length != other.fields.length) return false;
    for (final entry in fields.entries) {
      if (!other.fields.containsKey(entry.key) ||
          !_sameSnapshotValue(other.fields[entry.key], entry.value)) {
        return false;
      }
    }
    return true;
  }

  static Map<String, LotReconciliationStockSnapshot> fromStoredMap({
    required String productId,
    required Object? data,
  }) {
    if (data is! Map) {
      throw StateError(
        'La solicitud no contiene snapshots válidos de ubicaciones.',
      );
    }
    final snapshots = <String, LotReconciliationStockSnapshot>{};
    for (final entry in data.entries) {
      if (entry.key is! String || entry.value is! Map) {
        throw StateError(
          'La solicitud contiene un snapshot de ubicación inválido.',
        );
      }
      final locationId = entry.key as String;
      final fields = (entry.value as Map).entries;
      if (fields.any((field) => field.key is! String)) {
        throw StateError(
          'La solicitud contiene un snapshot de ubicación inválido.',
        );
      }
      final storedData = <String, dynamic>{
        for (final field in fields) field.key as String: field.value,
      };
      final snapshot = LotReconciliationStockSnapshot.fromStoredData(
        locationId: locationId,
        productId: productId,
        data: storedData,
      );
      snapshots[locationId] = snapshot;
    }
    return Map.unmodifiable(snapshots);
  }

  static void requireSameSnapshots({
    required Map<String, LotReconciliationStockSnapshot> submitted,
    required Map<String, LotReconciliationStockSnapshot> current,
  }) {
    final allLocations = {...submitted.keys, ...current.keys};
    for (final locationId in allLocations) {
      final previous = submitted[locationId];
      final latest = current[locationId];
      if (previous == null || latest == null) {
        final snapshot = previous ?? latest!;
        throw StateError(
          'Cambió el saldo de la ubicación ${snapshot.locationCode} '
          'desde el envío. Solicita una nueva conciliación.',
        );
      }
      if (!previous.hasSameFields(latest)) {
        throw StateError(
          'Cambió el saldo de la ubicación ${latest.locationCode} '
          'desde el envío. Solicita una nueva conciliación.',
        );
      }
    }
  }

  static void requireLocationsIncluded({
    required Map<String, LotReconciliationStockSnapshot> existing,
    required Iterable<String> countedLocationIds,
  }) {
    final counted = countedLocationIds.toSet();
    final missing = existing.keys
        .where((locationId) => !counted.contains(locationId))
        .toList(growable: false);
    if (missing.isNotEmpty) {
      final location = existing[missing.first]!;
      throw StateError(
        'La conciliación no incluye el conteo físico de la ubicación '
        '${location.locationCode}. Añádela y solicita una nueva revisión.',
      );
    }
  }
}

bool _sameSnapshotValue(Object? first, Object? second) {
  if (first is Timestamp && second is Timestamp) {
    return first.seconds == second.seconds &&
        first.nanoseconds == second.nanoseconds;
  }
  return first == second;
}

class LotReconciliationApprovalPlan {
  const LotReconciliationApprovalPlan({
    required this.stockBefore,
    required this.locationTotals,
    required this.locationAllocations,
  });

  final int stockBefore;
  final Map<String, int> locationTotals;
  final Map<String, Map<String, Object>> locationAllocations;

  factory LotReconciliationApprovalPlan.validate({
    required LotReconciliationRequest request,
    required int currentProductStock,
    required int currentInventoryRevision,
    required Map<String, LotReconciliationStockSnapshot> currentStockSnapshots,
    required Iterable<String> existingLotBalanceIds,
  }) {
    if (!request.hasLocationStockSnapshots) {
      throw StateError(
        'La solicitud no tiene snapshots de ubicación. Recházala y '
        'solicita una nueva conciliación.',
      );
    }
    if (currentInventoryRevision != request.inventoryRevision) {
      throw StateError(
        'El inventario cambió desde el envío. Solicita una nueva conciliación.',
      );
    }
    if (currentProductStock != request.stockSnapshot) {
      throw StateError(
        'El stock agregado cambió desde el envío. Solicita una nueva '
        'conciliación.',
      );
    }
    if (existingLotBalanceIds.isNotEmpty) {
      throw StateError(
        'Existen balances de lote que requieren revisión; no se aprobará '
        'la conciliación.',
      );
    }
    LotReconciliationStockSnapshot.requireSameSnapshots(
      submitted: request.locationStockSnapshots,
      current: currentStockSnapshots,
    );

    final draft = LotReconciliationDraft.validate(
      productStock: currentProductStock,
      lines: request.lines,
    );
    if (request.totalQuantity != currentProductStock ||
        !_sameTotals(request.locationTotals, draft.locationTotals)) {
      throw StateError(
        'La suma o los subtotales guardados no coinciden con las líneas.',
      );
    }

    LotReconciliationStockSnapshot.requireLocationsIncluded(
      existing: currentStockSnapshots,
      countedLocationIds: draft.locationTotals.keys,
    );

    final allocations = <String, Map<String, Object>>{};
    for (final entry in draft.locationTotals.entries) {
      final line = request.lines.firstWhere(
        (candidate) => candidate.locationId == entry.key,
      );
      final previous = currentStockSnapshots[entry.key];
      if (previous != null &&
          (previous.locationCode != line.locationCode ||
              previous.locationName != line.locationName)) {
        throw StateError(
          'La ubicación ${line.locationCode} cambió desde el envío. '
          'Solicita una nueva conciliación.',
        );
      }
      allocations[entry.key] = previous == null
          ? {
              'locationCode': line.locationCode,
              'locationName': line.locationName,
              'quantityBefore': 0,
              'quantityAfter': entry.value,
              'trackedQuantityBefore': 0,
              'trackedQuantityAfter': entry.value,
            }
          : previous.toMovementAllocation(quantityAfter: entry.value);
    }

    return LotReconciliationApprovalPlan(
      stockBefore: currentProductStock,
      locationTotals: draft.locationTotals,
      locationAllocations: Map.unmodifiable(allocations),
    );
  }
}

class LotReconciliationRequest {
  const LotReconciliationRequest({
    required this.id,
    required this.productId,
    required this.productName,
    required this.sku,
    required this.stockSnapshot,
    required this.inventoryRevision,
    required this.totalQuantity,
    required this.locationTotals,
    required this.lines,
    required this.status,
    required this.createdBy,
    required this.createdByName,
    required this.createdAt,
    this.locationStockSnapshots = const {},
    this.hasLocationStockSnapshots = false,
    this.reviewedBy,
    this.reviewedByName,
    this.reviewReason,
    this.reviewedAt,
    this.movementId,
  });

  final String id;
  final String productId;
  final String productName;
  final String sku;
  final int stockSnapshot;
  final int inventoryRevision;
  final int totalQuantity;
  final Map<String, int> locationTotals;
  final List<LotReconciliationLine> lines;
  final String status;
  final String createdBy;
  final String createdByName;
  final DateTime createdAt;
  final Map<String, LotReconciliationStockSnapshot> locationStockSnapshots;
  final bool hasLocationStockSnapshots;
  final String? reviewedBy;
  final String? reviewedByName;
  final String? reviewReason;
  final DateTime? reviewedAt;
  final String? movementId;

  factory LotReconciliationRequest.fromSnapshot(
    QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  ) =>
      LotReconciliationRequest.fromData(id: snapshot.id, data: snapshot.data());

  factory LotReconciliationRequest.fromData({
    required String id,
    required Map<String, dynamic> data,
  }) {
    final rawLines = data['lines'];
    final rawTotals = data['locationTotals'];
    final stock = data['stockSnapshot'];
    final revision = data['inventoryRevision'];
    final total = data['totalQuantity'];
    final createdAt = data['createdAt'];
    final hasLocationStockSnapshots = data.containsKey(
      'locationStockSnapshots',
    );
    if (rawLines is! List ||
        rawTotals is! Map ||
        stock is! int ||
        revision is! int ||
        total is! int ||
        createdAt is! Timestamp) {
      throw StateError(
        'La solicitud de conciliación $id tiene datos inválidos.',
      );
    }
    final locationTotals = <String, int>{};
    for (final entry in rawTotals.entries) {
      if (entry.key is! String || entry.value is! int || entry.value < 0) {
        throw StateError(
          'La solicitud de conciliación $id tiene totales inválidos.',
        );
      }
      locationTotals[entry.key as String] = entry.value as int;
    }
    final locationStockSnapshots = hasLocationStockSnapshots
        ? LotReconciliationStockSnapshot.fromStoredMap(
            productId: _requiredString(data, 'productId'),
            data: data['locationStockSnapshots'],
          )
        : const <String, LotReconciliationStockSnapshot>{};
    final lines = rawLines
        .map((value) {
          if (value is! Map) {
            throw StateError(
              'La solicitud de conciliación $id tiene una línea inválida.',
            );
          }
          return LotReconciliationLine.fromData({
            for (final entry in value.entries)
              entry.key.toString(): entry.value,
          });
        })
        .toList(growable: false);
    return LotReconciliationRequest(
      id: id,
      productId: _requiredString(data, 'productId'),
      productName: _requiredString(data, 'productName'),
      sku: _requiredString(data, 'sku'),
      stockSnapshot: stock,
      inventoryRevision: revision,
      totalQuantity: total,
      locationTotals: Map.unmodifiable(locationTotals),
      lines: List.unmodifiable(lines),
      status: _requiredString(data, 'status'),
      createdBy: _requiredString(data, 'createdBy'),
      createdByName: _requiredString(data, 'createdByName'),
      createdAt: createdAt.toDate(),
      locationStockSnapshots: locationStockSnapshots,
      hasLocationStockSnapshots: hasLocationStockSnapshots,
      reviewedBy: data['reviewedBy'] as String?,
      reviewedByName: data['reviewedByName'] as String?,
      reviewReason: data['reviewReason'] as String?,
      reviewedAt: (data['reviewedAt'] as Timestamp?)?.toDate(),
      movementId: data['movementId'] as String?,
    );
  }
}

bool _sameTotals(Map<String, int> first, Map<String, int> second) {
  if (first.length != second.length) return false;
  for (final entry in first.entries) {
    if (second[entry.key] != entry.value) return false;
  }
  return true;
}

String _requiredString(Map<String, dynamic> data, String field) {
  final value = data[field];
  if (value is! String || value.trim().isEmpty) {
    throw StateError('El campo "$field" de la conciliación es inválido.');
  }
  return value;
}

bool _isValidWarehouseCode(String value) =>
    value.length <= 40 && RegExp(r'^[A-Z0-9]+(-[A-Z0-9]+)*$').hasMatch(value);
