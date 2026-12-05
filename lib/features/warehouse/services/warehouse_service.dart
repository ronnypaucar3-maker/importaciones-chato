import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/models/product.dart';
import '../../../core/models/user_roles.dart';
import '../../inventory/models/inventory_control.dart';
import '../../inventory/models/stock_balance.dart';
import '../models/warehouse_models.dart';

class WarehouseService {
  WarehouseService({
    required this.user,
    required this.displayName,
    this.actorRole = '',
    FirebaseFirestore? firestore,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final User user;
  final String displayName;
  final String actorRole;
  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _orders =>
      _firestore.collection('purchaseOrders');

  CollectionReference<Map<String, dynamic>> get _receipts =>
      _firestore.collection('warehouseReceipts');

  CollectionReference<Map<String, dynamic>> get _locations =>
      _firestore.collection('warehouseLocations');

  CollectionReference<Map<String, dynamic>> get _products =>
      _firestore.collection('products');

  CollectionReference<Map<String, dynamic>> get _movements =>
      _firestore.collection('stockMovements');

  CollectionReference<Map<String, dynamic>> get _stocks =>
      _firestore.collection('warehouseStocks');

  CollectionReference<Map<String, dynamic>> get _transfers =>
      _firestore.collection('warehouseTransfers');

  CollectionReference<Map<String, dynamic>> get _lotBalances =>
      _firestore.collection('warehouseLotBalances');

  CollectionReference<Map<String, dynamic>> get _inventoryControl =>
      _firestore.collection('inventoryControl');

  Stream<List<WarehouseOrder>> watchOpenOrders() {
    Query<Map<String, dynamic>> query = _orders.where(
      'status',
      whereIn: const ['delivered', 'partial'],
    );
    if (UserRoles.canonicalize(actorRole) != UserRoles.generalManager) {
      query = query.where('costSeparated', isEqualTo: true);
    }
    return query.snapshots().map((snapshot) {
      final orders = snapshot.docs.map(WarehouseOrder.fromSnapshot).toList();
      orders.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return orders;
    });
  }

  Stream<List<WarehouseLocation>> watchActiveLocations() {
    return _locations
        .where('active', isEqualTo: true)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(WarehouseLocation.fromSnapshot).toList()
                ..sort((a, b) => a.code.compareTo(b.code)),
        );
  }

  Future<List<WarehouseLocation>> getActiveLocations() async {
    final snapshot = await _locations
        .where('active', isEqualTo: true)
        .get(const GetOptions(source: Source.server));
    return snapshot.docs.map(WarehouseLocation.fromSnapshot).toList()
      ..sort((a, b) => a.code.compareTo(b.code));
  }

  Stream<List<WarehouseLocation>> watchAllLocations() {
    return _locations.snapshots().map(
      (snapshot) =>
          snapshot.docs.map(WarehouseLocation.fromSnapshot).toList()
            ..sort((a, b) => a.code.compareTo(b.code)),
    );
  }

  Stream<List<WarehouseStock>> watchAllStocks() {
    return _stocks.snapshots().map((snapshot) {
      final stocks = snapshot.docs.map(WarehouseStock.fromSnapshot).toList();
      stocks.sort((a, b) {
        final byLocation = a.locationCode.compareTo(b.locationCode);
        return byLocation != 0
            ? byLocation
            : a.productName.compareTo(b.productName);
      });
      return stocks;
    });
  }

  Stream<List<WarehouseStock>> watchProductStocks(String productId) {
    return _stocks.where('productId', isEqualTo: productId).snapshots().map((
      snapshot,
    ) {
      final stocks = snapshot.docs.map(WarehouseStock.fromSnapshot).toList()
        ..sort((a, b) => a.locationCode.compareTo(b.locationCode));
      return stocks;
    });
  }

  Stream<WarehouseLotBalanceScan> watchProductLotBalanceScan(String productId) {
    return _lotBalances
        .where('productId', isEqualTo: productId)
        .snapshots()
        .map(
          (snapshot) => scanLotBalances(
            snapshot.docs.map(
              (document) => MapEntry(document.id, document.data()),
            ),
          ),
        );
  }

  Stream<List<WarehouseTransfer>> watchRecentTransfers() {
    Query<Map<String, dynamic>> query = _transfers;
    if (!{
      UserRoles.administrator,
      UserRoles.generalManager,
    }.contains(UserRoles.canonicalize(actorRole))) {
      query = query.where('actorUid', isEqualTo: user.uid);
    }
    return query
        .orderBy('createdAt', descending: true)
        .limit(50)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(WarehouseTransfer.fromSnapshot).toList(),
        );
  }

