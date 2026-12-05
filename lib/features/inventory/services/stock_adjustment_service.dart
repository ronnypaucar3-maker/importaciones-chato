import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/models/user_roles.dart';
import '../models/inventory_control.dart';
import '../models/stock_balance.dart';

class StockAdjustmentRequest {
  const StockAdjustmentRequest({
    required this.id,
    required this.productId,
    required this.productName,
    required this.sku,
    required this.beforeStock,
    required this.requestedStock,
    required this.reason,
    required this.createdBy,
    required this.createdByName,
  });

  final String id;
  final String productId;
  final String productName;
  final String sku;
  final int beforeStock;
  final int requestedStock;
  final String reason;
  final String createdBy;
  final String createdByName;

  factory StockAdjustmentRequest.fromSnapshot(
    QueryDocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data();
    final beforeStock = readStockCounter(
      data,
      'beforeStock',
      documentId: snapshot.id,
    );
    final requestedStock = readStockCounter(
      data,
      'requestedStock',
      documentId: snapshot.id,
    );
    return StockAdjustmentRequest(
      id: snapshot.id,
      productId: data['productId'] as String? ?? '',
      productName: data['productName'] as String? ?? 'Producto',
      sku: data['sku'] as String? ?? '',
      beforeStock: beforeStock,
      requestedStock: requestedStock,
      reason: data['reason'] as String? ?? '',
      createdBy: data['createdBy'] as String? ?? '',
      createdByName: data['createdByName'] as String? ?? 'Administrador',
    );
  }
}

