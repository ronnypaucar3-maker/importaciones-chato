class StockLocationBalance {
  const StockLocationBalance({
    required this.documentId,
    required this.locationId,
    required this.locationCode,
    required this.productId,
    required this.quantity,
    required this.trackedQuantity,
  });

  final String documentId;
  final String locationId;
  final String locationCode;
  final String productId;
  final int quantity;
  final int trackedQuantity;

  int get unassignedQuantity => quantity - trackedQuantity;
}

class StockLocationTotals {
  const StockLocationTotals({
    required this.quantity,
    required this.trackedQuantity,
    this.balances = const [],
  });

  final int quantity;
  final int trackedQuantity;
  final List<StockLocationBalance> balances;

  int get unassignedQuantity => quantity - trackedQuantity;

  Map<String, int> get trackedByLocation {
    final result = <String, int>{};
    for (final balance in balances) {
      result.update(
        balance.locationId,
        (quantity) => quantity + balance.trackedQuantity,
        ifAbsent: () => balance.trackedQuantity,
      );
    }
    return result;
  }

  factory StockLocationTotals.fromDocuments(
    Iterable<MapEntry<String, Map<String, dynamic>>> documents,
    {
      required String productId,
    }
  ) {
    var quantityTotal = 0;
    var trackedTotal = 0;
    final balances = <StockLocationBalance>[];
    for (final document in documents) {
      final data = document.value;
      final locationId = _requiredString(data, document.key, 'locationId');
      final documentProductId = _requiredString(
        data,
        document.key,
        'productId',
      );
      if (documentProductId != productId ||
          document.key != '${locationId}_$documentProductId') {
        throw StateError(
          'La existencia de ubicación ${document.key} no coincide con su '
          'producto y ubicación; requiere conciliación física.',
        );
      }
      final locationCode = _requiredString(
        data,
        document.key,
        'locationCode',
      );
      final quantity = _requiredCounter(data, document.key, 'quantity');
      final trackedQuantity = _requiredCounter(
        data,
        document.key,
        'trackedQuantity',
      );
      if (trackedQuantity > quantity) {
        throw StateError(
          'El saldo por lote de la ubicación ${document.key} supera su '
          'existencia; requiere conciliación física.',
        );
      }
      quantityTotal += quantity;
      trackedTotal += trackedQuantity;
      balances.add(
        StockLocationBalance(
          documentId: document.key,
          locationId: locationId,
          locationCode: locationCode,
          productId: documentProductId,
          quantity: quantity,
          trackedQuantity: trackedQuantity,
        ),
      );
    }
    return StockLocationTotals(
      quantity: quantityTotal,
      trackedQuantity: trackedTotal,
      balances: List.unmodifiable(balances),
    );
  }
}

class StockLotTotals {
  const StockLotTotals({
    required this.quantity,
    required this.byLocation,
  });

  final int quantity;
  final Map<String, int> byLocation;

  factory StockLotTotals.fromDocuments(
    Iterable<MapEntry<String, Map<String, dynamic>>> documents, {
    required String productId,
  }) {
    var total = 0;
    final byLocation = <String, int>{};
    for (final document in documents) {
      final data = document.value;
      final receiptId = data['receiptId'];
      final sourceId = data['sourceId'] ??
          receiptId ??
          (data['reconciliationId'] is String && data['lineIndex'] is int
              ? '${data['reconciliationId']}_${data['lineIndex']}'
              : null);
      final locationId = _requiredString(data, document.key, 'locationId');
      if (sourceId is! String || document.key != '${sourceId}__$locationId') {
        throw StateError(
          'El balance de lote ${document.key} no coincide con su origen '
          'y ubicación; requiere conciliación física.',
        );
      }
      if (_requiredString(data, document.key, 'productId') != productId) {
        throw StateError(
          'El balance de lote ${document.key} está asociado a otro producto.',
        );
      }
      final remaining = _requiredCounter(
        data,
        document.key,
        'remainingQuantity',
      );
      total += remaining;
      byLocation.update(
        locationId,
        (quantity) => quantity + remaining,
        ifAbsent: () => remaining,
      );
    }
    return StockLotTotals(
      quantity: total,
      byLocation: Map.unmodifiable(byLocation),
    );
  }
}

class StockBalancePlan {
  const StockBalancePlan({
    required this.stockBefore,
    required this.stockAfter,
    required this.lotTrackedStock,
    required this.locatedStockBefore,
    required this.unlocatedConsumed,
    required this.locationReductions,
  });

  final int stockBefore;
  final int stockAfter;
  final int lotTrackedStock;
  final int locatedStockBefore;
  final int unlocatedConsumed;
  final Map<String, int> locationReductions;

  int get unassignedBefore => stockBefore - lotTrackedStock;

  int get unassignedAfter => stockAfter - lotTrackedStock;

  int get locatedStockAfter =>
      locatedStockBefore -
      locationReductions.values.fold<int>(0, (sum, quantity) => sum + quantity);