  Stream<List<WarehouseTransfer>> watchTransfersBetween(
    DateTime start,
    DateTime end,
  ) {
    Query<Map<String, dynamic>> query = _transfers
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('createdAt', isLessThan: Timestamp.fromDate(end))
        .orderBy('createdAt', descending: true);
    if (!{
      UserRoles.administrator,
      UserRoles.generalManager,
    }.contains(UserRoles.canonicalize(actorRole))) {
      query = query.where('actorUid', isEqualTo: user.uid);
    }
    return query
        .limit(500)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(WarehouseTransfer.fromSnapshot).toList(),
        );
  }

  Stream<List<WarehouseReceipt>> watchMyReceipts() {
    return _receipts.where('actorUid', isEqualTo: user.uid).snapshots().map((
      snapshot,
    ) {
      final receipts = snapshot.docs
          .map(WarehouseReceipt.fromSnapshot)
          .toList();
      receipts.sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
      return receipts;
    });
  }

  Stream<List<WarehouseReceipt>> watchAllReceipts() {
    return _receipts.snapshots().map((snapshot) {
      final receipts = snapshot.docs
          .map(WarehouseReceipt.fromSnapshot)
          .toList();
      receipts.sort((a, b) => b.receivedAt.compareTo(a.receivedAt));
      return receipts;
    });
  }

  Stream<WarehouseLotBalanceScan> watchLotBalanceScan() {
    return _lotBalances.snapshots().map(
      (snapshot) => scanLotBalances(
        snapshot.docs.map((document) => MapEntry(document.id, document.data())),
      ),
    );
  }

  static WarehouseLotBalanceScan scanLotBalances(
    Iterable<MapEntry<String, Map<String, dynamic>>> documents,
  ) {
    final balances = <WarehouseLotBalance>[];
    final issues = <WarehouseLotBalanceIssue>[];
    for (final document in documents) {
      try {
        balances.add(
          WarehouseLotBalance.fromData(id: document.key, data: document.value),
        );
      } on StateError catch (error) {
        final productId = document.value['productId'];
        issues.add(
          WarehouseLotBalanceIssue(
            documentId: document.key,
            productId: productId is String ? productId : null,
            message: error.message.toString(),
          ),
        );
      }
    }
    return WarehouseLotBalanceScan(
      balances: List.unmodifiable(balances),
      issues: List.unmodifiable(issues),
    );
  }

  static List<WarehouseLotBalance> filterExpiringLots(
    Iterable<WarehouseLotBalance> balances, {
    required DateTime now,
    required int daysAhead,
  }) {
    final until = now.add(Duration(days: daysAhead));
    final items = balances.toList();
    if (items.any((balance) => balance.remainingQuantity < 0)) {
      throw StateError(
        'Hay un balance de lote negativo; requiere conciliación física.',
      );
    }
    final expiring =
        items
            .where(
              (balance) =>
                  balance.remainingQuantity > 0 &&
                  balance.expirationDate != null &&
                  !balance.expirationDate!.isAfter(until),
            )
            .toList()
          ..sort((a, b) {
            final byExpiration = _compareExpiration(
              a.expirationDate,
              b.expirationDate,
            );
            return byExpiration != 0 ? byExpiration : a.id.compareTo(b.id);
          });
    return expiring;
  }

  static int unassignedQuantity({
    required int aggregateQuantity,
    required int trackedQuantity,
  }) {
    if (aggregateQuantity < 0 ||
        trackedQuantity < 0 ||
        trackedQuantity > aggregateQuantity) {
      throw StateError('El saldo agregado y el saldo por lote no coinciden.');
    }
    return aggregateQuantity - trackedQuantity;
  }

  static List<String> nextReceivedDeliveryDocuments({
    required Object? existing,
    required String deliveryDocument,
    Object? lastReceiptId,
  }) {
    final previous = <String>[];
    if (existing != null) {
      if (existing is! List) {
        throw StateError(
          'El historial de guías recibidas tiene un formato inválido.',
        );
      }
      for (final value in existing) {
        if (value is! String) {
          throw StateError(
            'El historial de guías recibidas tiene un formato inválido.',
          );
        }
        previous.add(value);
      }
    }
    if (previous.contains(deliveryDocument) ||
        lastReceiptId == deliveryDocument) {
      throw StateError('Esta guía ya fue registrada para la orden.');
    }
    return [...previous, deliveryDocument];
  }

  static WarehouseLotBalance? selectLotForTransfer({
    required Iterable<WarehouseLotBalance> balances,
    required int quantity,
  }) {
    if (quantity <= 0) throw ArgumentError.value(quantity, 'quantity');
    final items = balances.toList();
    if (items.any((balance) => balance.remainingQuantity < 0)) {
      throw StateError(
        'Hay un balance de lote negativo; requiere conciliación física.',
      );
    }
    final eligible =
        items.where((balance) => balance.remainingQuantity >= quantity).toList()
          ..sort((a, b) {
            final byExpiration = _compareExpiration(
              a.expirationDate,
              b.expirationDate,
            );
            return byExpiration != 0 ? byExpiration : a.id.compareTo(b.id);
          });
    return eligible.isEmpty ? null : eligible.first;
  }

  static int _compareExpiration(DateTime? first, DateTime? second) {
    if (first == null) return second == null ? 0 : 1;
    if (second == null) return -1;
    return first.compareTo(second);
  }

  static ({int sourceAfter, int destinationAfter}) transferLotQuantities({
    required int sourceRemaining,
    required int destinationRemaining,
    required int quantity,
  }) {
    if (quantity <= 0 ||
        sourceRemaining < quantity ||
        destinationRemaining < 0) {
      throw ArgumentError(
        'La cantidad no es válida para el lote seleccionado.',
      );
    }
    return (
      sourceAfter: sourceRemaining - quantity,
      destinationAfter: destinationRemaining + quantity,
    );
  }

  Future<int> getProductStock(String productId) async {
    final snapshot = await _products.doc(productId).get();
    if (!snapshot.exists) throw StateError('El producto ya no existe.');
    return _readStockCounter(snapshot.data()!, 'stock', documentId: productId);
  }

  Future<void> createLocation({
    required String code,
    required String name,
    required String zoneType,
  }) async {
    final normalizedCode = normalizeWarehouseCode(code, 'code');
    final normalizedName = name.trim();
    if (normalizedName.isEmpty || normalizedName.length > 80) {
      throw ArgumentError.value(name, 'name', 'Ingresa un nombre válido.');
    }
    if (!const {'warehouse', 'aisle'}.contains(zoneType)) {
      throw ArgumentError.value(zoneType, 'zoneType');
    }

    final locationRef = _locations.doc(normalizedCode);
    await _firestore.runTransaction((transaction) async {
      final existing = await transaction.get(locationRef);
      if (existing.exists) {
        throw StateError(
          'Ya existe una ubicación con el código $normalizedCode.',
        );
      }
      transaction.set(locationRef, {
        'code': normalizedCode,
        'name': normalizedName,
        'zoneType': zoneType,
        'active': true,
        'createdBy': user.uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<WarehouseReceiptResult> receiveOrder({
    required WarehouseOrder order,
    required int quantity,
    required String deliveryDocument,
    required String lotCode,
    required DateTime expirationDate,
    required WarehouseLocation location,
  }) async {
    if (quantity <= 0) {
      throw ArgumentError.value(quantity, 'quantity');
    }
    final deliveryCode = normalizeWarehouseCode(
      deliveryDocument,
      'deliveryDocument',
    );
    final normalizedLot = normalizeWarehouseCode(lotCode, 'lotCode');
    final storedExpirationDate = expirationDateForFirestore(expirationDate);

    final receiptRef = _receipts.doc();
    final receiptId = receiptRef.id;
    final lotBalanceRef = _lotBalances.doc(
      _lotStockId(receiptId, location.code),
    );
    final orderRef = _orders.doc(order.id);
    final productRef = _products.doc(order.productId);
    final locationRef = _locations.doc(location.code);
    final locationStockRef = _stocks.doc(
      _stockId(location.code, order.productId),
    );
    final controlRef = _inventoryControl.doc(order.productId);
    final movementRef = _movements.doc();
    final purchaseRef = _firestore.collection('purchases').doc();
    for (var attempt = 0; attempt < 3; attempt++) {
      final observedControlSnapshot = await controlRef.get(
        const GetOptions(source: Source.server),
      );
      final observedControl = InventoryControlState.fromData(
        productId: order.productId,
        data: observedControlSnapshot.data(),
      );
      final productLotsQuery = await _lotBalances
          .where('productId', isEqualTo: order.productId)
          .get(const GetOptions(source: Source.server));
      final productStocksQuery = await _stocks
          .where('productId', isEqualTo: order.productId)
          .get(const GetOptions(source: Source.server));
      try {
        return await _firestore.runTransaction((transaction) async {
          final orderSnapshot = await transaction.get(orderRef);
          final productSnapshot = await transaction.get(productRef);
          final controlSnapshot = await transaction.get(controlRef);
          final locationSnapshot = await transaction.get(locationRef);
          final locationStockSnapshot = await transaction.get(locationStockRef);
          final lotBalanceSnapshot = await transaction.get(lotBalanceRef);
          final control = InventoryControlState.fromData(
            productId: order.productId,
            data: controlSnapshot.data(),
          );
          if (control.revision != observedControl.revision) {
            throw const _InventoryChanged();
          }
          if (control.activeReconciliationId != null) {
            throw StateError(
              'El producto está bloqueado por una conciliación pendiente.',
            );
          }

          if (!orderSnapshot.exists) {
            throw StateError('La orden ya no existe.');
          }
          if (!productSnapshot.exists ||
              productSnapshot.data()?['active'] != true) {
            throw StateError('El producto de la orden ya no está disponible.');
          }
          if (!locationSnapshot.exists ||
              locationSnapshot.data()?['active'] != true) {
            throw StateError('La ubicación seleccionada ya no está activa.');
          }
          if (lotBalanceSnapshot.exists) {
            throw StateError(
              'Ya existe un saldo para este lote y ubicación. Revisa la recepción.',
            );
          }

          final orderData = orderSnapshot.data()!;
          final receivedDeliveryDocuments =
              nextReceivedDeliveryDocuments(
                existing: orderData['receivedDeliveryDocuments'],
                deliveryDocument: deliveryCode,
                lastReceiptId: orderData['lastReceiptId'],
              );
          if (!const {'delivered', 'partial'}.contains(orderData['status'])) {
            throw StateError('Esta orden ya no admite recepciones.');
          }
          final orderedQuantity = _readStockCounter(
            orderData,
            'quantity',
            documentId: order.id,
          );
          final alreadyReceived = _readStockCounter(
            orderData,
            'receivedQuantity',
            documentId: order.id,
          );
          final remaining = orderedQuantity - alreadyReceived;
          if (alreadyReceived > orderedQuantity || quantity > remaining) {
            throw StateError(
              'La cantidad supera las $remaining unidades pendientes.',
            );
          }
          if (orderData['productId'] != order.productId) {
            throw StateError(
              'La orden seleccionada no coincide con el producto.',
            );
          }

          final productData = productSnapshot.data()!;
          final locationData = locationSnapshot.data()!;
          final productLotSnapshots =
              <DocumentSnapshot<Map<String, dynamic>>>[];
          for (final document in productLotsQuery.docs) {
            final currentLot = await transaction.get(document.reference);
            if (!currentLot.exists) throw const _InventoryChanged();
            productLotSnapshots.add(currentLot);
          }
          final productStockSnapshots =
              <DocumentSnapshot<Map<String, dynamic>>>[];
          for (final document in productStocksQuery.docs) {
            final currentStock = await transaction.get(document.reference);
            if (!currentStock.exists) throw const _InventoryChanged();
            productStockSnapshots.add(currentStock);
          }
          final locationStockData = locationStockSnapshot.data();
          final locationStock = locationStockSnapshot.exists
              ? WarehouseStock.fromData(
                  id: locationStockRef.id,
                  data: locationStockData!,
                )
              : null;
          final beforeStock = _readStockCounter(
            productData,
            'stock',
            documentId: order.productId,
          );
          final locationTrackedBefore = locationStock?.trackedQuantity ?? 0;
          final trackedLocationFromLots = _sumLotBalances(
            productLotSnapshots.where(
              (document) => document.data()?['locationId'] == location.code,
            ),
          );
          final trackedProductFromLots = _sumLotBalances(productLotSnapshots);
          final locationDataById = {
            for (final document in productStockSnapshots)
              document.id: document.data()!,
          };
          if (locationStockSnapshot.exists) {
            locationDataById[locationStockRef.id] = locationStockSnapshot
                .data()!;
          } else {
            locationDataById.remove(locationStockRef.id);
          }
          final locationTotals = StockLocationTotals.fromDocuments(
            locationDataById.entries.map(
              (entry) => MapEntry(entry.key, entry.value),
            ),
            productId: order.productId,
          );
          final lotTotals = StockLotTotals.fromDocuments(
            productLotSnapshots.map(
              (document) => MapEntry(document.id, document.data()!),
            ),
            productId: order.productId,
          );
          final lotTrackedBefore = resolveLotTrackedStock(
            productData: productData,
            productId: order.productId,
            locationTotals: locationTotals,
            lotTotals: lotTotals,
          );
          StockBalancePlan.calculate(
            stockBefore: beforeStock,
            lotTrackedStock: lotTrackedBefore,
            locationTotals: locationTotals,
            lotTotals: lotTotals,
            stockAfter: beforeStock,
          );
          unassignedQuantity(
            aggregateQuantity: beforeStock,
            trackedQuantity: lotTrackedBefore,
          );
          unassignedQuantity(
            aggregateQuantity: locationStock?.quantity ?? 0,
            trackedQuantity: locationTrackedBefore,
          );
          if (trackedLocationFromLots != locationTrackedBefore ||
              trackedProductFromLots != lotTrackedBefore) {
            throw StateError(
              'Los saldos por lote no coinciden con los contadores actuales. '
              'Requiere conciliación antes de recibir más mercadería.',
            );
          }
          final afterStock = beforeStock + quantity;
          final locationStockBefore = locationStock?.quantity ?? 0;
          final locationStockAfter = locationStockBefore + quantity;
          final locationTrackedAfter = locationTrackedBefore + quantity;
          final lotTrackedAfter = lotTrackedBefore + quantity;
          final newReceivedQuantity = alreadyReceived + quantity;
          final newStatus = newReceivedQuantity == orderedQuantity
              ? 'received'
              : 'partial';
          final receivedAt = FieldValue.serverTimestamp();
          transaction.update(productRef, {
            'stock': afterStock,
            'lotTrackedStock': lotTrackedAfter,
            'lastMovementId': movementRef.id,
            'updatedAt': FieldValue.serverTimestamp(),
            'updatedBy': user.uid,
          });
          transaction.update(orderRef, {
            'receivedQuantity': newReceivedQuantity,
            'lastReceiptId': receiptId,
            'receivedDeliveryDocuments': receivedDeliveryDocuments,
            'status': newStatus,
            'updatedAt': FieldValue.serverTimestamp(),
          });
          transaction.set(receiptRef, {
            'receiptId': receiptId,
            'deliveryDocument': deliveryCode,
            'purchaseId': purchaseRef.id,
            'orderId': order.id,
            'orderNumber': orderData['orderNumber'],
            'productId': order.productId,
            'productName': productData['name'],
            'sku': productData['sku'],
            'supplier': orderData['supplier'],
            'quantity': quantity,
            'lotCode': normalizedLot,
            'expirationDate': Timestamp.fromDate(storedExpirationDate),
            'locationId': location.code,
            'locationCode': locationData['code'],
            'locationName': locationData['name'],
            'stockBefore': beforeStock,
            'stockAfter': afterStock,
            'actorUid': user.uid,
            'actorName': displayName,
            'receivedAt': receivedAt,
          });
          transaction.set(locationStockRef, {
            'locationId': location.code,
            'locationCode': locationData['code'],
            'locationName': locationData['name'],
            'productId': order.productId,
            'productName': productData['name'],
            'sku': productData['sku'],
            'quantity': locationStockAfter,
            'trackedQuantity': locationTrackedAfter,
            'lastReceiptId': receiptId,
            'updatedBy': user.uid,
            'updatedAt': FieldValue.serverTimestamp(),
          }, SetOptions(merge: true));
          final lotBalance = WarehouseLotBalance.fromReceipt(
            receiptId: receiptId,
            productId: order.productId,
            productName: productData['name'] as String,
            sku: productData['sku'] as String,
            lotCode: normalizedLot,
            expirationDate: storedExpirationDate,
            locationId: location.code,
            locationCode: locationData['code'] as String,
            locationName: locationData['name'] as String,
            receivedQuantity: quantity,
          );
          transaction.set(
            lotBalanceRef,
            lotBalance.toFirestore(
              updatedBy: user.uid,
              updatedAt: FieldValue.serverTimestamp(),
              lastReceiptId: receiptId,
            ),
          );
          transaction.set(movementRef, {
            'productId': order.productId,
            'sku': productData['sku'],
            'productName': productData['name'],
            'type': 'entry',
            'quantity': quantity,
            'beforeStock': beforeStock,
            'afterStock': afterStock,
            'unlocatedAddition': 0,
            'unlocatedReduction': 0,
            'locationReductions': <String, int>{},
            'locationReductionTotal': 0,
            'reason':
                'Recepción ${orderData['orderNumber']} · Guía $deliveryCode · '
                'Lote $normalizedLot · ${locationData['code']} '
                '${locationData['name']}',
            'receiptId': receiptId,
            'actorUid': user.uid,
            'actorName': displayName,
            'actorRole': actorRole,
            'occurredAt': receivedAt,
          });
          transaction.set(purchaseRef, {
            'orderId': order.id,
            'receiptId': receiptId,
            'supplierId': orderData['supplierId'],
            'productId': order.productId,
            'productName': productData['name'],
            'sku': productData['sku'],
            'quantity': quantity,
            'supplier': orderData['supplier'],
            'reference': orderData['reference'],
            'status': 'received',
            'createdBy': user.uid,
            'createdByName': displayName,
            'occurredAt': receivedAt,
          });
          transaction.set(
            controlRef,
            control.toFirestore(
              revision: control.revision + 1,
              activeReconciliationId: null,
              updatedBy: user.uid,
              updatedAt: receivedAt,
              lastMovementId: movementRef.id,
              createdAt: controlSnapshot.exists ? null : receivedAt,
            ),
            SetOptions(merge: true),
          );

          return WarehouseReceiptResult(
            deliveryDocument: deliveryCode,
            beforeStock: beforeStock,
            afterStock: afterStock,
            receivedQuantity: quantity,
          );
        });
      } on _InventoryChanged {
        if (attempt == 2) {
          throw StateError(
            'El inventario cambió durante la lectura de balances. '
            'Vuelve a cargar la recepción.',
          );
        }
      }
    }
    throw StateError('No se pudo completar la recepción.');
  }

  int _readStockCounter(
    Map<String, dynamic> data,
    String field, {
    required String documentId,
  }) {
    final value = data[field];
    if (value is! int || value < 0) {
      throw StateError(
        'El contador "$field" del registro $documentId es ausente o inválido; '
        'requiere conciliación física.',
      );
    }
    return value;
  }

  Future<void> transferStock({
    required Product product,
    required int quantity,
    required WarehouseLocation from,
    required WarehouseLocation to,
  }) async {
    if (actorRole != 'Pasillo') {
      throw StateError('Solo Pasillo puede trasladar existencias.');
    }
    if (quantity <= 0) throw ArgumentError.value(quantity, 'quantity');
    if (from.code == to.code) {
      throw ArgumentError('El origen y el destino deben ser distintos.');
    }

    final controlRef = _inventoryControl.doc(product.id);
    final transferRef = _transfers.doc();
    for (var attempt = 0; attempt < 3; attempt++) {
      final observedControlSnapshot = await controlRef.get(
        const GetOptions(source: Source.server),
      );
      final observedControl = InventoryControlState.fromData(
        productId: product.id,
        data: observedControlSnapshot.data(),
      );
      final lotSnapshot = await _lotBalances
          .where('productId', isEqualTo: product.id)
          .where('locationId', isEqualTo: from.code)
          .get(const GetOptions(source: Source.server));
      final destinationLotSnapshot = await _lotBalances
          .where('productId', isEqualTo: product.id)
          .where('locationId', isEqualTo: to.code)
          .get(const GetOptions(source: Source.server));
      final sourceLots = lotSnapshot.docs
          .map(WarehouseLotBalance.fromSnapshot)
          .toList();
      if (sourceLots.any((lot) => lot.remainingQuantity < 0)) {
        throw StateError(
          'Hay saldos por lote negativos; requiere conciliación.',
        );
      }
      final trackedSourceQuantity = sourceLots.fold<int>(
        0,
        (total, lot) => total + lot.remainingQuantity,
      );
      if (quantity > trackedSourceQuantity) {
        throw StateError(
          'El traslado excede los lotes conciliados disponibles. '
          'El stock histórico sin lote requiere conteo físico.',
        );
      }
      final lot = selectLotForTransfer(
        balances: sourceLots,
        quantity: quantity,
      );
      if (lot == null) {
        throw StateError(
          'La cantidad debe caber en un solo lote. Divide el traslado por lote.',
        );
      }

      final productRef = _products.doc(product.id);
      final fromLocationRef = _locations.doc(from.code);
      final toLocationRef = _locations.doc(to.code);
      final fromStockRef = _stocks.doc(_stockId(from.code, product.id));
      final toStockRef = _stocks.doc(_stockId(to.code, product.id));
      final fromLotRef = _lotBalances.doc(lot.id);
      final toLotRef = _lotBalances.doc(_lotStockId(lot.sourceId, to.code));

      try {
        await _firestore.runTransaction((transaction) async {
          final productSnapshot = await transaction.get(productRef);
          final controlSnapshot = await transaction.get(controlRef);
          final fromLocationSnapshot = await transaction.get(fromLocationRef);
          final toLocationSnapshot = await transaction.get(toLocationRef);
          final fromStockSnapshot = await transaction.get(fromStockRef);
          final toStockSnapshot = await transaction.get(toStockRef);
          final fromLotSnapshot = await transaction.get(fromLotRef);
          final toLotSnapshot = await transaction.get(toLotRef);
          final control = InventoryControlState.fromData(
            productId: product.id,
            data: controlSnapshot.data(),
          );
          if (control.revision != observedControl.revision) {
            throw const _InventoryChanged();
          }
          if (control.activeReconciliationId != null) {
            throw StateError(
              'El producto está bloqueado por una conciliación pendiente.',
            );
          }
          final currentLotDocuments =
              <DocumentSnapshot<Map<String, dynamic>>>[];
          for (final document in [
            ...lotSnapshot.docs,
            ...destinationLotSnapshot.docs,
          ]) {
            final current = await transaction.get(document.reference);
            if (!current.exists) throw const _InventoryChanged();
            currentLotDocuments.add(current);
          }
          final trackedSourceQuantityInTransaction = currentLotDocuments
              .where((document) => document.data()?['locationId'] == from.code)
              .fold<int>(
                0,
                (total, document) =>
                    total +
                    WarehouseLotBalance.fromData(
                      id: document.id,
                      data: document.data()!,
                    ).remainingQuantity,
              );
          final trackedDestinationQuantityInTransaction = currentLotDocuments
              .where((document) => document.data()?['locationId'] == to.code)
              .fold<int>(
                0,
                (total, document) =>
                    total +
                    WarehouseLotBalance.fromData(
                      id: document.id,
                      data: document.data()!,
                    ).remainingQuantity,
              );

          if (!productSnapshot.exists ||
              productSnapshot.data()?['active'] != true) {
            throw StateError('El producto ya no está disponible.');
          }
          if (!fromLocationSnapshot.exists ||
              fromLocationSnapshot.data()?['active'] != true ||
              !toLocationSnapshot.exists ||
              toLocationSnapshot.data()?['active'] != true) {
            throw StateError('Una de las ubicaciones ya no está activa.');
          }
          final fromData = fromLocationSnapshot.data()!;
          final toData = toLocationSnapshot.data()!;
          if (fromData['zoneType'] != 'warehouse' ||
              toData['zoneType'] != 'aisle') {
            throw StateError(
              'Traslada desde una ubicación de almacén hacia un pasillo.',
            );
          }
          if (!fromStockSnapshot.exists) {
            throw StateError('No hay stock registrado en el origen.');
          }
          if (!fromLotSnapshot.exists) {
            throw const _InventoryChanged();
          }
          final fromStockData = fromStockSnapshot.data()!;
          final toStockData = toStockSnapshot.data();
          final sourceStock = WarehouseStock.fromData(
            id: fromStockRef.id,
            data: fromStockData,
          );
          final destinationStock = toStockSnapshot.exists
              ? WarehouseStock.fromData(id: toStockRef.id, data: toStockData!)
              : null;
          final fromLot = WarehouseLotBalance.fromData(
            id: fromLotSnapshot.id,
            data: fromLotSnapshot.data()!,
          );
          final toLot = toLotSnapshot.exists
              ? WarehouseLotBalance.fromData(
                  id: toLotSnapshot.id,
                  data: toLotSnapshot.data()!,
                )
              : null;
          final sourceQuantity = sourceStock.quantity;
          final sourceTrackedQuantity = sourceStock.trackedQuantity;
          final destinationTrackedQuantity =
              destinationStock?.trackedQuantity ?? 0;
          unassignedQuantity(
            aggregateQuantity: sourceQuantity,
            trackedQuantity: sourceTrackedQuantity,
          );
          unassignedQuantity(
            aggregateQuantity: destinationStock?.quantity ?? 0,
            trackedQuantity: destinationTrackedQuantity,
          );
          if (sourceTrackedQuantity != trackedSourceQuantityInTransaction) {
            throw StateError(
              'El agregado de lotes del origen cambió. Vuelve a cargar e intenta otra vez.',
            );
          }
          if (destinationTrackedQuantity !=
              trackedDestinationQuantityInTransaction) {
            throw StateError(
              'El agregado de lotes del destino cambió. Vuelve a cargar e intenta otra vez.',
            );
          }
          if (fromLot.sourceId != lot.sourceId ||
              fromLot.sourceType != lot.sourceType ||
              fromLot.reconciliationId != lot.reconciliationId ||
              fromLot.reconciliationLineIndex != lot.reconciliationLineIndex ||
              fromLot.productId != product.id ||
              fromLot.locationId != from.code ||
              fromLot.lotCode != lot.lotCode ||
              fromLot.expirationDate != lot.expirationDate) {
            throw StateError(
              'El lote seleccionado cambió. Vuelve a cargar e intenta otra vez.',
            );
          }
          if (quantity > sourceQuantity) {
            throw StateError('No hay existencias suficientes en el origen.');
          }
          final destinationQuantity = destinationStock?.quantity ?? 0;
          if (toLot != null &&
              (toLot.sourceId != lot.sourceId ||
                  toLot.sourceType != lot.sourceType ||
                  toLot.reconciliationId != lot.reconciliationId ||
                  toLot.reconciliationLineIndex !=
                      lot.reconciliationLineIndex ||
                  toLot.productId != product.id ||
                  toLot.locationId != to.code ||
                  toLot.lotCode != lot.lotCode ||
                  toLot.expirationDate != lot.expirationDate)) {
            throw StateError(
              'El lote de destino no coincide con el lote origen.',
            );
          }
          final lotQuantities = transferLotQuantities(
            sourceRemaining: fromLot.remainingQuantity,
            destinationRemaining: toLot?.remainingQuantity ?? 0,
            quantity: quantity,
          );
          final productData = productSnapshot.data()!;
          final sourceAfter = sourceQuantity - quantity;
          final destinationAfter = destinationQuantity + quantity;
          final sourceTrackedAfter = sourceTrackedQuantity - quantity;
          final destinationTrackedAfter = destinationTrackedQuantity + quantity;
          final updatedAt = FieldValue.serverTimestamp();

          transaction.update(fromStockRef, {
            'quantity': sourceAfter,
            'trackedQuantity': sourceTrackedAfter,
            'lastTransferId': transferRef.id,
            'updatedBy': user.uid,
            'updatedAt': updatedAt,
          });
          transaction.set(toStockRef, {
            'locationId': to.code,
            'locationCode': toData['code'],
            'locationName': toData['name'],
            'productId': product.id,
            'productName': productData['name'],
            'sku': productData['sku'],
            'quantity': destinationAfter,
            'trackedQuantity': destinationTrackedAfter,
            'lastTransferId': transferRef.id,
            'updatedBy': user.uid,
            'updatedAt': updatedAt,
          }, SetOptions(merge: true));
          transaction.update(fromLotRef, {
            if (lot.receiptId != null) 'receiptId': lot.receiptId,
            'sourceType': lot.sourceType,
            'sourceId': lot.sourceId,
            if (lot.reconciliationId != null)
              'reconciliationId': lot.reconciliationId,
            if (lot.reconciliationLineIndex != null)
              'lineIndex': lot.reconciliationLineIndex,
            'remainingQuantity': lotQuantities.sourceAfter,
            'lastTransferId': transferRef.id,
            'updatedBy': user.uid,
            'updatedAt': updatedAt,
          });
          transaction.set(toLotRef, {
            if (lot.receiptId != null) 'receiptId': lot.receiptId,
            'sourceType': lot.sourceType,
            'sourceId': lot.sourceId,
            if (lot.reconciliationId != null)
              'reconciliationId': lot.reconciliationId,
            if (lot.reconciliationLineIndex != null)
              'lineIndex': lot.reconciliationLineIndex,
            'productId': product.id,
            'productName': productData['name'],
            'sku': productData['sku'],
            'lotCode': lot.lotCode,
            'expirationDate': lot.expirationDate == null
                ? null
                : Timestamp.fromDate(lot.expirationDate!),
            'locationId': to.code,
            'locationCode': toData['code'],
            'locationName': toData['name'],
            'remainingQuantity': lotQuantities.destinationAfter,
            'lastTransferId': transferRef.id,
            'updatedBy': user.uid,
            'updatedAt': updatedAt,
          }, SetOptions(merge: true));
          transaction.set(transferRef, {
            'productId': product.id,
            'productName': productData['name'],
            'sku': productData['sku'],
            if (lot.receiptId != null) 'receiptId': lot.receiptId,
            'sourceId': lot.sourceId,
            'sourceType': lot.sourceType,
            if (lot.reconciliationId != null)
              'reconciliationId': lot.reconciliationId,
            if (lot.reconciliationLineIndex != null)
              'lineIndex': lot.reconciliationLineIndex,
            'lotStockId': lot.id,
            'lotCode': lot.lotCode,
            'expirationDate': lot.expirationDate == null
                ? null
                : Timestamp.fromDate(lot.expirationDate!),
            'quantity': quantity,
            'fromLocationId': from.code,
            'fromLocationCode': fromData['code'],
            'fromLocationName': fromData['name'],
            'toLocationId': to.code,
            'toLocationCode': toData['code'],
            'toLocationName': toData['name'],
            'fromStockBefore': sourceQuantity,
            'fromStockAfter': sourceAfter,
            'fromTrackedQuantityBefore': sourceTrackedQuantity,
            'fromTrackedQuantityAfter': sourceTrackedAfter,
            'toStockBefore': destinationQuantity,
            'toStockAfter': destinationAfter,
            'toTrackedQuantityBefore': destinationTrackedQuantity,
            'toTrackedQuantityAfter': destinationTrackedAfter,
            'fromLotRemainingBefore': fromLot.remainingQuantity,
            'fromLotRemainingAfter': lotQuantities.sourceAfter,
            'toLotRemainingBefore': toLot?.remainingQuantity ?? 0,
            'toLotRemainingAfter': lotQuantities.destinationAfter,
            'actorUid': user.uid,
            'actorName': displayName,
            'actorRole': actorRole,
            'createdAt': FieldValue.serverTimestamp(),
          });
          transaction.set(
            controlRef,
            control.toFirestore(
              revision: control.revision + 1,
              activeReconciliationId: null,
              updatedBy: user.uid,
              updatedAt: updatedAt,
              lastTransferId: transferRef.id,
              createdAt: controlSnapshot.exists ? null : updatedAt,
            ),
            SetOptions(merge: true),
          );
        });
        return;
      } on _InventoryChanged {
        if (attempt == 2) {
          throw StateError(
            'El inventario cambió durante la lectura de lotes. '
            'Vuelve a cargar el traslado.',
          );
        }
      }
    }
    throw StateError('No se pudo completar el traslado.');
  }

  static String _stockId(String locationId, String productId) =>
      '${locationId}_$productId';

  static int _sumLotBalances(
    Iterable<DocumentSnapshot<Map<String, dynamic>>> documents,
  ) {
    var total = 0;
    for (final document in documents) {
      total += WarehouseLotBalance.fromData(
        id: document.id,
        data: document.data()!,
      ).remainingQuantity;
    }
    return total;
  }

  static String _lotStockId(String receiptId, String locationId) =>
      '${receiptId}__$locationId';

  static DateTime expirationDateForFirestore(
    DateTime expirationDate, {
    DateTime? now,
  }) {
    final current = now ?? DateTime.now();
    final today = DateTime(current.year, current.month, current.day);
    final selectedDay = DateTime(
      expirationDate.year,
      expirationDate.month,
      expirationDate.day,
    );
    if (selectedDay.isBefore(today)) {
      throw ArgumentError.value(
        expirationDate,
        'expirationDate',
        'El vencimiento no puede ser anterior al día de hoy.',
      );
    }

    return DateTime(
      selectedDay.year,
      selectedDay.month,
      selectedDay.day,
      23,
      59,
      59,
      999,
      999,
    );
  }
}

class _InventoryChanged implements Exception {
  const _InventoryChanged();
}

String normalizeWarehouseCode(String value, String fieldName) {
  final normalized = value.trim().toUpperCase();
  if (normalized.length > 40 ||
      !RegExp(r'^[A-Z0-9]+(-[A-Z0-9]+)*$').hasMatch(normalized)) {
    throw ArgumentError.value(
      value,
      fieldName,
      'Usa letras, números y guiones, sin espacios.',
    );
  }
  return normalized;
}