class StockAdjustmentService {
  StockAdjustmentService({
    required this.user,
    required this.displayName,
    required this.actorRole,
    FirebaseFirestore? firestore,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final User user;
  final String displayName;
  final String actorRole;
  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _requests =>
      _firestore.collection('stockAdjustmentRequests');

  CollectionReference<Map<String, dynamic>> get _warehouseStocks =>
      _firestore.collection('warehouseStocks');

  CollectionReference<Map<String, dynamic>> get _warehouseLotBalances =>
      _firestore.collection('warehouseLotBalances');

  CollectionReference<Map<String, dynamic>> get _inventoryControl =>
      _firestore.collection('inventoryControl');

  Stream<List<StockAdjustmentRequest>> watchPendingRequests() {
    if (UserRoles.canonicalize(actorRole) != UserRoles.generalManager) {
      throw StateError('Solo Gerencia puede revisar solicitudes de ajuste.');
    }
    return _requests.where('status', isEqualTo: 'pending').snapshots().map((
      snapshot,
    ) {
      final requests = snapshot.docs
          .map(StockAdjustmentRequest.fromSnapshot)
          .toList();
      requests.sort((a, b) => a.id.compareTo(b.id));
      return requests;
    });
  }

  Future<void> requestAdjustment({
    required String productId,
    required int requestedStock,
    required String reason,
  }) async {
    if (actorRole != 'Administrador') {
      throw StateError('Solo Administración puede solicitar un ajuste.');
    }
    if (requestedStock < 0 || reason.trim().isEmpty) {
      throw ArgumentError(
        'Indica un stock no negativo y el motivo del ajuste.',
      );
    }

    final productRef = _firestore.collection('products').doc(productId);
    final requestRef = _requests.doc();
    final locationQuery = await _loadLocationQuery(productId);
    final lotQuery = await _loadLotQuery(productId);
    await _firestore.runTransaction((transaction) async {
      final productSnapshot = await transaction.get(productRef);
      if (!productSnapshot.exists ||
          productSnapshot.data()?['active'] != true) {
        throw StateError('El producto ya no está disponible.');
      }
      final locationSnapshots = await _readLocations(
        transaction,
        locationQuery,
      );
      final product = productSnapshot.data()!;
      final beforeStock = readStockCounter(
        product,
        'stock',
        documentId: productId,
      );
      final locationTotals = StockLocationTotals.fromDocuments(
        locationSnapshots.map(
          (document) => MapEntry(document.id, document.data()!),
        ),
        productId: productId,
      );
      final lotTotals = _lotTotalsFromQuery(lotQuery, productId);
      final lotTracked = resolveLotTrackedStock(
        productData: product,
        productId: productId,
        locationTotals: locationTotals,
        lotTotals: lotTotals,
      );
      StockBalancePlan.calculate(
        stockBefore: beforeStock,
        lotTrackedStock: lotTracked,
        locationTotals: locationTotals,
        lotTotals: lotTotals,
        stockAfter: requestedStock,
      );
      if (beforeStock == requestedStock) {
        throw StateError('El stock propuesto no cambia el valor actual.');
      }
      transaction.set(requestRef, {
        'productId': productId,
        'productName': product['name'],
        'sku': product['sku'],
        'beforeStock': beforeStock,
        'requestedStock': requestedStock,
        'reason': reason.trim(),
        'status': 'pending',
        'createdBy': user.uid,
        'createdByName': displayName,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> decideRequest({
    required StockAdjustmentRequest request,
    required bool approved,
    required String reason,
  }) async {
    if (UserRoles.canonicalize(actorRole) != UserRoles.generalManager) {
      throw StateError('Solo Gerencia puede revisar solicitudes de ajuste.');
    }
    if (!approved && reason.trim().isEmpty) {
      throw ArgumentError('Indica el motivo del rechazo.');
    }

    final requestRef = _requests.doc(request.id);
    final productRef = _firestore.collection('products').doc(request.productId);
    final controlRef = _inventoryControl.doc(request.productId);
    final movementRef = _firestore.collection('stockMovements').doc();
    for (var attempt = 0; attempt < (approved ? 3 : 1); attempt++) {
      final observedControlSnapshot = approved
          ? await controlRef.get(const GetOptions(source: Source.server))
          : null;
      final observedControl = approved
          ? InventoryControlState.fromData(
              productId: request.productId,
              data: observedControlSnapshot!.data(),
            )
          : null;
      final locationQuery = approved
          ? await _loadLocationQuery(request.productId)
          : null;
      final lotQuery = approved ? await _loadLotQuery(request.productId) : null;
      try {
        await _firestore.runTransaction((transaction) async {
          final requestSnapshot = await transaction.get(requestRef);
          final productSnapshot = await transaction.get(productRef);
          final controlSnapshot = approved
              ? await transaction.get(controlRef)
              : null;
          if (!requestSnapshot.exists ||
              requestSnapshot.data()?['status'] != 'pending') {
            throw StateError('La solicitud ya fue revisada.');
          }
          if (requestSnapshot.data()?['createdBy'] == user.uid) {
            throw StateError('No puedes aprobar una solicitud creada por ti.');
          }
          if (!productSnapshot.exists) {
            throw StateError('El producto ya no existe.');
          }

          final requestData = requestSnapshot.data()!;
          if (approved) {
            final control = InventoryControlState.fromData(
              productId: request.productId,
              data: controlSnapshot!.data(),
            );
            if (control.revision != observedControl!.revision) {
              throw const _InventoryChanged();
            }
            if (control.activeReconciliationId != null) {
              throw StateError(
                'El producto está bloqueado por una conciliación pendiente.',
              );
            }
            final locationSnapshots = await _readLocations(
              transaction,
              locationQuery!,
            );
            final lotSnapshots = await _readLotBalances(transaction, lotQuery!);
            final productData = productSnapshot.data()!;
            final beforeStock = readStockCounter(
              productData,
              'stock',
              documentId: request.productId,
            );
            if (beforeStock !=
                readStockCounter(
                  requestData,
                  'beforeStock',
                  documentId: request.id,
                )) {
              throw StateError(
                'El stock cambió desde que se solicitó el ajuste. '
                'Rechaza esta solicitud y crea una nueva.',
              );
            }
            final afterStock = readStockCounter(
              requestData,
              'requestedStock',
              documentId: request.id,
            );
            final locationTotals = StockLocationTotals.fromDocuments(
              locationSnapshots.map(
                (document) => MapEntry(document.id, document.data()!),
              ),
              productId: request.productId,
            );
            final lotTotals = _lotTotalsFromDocuments(
              lotSnapshots,
              request.productId,
            );
            final lotTracked = resolveLotTrackedStock(
              productData: productData,
              productId: request.productId,
              locationTotals: locationTotals,
              lotTotals: lotTotals,
            );
            final plan = StockBalancePlan.calculate(
              stockBefore: beforeStock,
              lotTrackedStock: lotTracked,
              locationTotals: locationTotals,
              lotTotals: lotTotals,
              stockAfter: afterStock,
            );
            final locationsById = {
              for (final document in locationSnapshots) document.id: document,
            };
            for (final reduction in plan.locationReductions.entries) {
              final location = locationsById[reduction.key]!;
              final data = location.data()!;
              transaction.update(location.reference, {
                'quantity':
                    readStockCounter(
                      data,
                      'quantity',
                      documentId: location.id,
                    ) -
                    reduction.value,
                'lastMovementId': movementRef.id,
                'updatedAt': FieldValue.serverTimestamp(),
                'updatedBy': user.uid,
              });
            }
            transaction.update(productRef, {
              'stock': afterStock,
              'lastMovementId': movementRef.id,
              'updatedAt': FieldValue.serverTimestamp(),
              'updatedBy': user.uid,
            });
            transaction.set(movementRef, {
              'productId': request.productId,
              'sku': productData['sku'],
              'productName': productData['name'],
              'type': 'adjustment',
              'quantity': (afterStock - beforeStock).abs(),
              'beforeStock': beforeStock,
              'afterStock': afterStock,
              'unlocatedAddition': afterStock > beforeStock
                  ? afterStock - beforeStock
                  : 0,
              'unlocatedReduction': plan.unlocatedConsumed,
              'locationReductions': plan.locationReductions,
              'locationReductionTotal': plan.locationReductions.values
                  .fold<int>(0, (total, reduced) => total + reduced),
              'reason': requestData['reason'],
              'adjustmentRequestId': request.id,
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
          }
          transaction.update(requestRef, {
            'status': approved ? 'approved' : 'rejected',
            'reviewedBy': user.uid,
            'reviewedByName': displayName,
            'reviewReason': reason.trim(),
            'reviewedAt': FieldValue.serverTimestamp(),
            if (approved) 'movementId': movementRef.id,
          });
        });
        return;
      } on _InventoryChanged {
        if (attempt == 2 || !approved) {
          throw StateError(
            'El inventario cambió durante la lectura de saldos. '
            'Vuelve a revisar la solicitud.',
          );
        }
      }
    }
  }

  Future<QuerySnapshot<Map<String, dynamic>>> _loadLocationQuery(
    String productId,
  ) {
    return _warehouseStocks
        .where('productId', isEqualTo: productId)
        .get(const GetOptions(source: Source.server));
  }

  Future<QuerySnapshot<Map<String, dynamic>>> _loadLotQuery(String productId) {
    return _warehouseLotBalances
        .where('productId', isEqualTo: productId)
        .get(const GetOptions(source: Source.server));
  }

  Future<List<DocumentSnapshot<Map<String, dynamic>>>> _readLocations(
    Transaction transaction,
    QuerySnapshot<Map<String, dynamic>> query,
  ) async {
    final documents = <DocumentSnapshot<Map<String, dynamic>>>[];
    for (final document in query.docs) {
      final current = await transaction.get(document.reference);
      if (!current.exists) {
        throw const _InventoryChanged();
      }
      documents.add(current);
    }
    return documents;
  }

  StockLotTotals _lotTotalsFromQuery(
    QuerySnapshot<Map<String, dynamic>> query,
    String productId,
  ) {
    return StockLotTotals.fromDocuments(
      query.docs.map((document) => MapEntry(document.id, document.data())),
      productId: productId,
    );
  }

  Future<List<DocumentSnapshot<Map<String, dynamic>>>> _readLotBalances(
    Transaction transaction,
    QuerySnapshot<Map<String, dynamic>> query,
  ) async {
    final documents = <DocumentSnapshot<Map<String, dynamic>>>[];
    for (final document in query.docs) {
      final current = await transaction.get(document.reference);
      if (!current.exists) throw const _InventoryChanged();
      documents.add(current);
    }
    return documents;
  }

  StockLotTotals _lotTotalsFromDocuments(
    List<DocumentSnapshot<Map<String, dynamic>>> documents,
    String productId,
  ) {
    return StockLotTotals.fromDocuments(
      documents.map((document) => MapEntry(document.id, document.data()!)),
      productId: productId,
    );
  }
}

class _InventoryChanged implements Exception {
  const _InventoryChanged();
}
