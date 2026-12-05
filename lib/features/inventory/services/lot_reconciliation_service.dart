import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/models/product.dart';
import '../../../core/models/user_roles.dart';
import '../models/inventory_control.dart';
import '../models/lot_reconciliation.dart';

class LotReconciliationService {
  LotReconciliationService({
    required this.user,
    required this.displayName,
    required this.actorRole,
    FirebaseFirestore? firestore,
  }) : _firestoreOverride = firestore;

  final User user;
  final String displayName;
  final String actorRole;
  final FirebaseFirestore? _firestoreOverride;
  FirebaseFirestore get _firestore =>
      _firestoreOverride ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _requests =>
      _firestore.collection('lotReconciliations');

  CollectionReference<Map<String, dynamic>> get _products =>
      _firestore.collection('products');

  CollectionReference<Map<String, dynamic>> get _controls =>
      _firestore.collection('inventoryControl');

  CollectionReference<Map<String, dynamic>> get _stocks =>
      _firestore.collection('warehouseStocks');

  CollectionReference<Map<String, dynamic>> get _balances =>
      _firestore.collection('warehouseLotBalances');

  CollectionReference<Map<String, dynamic>> get _locations =>
      _firestore.collection('warehouseLocations');

  CollectionReference<Map<String, dynamic>> get _movements =>
      _firestore.collection('stockMovements');

  CollectionReference<Map<String, dynamic>> get _auditLogs =>
      _firestore.collection('auditLogs');

  Stream<List<LotReconciliationRequest>> watchMyRequests() {
    if (UserRoles.canonicalize(actorRole) != UserRoles.aisle) {
      throw StateError('Solo Pasillo puede consultar sus conciliaciones.');
    }
    return _requests
        .where('createdBy', isEqualTo: user.uid)
        .snapshots()
        .map(_requestsFromSnapshot);
  }

  Stream<List<LotReconciliationRequest>> watchAllRequests() {
    if (!_canReviewOrSupervise) {
      throw StateError(
        'Solo Administración o Gerencia General pueden consultar conciliaciones.',
      );
    }
    return _requests
        .orderBy('createdAt', descending: true)
        .limit(200)
        .snapshots()
        .map(_requestsFromSnapshot);
  }

