import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../core/models/product.dart';
import '../../../core/models/user_roles.dart';
import '../../warehouse/models/warehouse_models.dart';

class PurchaseWorkflowService {
  PurchaseWorkflowService({
    required this.user,
    required this.displayName,
    required this.actorRole,
    FirebaseFirestore? firestore,
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  final User user;
  final String displayName;
  final String actorRole;
  final FirebaseFirestore _firestore;

  CollectionReference<Map<String, dynamic>> get _orders =>
      _firestore.collection('purchaseOrders');

  CollectionReference<Map<String, dynamic>> get _suppliers =>
      _firestore.collection('suppliers');

  CollectionReference<Map<String, dynamic>> get _orderCosts =>
      _firestore.collection('purchaseOrderCosts');

  Stream<List<SupplierProfile>> watchSuppliers() {
    return _suppliers
        .where('active', isEqualTo: true)
        .snapshots()
        .map(
          (snapshot) =>
              snapshot.docs.map(SupplierProfile.fromSnapshot).toList()
                ..sort((a, b) => a.name.compareTo(b.name)),
        );
  }

  Stream<List<WarehouseOrder>> watchOrdersForManagement() {
    if (!_isGeneralManager) {
      throw StateError('Solo Gerencia General puede gestionar cotizaciones.');
    }
    return _orders
        .where(
          'status',
          whereIn: const [
            'awaiting_quote',
            'awaiting_provider',
            'pending_approval',
            'approved',
          ],
        )
        .snapshots()
        .asyncMap((snapshot) async {
          final orders = await Future.wait(
            snapshot.docs.map((document) async {
              final order = WarehouseOrder.fromSnapshot(document);
              final cost = await _orderCosts.doc(order.id).get();
              final costData = cost.data();
              return order.copyWith(
                costSeparated: document.data()['costSeparated'] == true,
                quotedUnitCost:
                    (costData?['unitCost'] as num?)?.toDouble() ??
                    order.quotedUnitCost,
                expectedDeliveryAt:
                    (costData?['expectedDeliveryAt'] as Timestamp?)?.toDate() ??
                    order.expectedDeliveryAt,
              );
            }),
          );
          orders.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return orders;
        });
  }

  Future<String> createSupplier({
    required String name,
    required String email,
  }) async {
    if (UserRoles.canonicalize(actorRole) != UserRoles.administrator) {
      throw StateError('Solo Administración puede registrar proveedores.');
    }
    final normalizedName = name.trim();
    final normalizedEmail = email.trim();
    if (normalizedName.isEmpty || normalizedName.length > 120) {
      throw ArgumentError.value(name, 'name', 'Ingresa un nombre válido.');
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(normalizedEmail)) {
      throw ArgumentError.value(email, 'email', 'Ingresa un correo válido.');
    }

    final supplierRef = _suppliers.doc();
    await supplierRef.set({
      'name': normalizedName,
      'email': normalizedEmail,
      'active': true,
      'createdBy': user.uid,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return supplierRef.id;
  }

  Future<String> createPurchaseRequest({
    required Product product,
    required int quantity,
    required SupplierProfile supplier,
    required String reference,
  }) async {
    if (UserRoles.canonicalize(actorRole) != UserRoles.administrator) {
      throw StateError('Solo Administración puede solicitar una compra.');
    }
    if (quantity <= 0) throw ArgumentError.value(quantity, 'quantity');

    final orderRef = _orders.doc();
    final productRef = _firestore.collection('products').doc(product.id);
    final supplierRef = _suppliers.doc(supplier.id);
    final year = DateTime.now().year;
    final orderNumber = 'OC-$year-${orderRef.id.substring(0, 8).toUpperCase()}';

    await _firestore.runTransaction((transaction) async {
      final productSnapshot = await transaction.get(productRef);
      final supplierSnapshot = await transaction.get(supplierRef);
      if (!productSnapshot.exists ||
          productSnapshot.data()?['active'] != true) {
        throw StateError('El producto ya no está disponible.');
      }
      if (!supplierSnapshot.exists ||
          supplierSnapshot.data()?['active'] != true) {
        throw StateError('El proveedor ya no está activo.');
      }
      final productData = productSnapshot.data()!;
      final supplierData = supplierSnapshot.data()!;
      transaction.set(orderRef, {
        'orderNumber': orderNumber,
        'productId': product.id,
        'productName': productData['name'],
        'sku': productData['sku'],
        'quantity': quantity,
        'receivedQuantity': 0,
        'supplier': supplierData['name'],
        'supplierId': supplier.id,
        'reference': reference.trim(),
        'status': 'awaiting_quote',
        'costSeparated': true,
        'createdBy': user.uid,
        'createdByName': displayName,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
    return orderNumber;
  }

  Future<void> submitManagerQuote({
    required String orderId,
    required bool hasStock,
    double? unitCost,
    DateTime? expectedDeliveryAt,
  }) async {
    if (!_isGeneralManager) {
      throw StateError('Solo Gerencia General puede registrar cotizaciones.');
    }
    if (hasStock &&
        (unitCost == null ||
            !unitCost.isFinite ||
            unitCost < 0 ||
            expectedDeliveryAt == null ||
            !expectedDeliveryAt.isAfter(DateTime.now()))) {
      throw ArgumentError('Indica un costo válido y una fecha futura.');
    }

    final orderRef = _orders.doc(orderId);
    final costRef = _orderCosts.doc(orderId);
    await _firestore.runTransaction((transaction) async {
      final orderSnapshot = await transaction.get(orderRef);
      final costSnapshot = await transaction.get(costRef);
      if (!orderSnapshot.exists) throw StateError('La orden ya no existe.');
      final order = orderSnapshot.data()!;
      if (!const {
            'awaiting_quote',
            'awaiting_provider',
          }.contains(order['status']) ||
          costSnapshot.exists) {
        throw StateError('La orden ya no admite una cotización.');
      }

      if (hasStock) {
        transaction.set(costRef, {
          'orderId': orderId,
          'unitCost': unitCost,
          'expectedDeliveryAt': Timestamp.fromDate(expectedDeliveryAt!),
          'quotedByUid': user.uid,
          'quotedByName': displayName,
          'quotedAt': FieldValue.serverTimestamp(),
        });
      }
      transaction.update(orderRef, {
        'status': hasStock ? 'pending_approval' : 'unavailable',
        'costSeparated': true,
        'quotedUnitCost': FieldValue.delete(),
        'expectedDeliveryAt': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> decidePurchase({
    required String orderId,
    required bool approved,
    String reason = '',
  }) async {
    if (!_isGeneralManager) {
      throw StateError('Solo Gerencia General puede aprobar compras.');
    }

    final orderRef = _orders.doc(orderId);
    final costRef = _orderCosts.doc(orderId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(orderRef);
      final costSnapshot = await transaction.get(costRef);
      if (!snapshot.exists) throw StateError('La orden ya no existe.');
      final order = snapshot.data()!;
      if (order['status'] != 'pending_approval') {
        throw StateError('La orden ya fue revisada.');
      }
      if (order['createdBy'] == user.uid) {
        throw StateError('No puedes aprobar una solicitud creada por ti.');
      }

      final costData = costSnapshot.data();
      final legacyUnitCost = order['quotedUnitCost'] as num?;
      final legacyDelivery = order['expectedDeliveryAt'] as Timestamp?;
      final unitCost = (costData?['unitCost'] as num?) ?? legacyUnitCost;
      if (unitCost == null) {
        throw StateError('La orden no tiene un costo registrado.');
      }
      if (!costSnapshot.exists) {
        transaction.set(costRef, {
          'orderId': orderId,
          'unitCost': unitCost,
          'expectedDeliveryAt': legacyDelivery,
          'quotedByUid': user.uid,
          'quotedByName': displayName,
          'quotedAt': FieldValue.serverTimestamp(),
        });
      }

      transaction.update(orderRef, {
        'status': approved ? 'approved' : 'rejected',
        'approvedBy': user.uid,
        'approvedByName': displayName,
        'approvalReason': reason.trim(),
        'approvedAt': FieldValue.serverTimestamp(),
        'costSeparated': true,
        'quotedUnitCost': FieldValue.delete(),
        'expectedDeliveryAt': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> markDelivered(String orderId) async {
    if (!_isGeneralManager) {
      throw StateError(
        'Solo Gerencia General puede marcar una orden entregada.',
      );
    }

    final orderRef = _orders.doc(orderId);
    final costRef = _orderCosts.doc(orderId);
    await _firestore.runTransaction((transaction) async {
      final snapshot = await transaction.get(orderRef);
      final costSnapshot = await transaction.get(costRef);
      if (!snapshot.exists) throw StateError('La orden ya no existe.');
      final order = snapshot.data()!;
      if (order['status'] != 'approved') {
        throw StateError('La orden no está aprobada para entrega.');
      }
      final legacyUnitCost = order['quotedUnitCost'] as num?;
      if (!costSnapshot.exists && legacyUnitCost == null) {
        throw StateError('La orden no tiene un costo registrado.');
      }
      if (!costSnapshot.exists) {
        transaction.set(costRef, {
          'orderId': orderId,
          'unitCost': legacyUnitCost,
          'expectedDeliveryAt': order['expectedDeliveryAt'],
          'quotedByUid': user.uid,
          'quotedByName': displayName,
          'quotedAt': FieldValue.serverTimestamp(),
        });
      }

      transaction.update(orderRef, {
        'status': 'delivered',
        'deliveredMarkedBy': user.uid,
        'deliveredMarkedAt': FieldValue.serverTimestamp(),
        'costSeparated': true,
        'quotedUnitCost': FieldValue.delete(),
        'expectedDeliveryAt': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> protectLegacyOrderCost(String orderId) async {
    if (!_isGeneralManager) {
      throw StateError(
        'Solo Gerencia General puede proteger costos históricos.',
      );
    }

    final orderRef = _orders.doc(orderId);
    final costRef = _orderCosts.doc(orderId);
    await _firestore.runTransaction((transaction) async {
      final orderSnapshot = await transaction.get(orderRef);
      final costSnapshot = await transaction.get(costRef);
      if (!orderSnapshot.exists) throw StateError('La orden ya no existe.');
      final order = orderSnapshot.data()!;
      if (order['costSeparated'] == true && costSnapshot.exists) return;

      final legacyUnitCost = order['quotedUnitCost'] as num?;
      if (!costSnapshot.exists && legacyUnitCost == null) {
        throw StateError(
          'La orden no contiene un costo histórico que se pueda proteger.',
        );
      }
      if (!costSnapshot.exists) {
        transaction.set(costRef, {
          'orderId': orderId,
          'unitCost': legacyUnitCost,
          'expectedDeliveryAt': order['expectedDeliveryAt'],
          'quotedByUid': user.uid,
          'quotedByName': displayName,
          'quotedAt': FieldValue.serverTimestamp(),
        });
      }
      transaction.update(orderRef, {
        'costSeparated': true,
        'quotedUnitCost': FieldValue.delete(),
        'expectedDeliveryAt': FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  bool get _isGeneralManager =>
      UserRoles.canonicalize(actorRole) == UserRoles.generalManager;
}