  int get unlocatedBefore => stockBefore - locatedStockBefore;

  int get unlocatedAfter => stockAfter - locatedStockAfter;

  factory StockBalancePlan.calculate({
    required int stockBefore,
    required int lotTrackedStock,
    required StockLocationTotals locationTotals,
    required StockLotTotals lotTotals,
    required int stockAfter,
  }) {
    final trackedByLocation = locationTotals.trackedByLocation;
    final allLocations = <String>{
      ...trackedByLocation.keys,
      ...lotTotals.byLocation.keys,
    };
    final mismatchedLocation = allLocations.any(
      (locationId) =>
          (trackedByLocation[locationId] ?? 0) !=
          (lotTotals.byLocation[locationId] ?? 0),
    );
    if (stockBefore < 0 ||
        lotTrackedStock < 0 ||
        lotTrackedStock > stockBefore ||
        locationTotals.quantity < 0 ||
        locationTotals.trackedQuantity < 0 ||
        locationTotals.trackedQuantity > locationTotals.quantity ||
        locationTotals.quantity > stockBefore ||
        locationTotals.trackedQuantity != lotTrackedStock ||
        lotTotals.quantity != lotTrackedStock ||
        mismatchedLocation) {
      throw StateError(
        'El stock agregado, las ubicaciones y los balances de lotes no '
        'coinciden. Requiere conciliación física.',
      );
    }
    if (stockAfter < lotTrackedStock || stockAfter < 0) {
      throw StateError(
        'El ajuste excede el stock no asignado disponible o afectaría lotes '
        'conciliados. Requiere conciliación física.',
      );
    }

    var remainingReduction = stockBefore > stockAfter
        ? stockBefore - stockAfter
        : 0;
    final unlocatedBefore = stockBefore - locationTotals.quantity;
    final unlocatedConsumed = remainingReduction < unlocatedBefore
        ? remainingReduction
        : unlocatedBefore;
    remainingReduction -= unlocatedConsumed;

    final locationReductions = <String, int>{};
    final locations = locationTotals.balances.toList()
      ..sort((a, b) {
        final byCode = a.locationCode.compareTo(b.locationCode);
        return byCode != 0 ? byCode : a.documentId.compareTo(b.documentId);
      });
    for (final balance in locations) {
      if (remainingReduction == 0) break;
      final available = balance.unassignedQuantity;
      final consumed = remainingReduction < available
          ? remainingReduction
          : available;
      if (consumed > 0) {
        locationReductions[balance.documentId] = consumed;
        remainingReduction -= consumed;
      }
    }
    if (remainingReduction > 0) {
      throw StateError(
        'La salida supera el stock no asignado disponible. '
        'Los lotes conciliados no se modificaron.',
      );
    }
    return StockBalancePlan(
      stockBefore: stockBefore,
      stockAfter: stockAfter,
      lotTrackedStock: lotTrackedStock,
      locatedStockBefore: locationTotals.quantity,
      unlocatedConsumed: unlocatedConsumed,
      locationReductions: Map.unmodifiable(locationReductions),
    );
  }
}

String _requiredString(
  Map<String, dynamic> data,
  String documentId,
  String field,
) {
  final value = data[field];
  if (value is! String || value.trim().isEmpty) {
    throw StateError(
      'El balance $documentId tiene el campo "$field" ausente o inválido; '
      'requiere conciliación física.',
    );
  }
  return value;
}

int _requiredCounter(
  Map<String, dynamic> data,
  String documentId,
  String field,
) {
  final value = data[field];
  if (value is! int || value < 0) {
    throw StateError(
      'El balance $documentId tiene el contador "$field" ausente o inválido; '
      'requiere conciliación física.',
    );
  }
  return value;
}

int readStockCounter(
  Map<String, dynamic> data,
  String field, {
  String documentId = 'registro',
}) {
  return _requiredCounter(data, documentId, field);
}

int resolveLotTrackedStock({
  required Map<String, dynamic> productData,
  required String productId,
  required StockLocationTotals locationTotals,
  required StockLotTotals lotTotals,
}) {
  if (productData.containsKey('lotTrackedStock')) {
    return readStockCounter(
      productData,
      'lotTrackedStock',
      documentId: productId,
    );
  }

  final trackedByLocation = locationTotals.trackedByLocation;
  final locationIds = <String>{
    ...trackedByLocation.keys,
    ...lotTotals.byLocation.keys,
  };
  final locationsDisagree = locationIds.any(
    (locationId) =>
        (trackedByLocation[locationId] ?? 0) !=
        (lotTotals.byLocation[locationId] ?? 0),
  );
  if (locationsDisagree ||
      locationTotals.trackedQuantity != lotTotals.quantity) {
    throw StateError(
      'El producto $productId no tiene el contador histórico de lotes y sus '
      'balances actuales no coinciden; no se modificó el stock.',
    );
  }
  return lotTotals.quantity;
}