  List<LotReconciliationRequest> _requestsFromSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot,
  ) {
    final requests =
        snapshot.docs.map(LotReconciliationRequest.fromSnapshot).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return requests;
  }

  bool get _canReviewOrSupervise => const {
    UserRoles.administrator,
    UserRoles.generalManager,
  }.contains(UserRoles.canonicalize(actorRole));

  Future<String> submit({
    required Product product,
    required Iterable<LotReconciliationLine> lines,
  }) async {
    if (UserRoles.canonicalize(actorRole) != UserRoles.aisle) {
      throw StateError('Solo Pasillo puede enviar una conciliación física.');
    }
    final selectedLines = List<LotReconciliationLine>.unmodifiable(lines);
    final draft = LotReconciliationDraft.validate(
      productStock: product.stock,
      lines: selectedLines,
    );
    final requestRef = _requests.doc();
    final productRef = _products.doc(product.id);
    final controlRef = _controls.doc(product.id);
    final locationRefs = {
      for (final line in selectedLines)
        line.locationId: _locations.doc(line.locationId),
    };
    final auditRef = _auditLogs.doc();
    final stockQuery = _stocks.where('productId', isEqualTo: product.id);

    for (var attempt = 0; attempt < 3; attempt++) {
      final observedControl = await controlRef.get(
        const GetOptions(source: Source.server),
      );
      final observedState = InventoryControlState.fromData(
        productId: product.id,
        data: observedControl.data(),
      );
      if (observedState.activeReconciliationId != null) {
        throw StateError(
          'Ya existe una conciliación pendiente para este producto.',
        );
      }
      final existingStocks = await stockQuery.get(
        const GetOptions(source: Source.server),
      );
      final submittedStockSnapshots = _stockSnapshotsFromDocuments(
        product.id,
        existingStocks.docs,
      );
      LotReconciliationStockSnapshot.requireLocationsIncluded(
        existing: submittedStockSnapshots,
        countedLocationIds: draft.locationTotals.keys,
      );
      for (final line in selectedLines) {
        final existing = submittedStockSnapshots[line.locationId];
        if (existing != null &&
            (existing.locationCode != line.locationCode ||
                existing.locationName != line.locationName)) {
          throw StateError(
            'La ubicación ${line.locationCode} no coincide con el saldo '
            'existente; requiere revisión.',
          );
        }
      }
      final existingLots = await _balances
          .where('productId', isEqualTo: product.id)
          .limit(1)
          .get(const GetOptions(source: Source.server));
      if (existingLots.docs.isNotEmpty) {
        throw StateError(
          'El producto ya tiene balances de lote. No se crearán balances '
          'duplicados; revisa esos registros antes de conciliar.',
        );
      }
      try {
        await _firestore.runTransaction((transaction) async {
          final productSnapshot = await transaction.get(productRef);
          final controlSnapshot = await transaction.get(controlRef);
          final locationSnapshots =
              <String, DocumentSnapshot<Map<String, dynamic>>>{};
          for (final entry in locationRefs.entries) {
            locationSnapshots[entry.key] = await transaction.get(entry.value);
          }
          final currentStockDocuments =
              <DocumentSnapshot<Map<String, dynamic>>>[];
          for (final document in existingStocks.docs) {
            final current = await transaction.get(document.reference);
            if (!current.exists) throw _InventoryChanged();
            currentStockDocuments.add(current);
          }
          final currentControl = InventoryControlState.fromData(
            productId: product.id,
            data: controlSnapshot.data(),
          );
          if (currentControl.revision != observedState.revision ||
              currentControl.activeReconciliationId != null) {
            throw _InventoryChanged();
          }
          if (!productSnapshot.exists ||
              productSnapshot.data()?['active'] != true) {
            throw StateError('El producto ya no está disponible.');
          }
          final productData = productSnapshot.data()!;
          if (productData.containsKey('lotTrackedStock')) {
            throw StateError(
              'El producto ya tiene contador de lotes; esta conciliación '
              'solo admite productos históricos sin ese campo.',
            );
          }
          final currentStock = _requiredCounter(
            productData,
            'stock',
            product.id,
          );
          if (currentStock != product.stock) {
            throw StateError(
              'El stock cambió desde que abriste la conciliación. '
              'Vuelve a cargar el producto.',
            );
          }
          for (final line in selectedLines) {
            final locationSnapshot = locationSnapshots[line.locationId]!;
            if (!locationSnapshot.exists ||
                locationSnapshot.data()?['active'] != true) {
              throw StateError(
                'La ubicación ${line.locationCode} ya no está activa.',
              );
            }
            final locationData = locationSnapshot.data()!;
            if (locationData['code'] != line.locationCode ||
                locationData['name'] != line.locationName) {
              throw StateError(
                'Los datos de ubicación cambiaron. Vuelve a seleccionar '
                'la ubicación.',
              );
            }
          }
          LotReconciliationStockSnapshot.requireSameSnapshots(
            submitted: submittedStockSnapshots,
            current: _stockSnapshotsFromDocuments(
              product.id,
              currentStockDocuments,
            ),
          );

          final now = FieldValue.serverTimestamp();
          final requestData = {
            'productId': product.id,
            'productName': productData['name'],
            'sku': productData['sku'],
            'stockSnapshot': currentStock,
            'inventoryRevision': currentControl.revision,
            'totalQuantity': draft.totalQuantity,
            'locationTotals': draft.locationTotals,
            'locationStockSnapshots': {
              for (final entry in submittedStockSnapshots.entries)
                entry.key: entry.value.toFirestore(),
            },
            'lines': selectedLines.map((line) => line.toFirestore()).toList(),
            'status': 'pending',
            'createdBy': user.uid,
            'createdByName': displayName,
            'createdAt': now,
          };
          transaction.set(requestRef, requestData);
          transaction.set(
            controlRef,
            currentControl.toFirestore(
              revision: currentControl.revision,
              activeReconciliationId: requestRef.id,
              updatedBy: user.uid,
              updatedAt: now,
              createdAt: controlSnapshot.exists ? null : now,
            ),
            SetOptions(merge: true),
          );
          transaction.set(
            auditRef,
            _auditData(
              action: 'lot_reconciliation_submitted',
              productId: product.id,
              reconciliationId: requestRef.id,
              occurredAt: now,
            ),
          );
        });
        return requestRef.id;
      } on _InventoryChanged {
        if (attempt == 2) {
          throw StateError(
            'El inventario cambió durante la consulta. Vuelve a intentar '
            'la conciliación.',
          );
        }
      }
    }
    throw StateError('No se pudo enviar la conciliación.');
  }

  Future<void> decide({
    required LotReconciliationRequest request,
    required bool approved,
    required String reason,
  }) async {
    requireLotReconciliationAdministrator(actorRole);
    final reviewReason = reason.trim();
    if (reviewReason.length > 500 || (!approved && reviewReason.isEmpty)) {
      throw ArgumentError(
        'Indica un motivo de rechazo (máximo 500 caracteres).',
      );
    }
    final requestSnapshot = await _requests
        .doc(request.id)
        .get(const GetOptions(source: Source.server));
    if (!requestSnapshot.exists) {
      throw StateError('La conciliación ya no existe.');
    }
    final authoritativeRequest = LotReconciliationRequest.fromData(
      id: requestSnapshot.id,
      data: requestSnapshot.data()!,
    );
    if (authoritativeRequest.productId != request.productId ||
        authoritativeRequest.status != 'pending') {
      throw StateError('La conciliación ya fue revisada o cambió.');
    }
    if (!approved) {
      await _reject(authoritativeRequest, reviewReason);
      return;
    }
    await _approve(authoritativeRequest, reviewReason);
  }

  Future<void> _reject(LotReconciliationRequest request, String reason) async {
    final requestRef = _requests.doc(request.id);
    final controlRef = _controls.doc(request.productId);
    final auditRef = _auditLogs.doc();
    await _firestore.runTransaction((transaction) async {
      final requestSnapshot = await transaction.get(requestRef);
      final controlSnapshot = await transaction.get(controlRef);
      if (!requestSnapshot.exists ||
          requestSnapshot.data()?['status'] != 'pending') {
        throw StateError('La conciliación ya fue revisada.');
      }
      final control = InventoryControlState.fromData(
        productId: request.productId,
        data: controlSnapshot.data(),
      );
      if (control.activeReconciliationId != request.id) {
        throw StateError(
          'La conciliación ya no tiene el bloqueo del producto.',
        );
      }
      final now = FieldValue.serverTimestamp();
      transaction.update(requestRef, {
        'status': 'rejected',
        'reviewedBy': user.uid,
        'reviewedByName': displayName,
        'reviewReason': reason,
        'reviewedAt': now,
      });
      transaction.set(
        controlRef,
        control.toFirestore(
          revision: control.revision,
          activeReconciliationId: null,
          updatedBy: user.uid,
          updatedAt: now,
        ),
        SetOptions(merge: true),
      );
      transaction.set(
        auditRef,
        _auditData(
          action: 'lot_reconciliation_rejected',
          productId: request.productId,
          reconciliationId: request.id,
          occurredAt: now,
        ),
      );
    });
  }

  Future<void> _approve(LotReconciliationRequest request, String reason) async {
    final requestRef = _requests.doc(request.id);
    final productRef = _products.doc(request.productId);
    final controlRef = _controls.doc(request.productId);
    final movementRef = _movements.doc();
    final auditRef = _auditLogs.doc();
    final lineLocations = <String>{
      for (final line in request.lines) line.locationId,
    };
    final locationRefs = {
      for (final locationId in lineLocations)
        locationId: _locations.doc(locationId),
    };
    final stockQuery = _stocks.where('productId', isEqualTo: request.productId);
    final lotQuery = _balances
        .where('productId', isEqualTo: request.productId)
        .limit(1);

    for (var attempt = 0; attempt < 3; attempt++) {
      final observedControlSnapshot = await controlRef.get(
        const GetOptions(source: Source.server),
      );
      final observedControl = InventoryControlState.fromData(
        productId: request.productId,
        data: observedControlSnapshot.data(),
      );
      if (observedControl.revision != request.inventoryRevision) {
        throw StateError(
          'El inventario cambió desde el envío de la solicitud. '
          'Recházala y solicita una nueva conciliación.',
        );
      }
      final existingStocks = await stockQuery.get(
        const GetOptions(source: Source.server),
      );
      final existingLots = await lotQuery.get(
        const GetOptions(source: Source.server),
      );
      final stockRefs = {
        for (final document in existingStocks.docs)
          document.id: document.reference,
      };
      try {
        await _firestore.runTransaction((transaction) async {
          final requestSnapshot = await transaction.get(requestRef);
          final productSnapshot = await transaction.get(productRef);
          final controlSnapshot = await transaction.get(controlRef);
          final locationSnapshots =
              <String, DocumentSnapshot<Map<String, dynamic>>>{};
          for (final entry in locationRefs.entries) {
            locationSnapshots[entry.key] = await transaction.get(entry.value);
          }
          final currentStocks =
              <String, DocumentSnapshot<Map<String, dynamic>>>{};
          for (final entry in stockRefs.entries) {
            currentStocks[entry.key] = await transaction.get(entry.value);
          }
          final currentLots = <DocumentSnapshot<Map<String, dynamic>>>[];
          for (final document in existingLots.docs) {
            currentLots.add(await transaction.get(document.reference));
          }

          if (!requestSnapshot.exists ||
              requestSnapshot.data()?['status'] != 'pending') {
            throw StateError('La conciliación ya fue revisada.');
          }
          final storedRequest = LotReconciliationRequest.fromData(
            id: requestSnapshot.id,
            data: requestSnapshot.data()!,
          );
          if (storedRequest.productId != request.productId ||
              storedRequest.inventoryRevision != request.inventoryRevision ||
              storedRequest.stockSnapshot != request.stockSnapshot ||
              storedRequest.totalQuantity != request.totalQuantity ||
              !_sameTotals(
                storedRequest.locationTotals,
                request.locationTotals,
              ) ||
              !_sameSnapshots(
                storedRequest.locationStockSnapshots,
                request.locationStockSnapshots,
              ) ||
              !_sameLines(storedRequest.lines, request.lines)) {
            throw StateError(
              'El contenido de la solicitud cambió; no se aplicaron saldos.',
            );
          }
          final currentControl = InventoryControlState.fromData(
            productId: request.productId,
            data: controlSnapshot.data(),
          );
          if (currentControl.revision != observedControl.revision) {
            throw _InventoryChanged();
          }
          if (currentControl.revision != storedRequest.inventoryRevision ||
              currentControl.activeReconciliationId != request.id) {
            throw StateError(
              'La solicitud perdió su bloqueo o el inventario cambió. '
              'No se aplicaron balances.',
            );
          }
          if (!productSnapshot.exists) {
            throw StateError('El producto ya no existe.');
          }
          final productData = productSnapshot.data()!;
          if (productData['active'] != true ||
              productData.containsKey('lotTrackedStock')) {
            throw StateError(
              'El producto dejó de ser un producto histórico elegible.',
            );
          }
          final productStock = _requiredCounter(
            productData,
            'stock',
            request.productId,
          );
          for (final line in storedRequest.lines) {
            final location = locationSnapshots[line.locationId]!;
            if (!location.exists ||
                location.data()?['active'] != true ||
                location.data()?['code'] != line.locationCode ||
                location.data()?['name'] != line.locationName) {
              throw StateError(
                'La ubicación ${line.locationCode} ya no coincide con '
                'la ubicación física registrada.',
              );
            }
          }

          final queriedStockSnapshots = _stockSnapshotsFromDocuments(
            request.productId,
            existingStocks.docs,
          );
          final currentStockSnapshots = _stockSnapshotsFromDocuments(
            request.productId,
            currentStocks.entries
                .where((entry) => entry.value.exists)
                .map((entry) => entry.value),
          );
          LotReconciliationStockSnapshot.requireSameSnapshots(
            submitted: queriedStockSnapshots,
            current: currentStockSnapshots,
          );
          final plan = LotReconciliationApprovalPlan.validate(
            request: storedRequest,
            currentProductStock: productStock,
            currentInventoryRevision: currentControl.revision,
            currentStockSnapshots: currentStockSnapshots,
            existingLotBalanceIds: currentLots
                .where((snapshot) => snapshot.exists)
                .map((snapshot) => snapshot.id),
          );

          final updatedAt = FieldValue.serverTimestamp();
          for (final entry in plan.locationTotals.entries) {
            final locationId = entry.key;
            final stockId = '${locationId}_${request.productId}';
            final stockRef = _stocks.doc(stockId);
            final existing = currentStocks[stockId];
            final location = locationSnapshots[locationId];
            final locationData = location?.data();
            if (locationData == null) {
              throw StateError('No se encontró la ubicación $locationId.');
            }
            if (existing?.exists == true) {
              transaction.update(stockRef, {
                'quantity': entry.value,
                'trackedQuantity': entry.value,
                'lastReconciliationId': request.id,
                'updatedBy': user.uid,
                'updatedAt': updatedAt,
              });
            } else {
              transaction.set(stockRef, {
                'locationId': locationId,
                'locationCode': locationData['code'],
                'locationName': locationData['name'],
                'productId': request.productId,
                'productName': productData['name'],
                'sku': productData['sku'],
                'quantity': entry.value,
                'trackedQuantity': entry.value,
                'lastReconciliationId': request.id,
                'updatedBy': user.uid,
                'updatedAt': updatedAt,
              });
            }
          }

          for (var index = 0; index < storedRequest.lines.length; index++) {
            final line = storedRequest.lines[index];
            final sourceId = _reconciliationSourceId(request.id, index);
            final balanceRef = _balances.doc(
              _lotBalanceId(sourceId, line.locationId),
            );
            transaction.set(balanceRef, {
              'sourceType': 'reconciliation',
              'sourceId': sourceId,
              'reconciliationId': request.id,
              'lineIndex': index,
              'productId': request.productId,
              'productName': productData['name'],
              'sku': productData['sku'],
              'lotCode': line.lotCode,
              'expirationDate': line.expirationDate == null
                  ? null
                  : Timestamp.fromDate(line.expirationDate!),
              'locationId': line.locationId,
              'locationCode': line.locationCode,
              'locationName': line.locationName,
              'remainingQuantity': line.quantity,
              'updatedBy': user.uid,
              'updatedAt': updatedAt,
            });
          }

          transaction.update(productRef, {
            'lotTrackedStock': productStock,
            'lastMovementId': movementRef.id,
            'updatedAt': updatedAt,
            'updatedBy': user.uid,
          });
          transaction.set(movementRef, {
            'productId': request.productId,
            'sku': productData['sku'],
            'productName': productData['name'],
            'type': 'lot_reconciliation',
            'quantity': 0,
            'beforeStock': productStock,
            'afterStock': productStock,
            'unlocatedAddition': 0,
            'unlocatedReduction': 0,
            'locationReductions': <String, int>{},
            'locationReductionTotal': 0,
            'locationAllocations': plan.locationAllocations,
            'reason': 'Conciliación física de lotes aprobada',
            'reconciliationId': request.id,
            'actorUid': user.uid,
            'actorName': displayName,
            'actorRole': actorRole,
            'occurredAt': updatedAt,
          });
          transaction.update(requestRef, {
            'status': 'approved',
            'reviewedBy': user.uid,
            'reviewedByName': displayName,
            'reviewReason': reason,
            'reviewedAt': updatedAt,
            'movementId': movementRef.id,
          });
          transaction.set(
            controlRef,
            currentControl.toFirestore(
              revision: currentControl.revision + 1,
              activeReconciliationId: null,
              updatedBy: user.uid,
              updatedAt: updatedAt,
              lastMovementId: movementRef.id,
              lastReconciliationId: request.id,
            ),
            SetOptions(merge: true),
          );
          transaction.set(
            auditRef,
            _auditData(
              action: 'lot_reconciliation_approved',
              productId: request.productId,
              reconciliationId: request.id,
              occurredAt: updatedAt,
            ),
          );
        });
        return;
      } on _InventoryChanged {
        if (attempt == 2) {
          throw StateError(
            'El inventario cambió durante la lectura de saldos. '
            'No se aplicó la conciliación; vuelve a revisarla.',
          );
        }
      }
    }
  }

  Map<String, Object?> _auditData({
    required String action,
    required String productId,
    required String reconciliationId,
    required Object occurredAt,
  }) => {
    'actorUid': user.uid,
    'actorEmail': user.email,
    'actorName': displayName,
    'action': action,
    'targetUid': productId,
    'targetRole': 'Inventario',
    'productId': productId,
    'reconciliationId': reconciliationId,
    'occurredAt': occurredAt,
  };

  bool _sameTotals(Map<String, int> first, Map<String, int> second) {
    if (first.length != second.length) return false;
    for (final entry in first.entries) {
      if (second[entry.key] != entry.value) return false;
    }
    return true;
  }

  bool _sameSnapshots(
    Map<String, LotReconciliationStockSnapshot> first,
    Map<String, LotReconciliationStockSnapshot> second,
  ) {
    if (first.length != second.length) return false;
    for (final entry in first.entries) {
      final other = second[entry.key];
      if (other == null || !entry.value.hasSameFields(other)) return false;
    }
    return true;
  }

  bool _sameLines(
    List<LotReconciliationLine> first,
    List<LotReconciliationLine> second,
  ) {
    if (first.length != second.length) return false;
    for (var index = 0; index < first.length; index++) {
      final a = first[index];
      final b = second[index];
      if (a.lotCode != b.lotCode ||
          a.quantity != b.quantity ||
          a.expirationDate != b.expirationDate ||
          a.locationId != b.locationId ||
          a.locationCode != b.locationCode ||
          a.locationName != b.locationName) {
        return false;
      }
    }
    return true;
  }

  static String _reconciliationSourceId(String requestId, int lineIndex) =>
      '${requestId}_$lineIndex';

  static String _lotBalanceId(String sourceId, String locationId) =>
      '${sourceId}__$locationId';

  Map<String, LotReconciliationStockSnapshot> _stockSnapshotsFromDocuments(
    String productId,
    Iterable<DocumentSnapshot<Map<String, dynamic>>> documents,
  ) {
    final snapshots = <String, LotReconciliationStockSnapshot>{};
    for (final document in documents) {
      if (!document.exists) throw _InventoryChanged();
      final snapshot = LotReconciliationStockSnapshot.fromDocument(
        documentId: document.id,
        productId: productId,
        data: document.data()!,
      );
      snapshots[snapshot.locationId] = snapshot;
    }
    return Map.unmodifiable(snapshots);
  }

  static int _requiredCounter(
    Map<String, dynamic> data,
    String field,
    String documentId,
  ) {
    final value = data[field];
    if (value is! int || value < 0) {
      throw StateError(
        'El contador "$field" del producto $documentId es inválido.',
      );
    }
    return value;
  }
}

class _InventoryChanged implements Exception {
  const _InventoryChanged();
}
