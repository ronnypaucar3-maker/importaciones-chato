import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:image/image.dart' as img;

import 'dart:convert';
import 'dart:typed_data';

import '../../../core/models/product.dart';
import '../../../core/models/user_roles.dart';
import '../models/inventory_control.dart';
import '../models/purchase_ledger_entry.dart';
import '../models/stock_balance.dart';

class InventoryService {
  InventoryService({
    required this.user,
    required this.displayName,
    this.actorRole = '',
    FirebaseFirestore? firestore,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final User user;
  final String displayName;
  final String actorRole;
  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _products =>
      _firestore.collection('products');

  CollectionReference<Map<String, dynamic>> get _productCosts =>
      _firestore.collection('productCosts');

  CollectionReference<Map<String, dynamic>> get _warehouseStocks =>
      _firestore.collection('warehouseStocks');

  CollectionReference<Map<String, dynamic>> get _warehouseLotBalances =>
      _firestore.collection('warehouseLotBalances');

  CollectionReference<Map<String, dynamic>> get _inventoryControl =>
      _firestore.collection('inventoryControl');

  Stream<Map<String, double>> watchProductCosts() {
    return _productCosts.snapshots().map(
      (snapshot) => {
        for (final doc in snapshot.docs)
          doc.id: (doc.data()['cost'] as num?)?.toDouble() ?? 0,
      },
    );
  }

  Future<double> getProductCost(String productId) async {
    final snapshot = await _productCosts.doc(productId).get();
    return (snapshot.data()?['cost'] as num?)?.toDouble() ?? 0;
  }

  Stream<List<Product>> watchProducts() {
    return _products.snapshots().map(
      (snapshot) => snapshot.docs.map(Product.fromSnapshot).toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
    );
  }

  Stream<ProductCatalog> watchProductCatalog() {
    return _products.snapshots().map((snapshot) {
      final catalog = ProductCatalog.fromEntries(
        snapshot.docs.map((document) => MapEntry(document.id, document.data())),
      );
      final products = List<Product>.of(catalog.products)
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return ProductCatalog(products: products, issues: catalog.issues);
    });
  }

  Future<List<String>> getProductCategories() async {
    final snapshot = await _products.get();
    final categories =
        snapshot.docs
            .map((document) => document.data()['category'])
            .whereType<String>()
            .map((category) => category.trim())
            .where((category) => category.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    return categories;
  }

  Stream<List<PurchaseLedgerEntry>> watchPurchases() {
    if (UserRoles.canonicalize(actorRole) != UserRoles.generalManager) {
      throw StateError('Solo Gerencia General puede consultar los costos.');
    }
    return _firestore.collection('purchases').limit(300).snapshots().asyncMap((
      snapshot,
    ) async {
      return Future.wait(
        snapshot.docs.map((document) async {
          final data = document.data();
          final orderId = data['orderId'] as String?;
          final costSnapshot = orderId == null
              ? null
              : await _firestore
                    .collection('purchaseOrderCosts')
                    .doc(orderId)
                    .get();
          final costData = costSnapshot?.data();
          final legacyUnitCost = data['unitCost'] as num?;
          final unitCost =
              (costData?['unitCost'] as num?)?.toDouble() ??
              legacyUnitCost?.toDouble();
          if (unitCost == null) {
            throw StateError(
              'La recepción ${document.id} no tiene un costo registrado.',
            );
          }
          final quantity = (data['quantity'] as num?)?.toInt() ?? 0;
          return PurchaseLedgerEntry(
            id: document.id,
            data: {...data, 'unitCost': unitCost},
            unitCost: unitCost,
            total: unitCost * quantity,
          );
        }),
      );
    });
  }

  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> watchMyMovements() {
    return _firestore
        .collection('stockMovements')
        .where('actorUid', isEqualTo: user.uid)
        .orderBy('occurredAt', descending: true)
        .limit(100)
        .snapshots()
        .map((snapshot) => snapshot.docs);
  }

  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  watchMovementsBetween(DateTime start, DateTime end) {
    return _firestore
        .collection('stockMovements')
        .where('occurredAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('occurredAt', isLessThan: Timestamp.fromDate(end))
        .orderBy('occurredAt', descending: true)
        .limit(500)
        .snapshots()
        .map((snapshot) => snapshot.docs);
  }

  Stream<List<ManagementHistoryEntry>> watchManagementHistory({
    required bool includePurchaseCosts,
  }) {
    final controller = StreamController<List<ManagementHistoryEntry>>();
    final snapshotsByType = <String, List<ManagementHistoryEntry>>{};
    final subscriptions = <StreamSubscription<dynamic>>[];
    final sourceCount = includePurchaseCosts ? 4 : 3;

    void emitIfReady() {
      if (snapshotsByType.length != sourceCount || controller.isClosed) return;
      final entries = snapshotsByType.values.expand((items) => items).toList()
        ..sort(
          (a, b) => (b.occurredAt ?? DateTime(1970)).compareTo(
            a.occurredAt ?? DateTime(1970),
          ),
        );
      controller.add(entries);
    }

    void watch(
      String type,
      Query<Map<String, dynamic>> query, {
      String timestampField = 'occurredAt',
    }) {
      subscriptions.add(
        query.snapshots().listen(
          (snapshot) {
            snapshotsByType[type] = [
              for (final document in snapshot.docs)
                ManagementHistoryEntry(
                  type: type,
                  id: document.id,
                  data: document.data(),
                  occurredAt: (document.data()[timestampField] as Timestamp?)
                      ?.toDate(),
                ),
            ];
            emitIfReady();
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!controller.isClosed) controller.addError(error, stackTrace);
          },
        ),
      );
    }

    watch(
      'movement',
      _firestore
          .collection('stockMovements')
          .orderBy('occurredAt', descending: true),
    );
    if (includePurchaseCosts) {
      subscriptions.add(
        watchPurchases().listen(
          (purchases) {
            snapshotsByType['purchase'] = [
              for (final purchase in purchases)
                ManagementHistoryEntry(
                  type: 'purchase',
                  id: purchase.id,
                  data: {
                    ...purchase.data,
                    'unitCost': purchase.unitCost,
                    'total': purchase.total,
                  },
                  occurredAt: (purchase.data['occurredAt'] as Timestamp?)
                      ?.toDate(),
                ),
            ];
            emitIfReady();
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!controller.isClosed) controller.addError(error, stackTrace);
          },
        ),
      );
    }
    watch(
      'account',
      _firestore
          .collection('auditLogs')
          .orderBy('occurredAt', descending: true),
    );
    watch(
      'transfer',
      _firestore
          .collection('warehouseTransfers')
          .orderBy('createdAt', descending: true),
      timestampField: 'createdAt',
    );
    controller.onCancel = () async {
      await Future.wait(
        subscriptions.map((subscription) => subscription.cancel()),
      );
    };
    return controller.stream;
  }

  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  watchRecentMovements({required bool includeTeam}) {
    final movements = _firestore.collection('stockMovements');
    final query = includeTeam
        ? movements.orderBy('occurredAt', descending: true)
        : movements
              .where('actorUid', isEqualTo: user.uid)
              .orderBy('occurredAt', descending: true);
    return query.limit(5).snapshots().map((snapshot) => snapshot.docs);
  }

  Future<void> saveProduct({
    String? id,
    required String sku,
    required String name,
    required String description,
    required String category,
    required double? cost,
    required double price,
    required int minStock,
    required int? maxStock,
    required int initialStock,
    String? imageUrl,
    Uint8List? imageBytes,
    bool removeImage = false,
  }) async {
    final productRef = id == null ? _products.doc() : _products.doc(id);
    var resolvedImageUrl = imageUrl;
    String? resolvedImageBase64;
    if (imageBytes != null) {
      resolvedImageUrl = null;
      final decoded = img.decodeImage(imageBytes);
      final resized = decoded == null
          ? null
          : img.copyResize(
              decoded,
              width: decoded.width > 512 ? 512 : decoded.width,
              height: decoded.height > 512 ? 512 : decoded.height,
              maintainAspect: true,
              interpolation: img.Interpolation.average,
            );
      final compactBytes = resized == null
          ? imageBytes
          : img.encodeJpg(resized, quality: 72);
      if (compactBytes.length > 500000) {
        throw StateError(
          'La foto sigue siendo demasiado pesada. Elige una imagen más pequeña.',
        );
      }
      resolvedImageBase64 = base64Encode(compactBytes);
    }
    final data = <String, Object?>{
      'sku': sku.trim(),
      'name': name.trim(),
      'description': description.trim(),
      'category': category.trim(),
      'price': price,
      'minStock': minStock,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': user.uid,
      if (resolvedImageUrl != null)
        'imageUrl': resolvedImageUrl
      else if (removeImage || imageBytes != null)
        'imageUrl': FieldValue.delete(),
      if (resolvedImageBase64 != null)
        'imageBase64': resolvedImageBase64
      else if (removeImage)
        'imageBase64': FieldValue.delete(),
    };
    if (maxStock != null) data['maxStock'] = maxStock;

    if (id != null) {
      final costRef = _productCosts.doc(id);
      final batch = _firestore.batch();
      batch.update(productRef, data);
      if (cost != null) {
        batch.update(costRef, {
          'cost': cost,
          'updatedAt': FieldValue.serverTimestamp(),
          'updatedBy': user.uid,
        });
      }
      await batch.commit();
      return;
    }
    if (cost == null || !cost.isFinite || cost < 0) {
      throw ArgumentError.value(cost, 'cost', 'Ingresa un costo válido.');
    }

    final movementRef = initialStock > 0
        ? _firestore.collection('stockMovements').doc()
        : null;
    final controlRef = _inventoryControl.doc(productRef.id);
    final batch = _firestore.batch();
    batch.set(productRef, {
      ...data,
      'active': true,
      'stock': initialStock,
      'lotTrackedStock': 0,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': user.uid,
      if (movementRef != null) 'lastMovementId': movementRef.id,
    });
    batch.set(_productCosts.doc(productRef.id), {
      'productId': productRef.id,
      'cost': cost,
      'createdAt': FieldValue.serverTimestamp(),
      'createdBy': user.uid,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': user.uid,
    });
    if (movementRef != null) {
      batch.set(movementRef, {
        'productId': productRef.id,
        'sku': sku.trim(),
        'productName': name.trim(),
        'type': 'entry',
        'quantity': initialStock,
        'beforeStock': 0,
        'afterStock': initialStock,
        'unlocatedAddition': initialStock,
        'unlocatedReduction': 0,
        'locationReductions': <String, int>{},
        'locationReductionTotal': 0,
        'reason': 'Stock inicial',
        'actorUid': user.uid,
        'actorName': displayName,
        'actorRole': actorRole,
        'occurredAt': FieldValue.serverTimestamp(),
      });
    }
    batch.set(controlRef, {
      'productId': productRef.id,
      'revision': 0,
      'activeReconciliationId': null,
      'createdBy': user.uid,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedBy': user.uid,
      'updatedAt': FieldValue.serverTimestamp(),
      if (movementRef != null) 'lastMovementId': movementRef.id,
    });
    await batch.commit();
  }

  Future<void> setProductActive(Product product, bool active) {
    return _products.doc(product.id).update({
      'active': active,
      'updatedAt': FieldValue.serverTimestamp(),
      'updatedBy': user.uid,
    });
  }

  Future<void> adjustStock({
    required Product product,
    required String operation,
    required int quantity,
    required String reason,
  }) async {
    if (!const {'entry', 'exit'}.contains(operation)) {
      throw ArgumentError.value(
        operation,
        'operation',
        'Los ajustes requieren aprobación de Gerencia.',
      );
    }
    if (quantity <= 0) {
      throw ArgumentError.value(quantity, 'quantity');
    }
    if (!product.canAttemptUnassignedMovement) {
      throw StateError(
        'El producto no tiene saldos de stock válidos; '
        'no se puede registrar un movimiento.',
      );
    }
    final productRef = _products.doc(product.id);
    final controlRef = _inventoryControl.doc(product.id);
    final movementRef = _firestore.collection('stockMovements').doc();
    for (var attempt = 0; attempt < 3; attempt++) {
      final observedControlSnapshot = await controlRef.get(
        const GetOptions(source: Source.server),
      );
      final observedControl = InventoryControlState.fromData(
        productId: product.id,
        data: observedControlSnapshot.data(),
      );
      final locationQuery = await _warehouseStocks
          .where('productId', isEqualTo: product.id)
          .get(const GetOptions(source: Source.server));
      final lotQuery = await _warehouseLotBalances
          .where('productId', isEqualTo: product.id)
          .get(const GetOptions(source: Source.server));
      try {
        await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(productRef);
      final controlSnapshot = await transaction.get(controlRef);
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
      if (!snapshot.exists) {
        throw StateError('El producto ya no existe.');
      }
      final locationSnapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final document in locationQuery.docs) {
        final currentLocation = await transaction.get(document.reference);
        if (!currentLocation.exists) {
          throw const _InventoryChanged();
        }
        locationSnapshots.add(currentLocation);
      }
      final lotSnapshots = <DocumentSnapshot<Map<String, dynamic>>>[];
      for (final document in lotQuery.docs) {
        final currentLot = await transaction.get(document.reference);
        if (!currentLot.exists) {
          throw const _InventoryChanged();
        }
        lotSnapshots.add(currentLot);
      }
      final current = snapshot.data()!;
      final before = readStockCounter(current, 'stock', documentId: product.id);
      final locationTotals = StockLocationTotals.fromDocuments(
        locationSnapshots.map(
          (document) => MapEntry(document.id, document.data()!),
        ),
        productId: product.id,
      );
      final lotTotals = StockLotTotals.fromDocuments(
        lotSnapshots.map((document) {
          return MapEntry(document.id, document.data()!);
        }),
        productId: product.id,
      );
      final lotTracked = resolveLotTrackedStock(
        productData: current,
        productId: product.id,
        locationTotals: locationTotals,
        lotTotals: lotTotals,
      );
      final after = operation == 'entry'
          ? before + quantity
          : before - quantity;
      final plan = StockBalancePlan.calculate(
        stockBefore: before,
        lotTrackedStock: lotTracked,
        locationTotals: locationTotals,
        lotTotals: lotTotals,
        stockAfter: after,
      );

      final locationsById = {
        for (final document in locationSnapshots) document.id: document,
      };
      for (final reduction in plan.locationReductions.entries) {
        final location = locationsById[reduction.key]!;
        final data = location.data()!;
        transaction.update(location.reference, {
          'quantity':
              readStockCounter(data, 'quantity', documentId: location.id) -
              reduction.value,
          'lastMovementId': movementRef.id,
          'updatedAt': FieldValue.serverTimestamp(),
          'updatedBy': user.uid,
        });
      }
      transaction.update(productRef, {
        'stock': after,
        'lastMovementId': movementRef.id,
        'updatedAt': FieldValue.serverTimestamp(),
        'updatedBy': user.uid,
      });
      transaction.set(movementRef, {
        'productId': product.id,
        'sku': current['sku'],
        'productName': current['name'],
        'type': operation,
        'quantity': quantity,
        'beforeStock': before,
        'afterStock': after,
        'unlocatedAddition': operation == 'entry' ? quantity : 0,
        'unlocatedReduction': plan.unlocatedConsumed,
        'locationReductions': plan.locationReductions,
        'locationReductionTotal': plan.locationReductions.values.fold<int>(
          0,
          (total, reduced) => total + reduced,
        ),
        'reason': reason.trim(),
        'actorUid': user.uid,
        'actorName': displayName,
        'actorRole': actorRole,
        'occurredAt': FieldValue.serverTimestamp(),
      });
      transaction.set(
        controlRef,
        control.toFirestore(
          revision: control.revision + 1,
          activeReconciliationId: null,
          updatedBy: user.uid,
          updatedAt: FieldValue.serverTimestamp(),
          lastMovementId: movementRef.id,
          createdAt: controlSnapshot.exists
              ? null
              : FieldValue.serverTimestamp(),
        ),
        SetOptions(merge: true),
      );
        });
        return;
      } on _InventoryChanged {
        if (attempt == 2) {
          throw StateError(
            'El inventario cambió durante la lectura de saldos. '
            'Vuelve a intentar el movimiento.',
          );
        }
      }
    }
  }
}

class _InventoryChanged implements Exception {
  const _InventoryChanged();
}

class ManagementHistoryEntry {
  const ManagementHistoryEntry({
    required this.type,
    required this.id,
    required this.data,
    required this.occurredAt,
  });

  final String type;
  final String id;
  final Map<String, dynamic> data;
  final DateTime? occurredAt;
}
