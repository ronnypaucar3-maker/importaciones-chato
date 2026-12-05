import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/inventory/services/lot_reconciliation_service.dart';
import 'package:flutter_application_1/features/inventory/models/inventory_control.dart';
import 'package:flutter_application_1/features/inventory/models/lot_reconciliation.dart';

void main() {
  group('LotReconciliationDraft.validate', () {
    test('accepts verified lots that exactly match aggregate stock', () {
      final draft = LotReconciliationDraft.validate(
        productStock: 7,
        lines: [
          _line(lot: 'LOT-A', quantity: 3, location: 'A-01'),
          _line(lot: 'LOT-B', quantity: 4, location: 'B-01'),
        ],
      );

      expect(draft.totalQuantity, 7);
      expect(draft.locationTotals, {'A-01': 3, 'B-01': 4});
    });

    test('rejects a physical count that differs from aggregate stock', () {
      expect(
        () => LotReconciliationDraft.validate(
          productStock: 7,
          lines: [_line(lot: 'LOT-A', quantity: 6, location: 'A-01')],
        ),
        throwsStateError,
      );
    });

    test('rejects duplicate lot and expiration entries in one location', () {
      final expiration = DateTime(2027, 4, 12);
      expect(
        () => LotReconciliationDraft.validate(
          productStock: 2,
          lines: [
            _line(
              lot: 'LOT-A',
              quantity: 1,
              location: 'A-01',
              expirationDate: expiration,
            ),
            _line(
              lot: 'LOT-A',
              quantity: 1,
              location: 'A-01',
              expirationDate: expiration,
            ),
          ],
        ),
        throwsStateError,
      );
    });

    test('allows an unreported expiration date without inventing one', () {
      final draft = LotReconciliationDraft.validate(
        productStock: 1,
        lines: [_line(lot: 'LOT-A', quantity: 1, location: 'A-01')],
      );

      expect(draft.totalQuantity, 1);
    });
  });

  group('InventoryControlState.fromData', () {
    test('treats a missing legacy control as revision zero', () {
      final state = InventoryControlState.fromData(
        productId: 'product-1',
        data: null,
      );

      expect(state.revision, 0);
      expect(state.activeReconciliationId, isNull);
    });

    test('rejects malformed control revisions', () {
      expect(
        () => InventoryControlState.fromData(
          productId: 'product-1',
          data: {
            'productId': 'product-1',
            'revision': -1,
            'activeReconciliationId': null,
          },
        ),
        throwsStateError,
      );
    });
  });

  group('LotReconciliationApprovalPlan.validate', () {
    test('accepts an existing location explicitly included in the count', () {
      final existing = _stockSnapshot(
        location: 'A-01',
        quantity: 8,
        trackedQuantity: 3,
      );
      final plan = _approvalPlan(
        lines: [_line(lot: 'LOT-A', quantity: 5, location: 'A-01')],
        submittedSnapshots: {'A-01': existing},
        currentSnapshots: {'A-01': existing},
        stock: 5,
      );

      expect(plan.locationTotals, {'A-01': 5});
      expect(plan.locationAllocations['A-01'], {
        'locationCode': 'A-01',
        'locationName': 'Ubicación A-01',
        'quantityBefore': 8,
        'quantityAfter': 5,
        'trackedQuantityBefore': 3,
        'trackedQuantityAfter': 5,
      });
    });

    test('rejects an existing location omitted from the physical count', () {
      final existing = _stockSnapshot(
        location: 'A-01',
        quantity: 1,
        trackedQuantity: 0,
      );

      expect(
        () => _approvalPlan(
          lines: [_line(lot: 'LOT-B', quantity: 1, location: 'B-01')],
          submittedSnapshots: {'A-01': existing},
          currentSnapshots: {'A-01': existing},
        ),
        throwsA(
          isA<StateError>().having(
            (error) => error.message,
            'message',
            contains('A-01'),
          ),
        ),
      );
    });

    test('allows a verified new location without an old stock balance', () {
      final plan = _approvalPlan(
        lines: [_line(lot: 'LOT-A', quantity: 2, location: 'B-01')],
        submittedSnapshots: const {},
        currentSnapshots: const {},
        stock: 2,
      );

      expect(plan.locationAllocations['B-01'], {
        'locationCode': 'B-01',
        'locationName': 'Ubicación B-01',
        'quantityBefore': 0,
        'quantityAfter': 2,
        'trackedQuantityBefore': 0,
        'trackedQuantityAfter': 2,
      });
    });

    test('rejects approval if any lot balance already exists', () {
      final stock = _stockSnapshot(
        location: 'A-01',
        quantity: 1,
        trackedQuantity: 0,
      );

      expect(
        () => _approvalPlan(
          lines: [_line(lot: 'LOT-A', quantity: 1, location: 'A-01')],
          submittedSnapshots: {'A-01': stock},
          currentSnapshots: {'A-01': stock},
          existingLotBalanceIds: const ['existing-balance'],
        ),
        throwsStateError,
      );
    });

    test('rejects a pending request created without location snapshots', () {
      final request = _request(
        stock: 1,
        lines: [_line(lot: 'LOT-A', quantity: 1, location: 'A-01')],
        hasSnapshots: false,
      );

      expect(
        () => LotReconciliationApprovalPlan.validate(
          request: request,
          currentProductStock: 1,
          currentInventoryRevision: 3,
          currentStockSnapshots: const {},
          existingLotBalanceIds: const [],
        ),
        throwsStateError,
      );
    });

    test('rejects a location balance whose counters cannot be verified', () {
      expect(
        () => LotReconciliationStockSnapshot.fromDocument(
          documentId: 'A-01_product-1',
          productId: 'product-1',
          data: {
            'locationId': 'A-01',
            'locationCode': 'A-01',
            'locationName': 'Ubicación A-01',
            'productId': 'product-1',
            'quantity': 2,
          },
        ),
        throwsStateError,
      );
    });

    test('records both previous and physically counted quantities', () {
      final old = _stockSnapshot(
        location: 'A-01',
        quantity: 9,
        trackedQuantity: 2,
      );
      final plan = _approvalPlan(
        lines: [_line(lot: 'LOT-A', quantity: 6, location: 'A-01')],
        submittedSnapshots: {'A-01': old},
        currentSnapshots: {'A-01': old},
        stock: 6,
      );

      expect(plan.locationAllocations['A-01']?['quantityBefore'], 9);
      expect(plan.locationAllocations['A-01']?['quantityAfter'], 6);
      expect(plan.locationAllocations['A-01']?['trackedQuantityBefore'], 2);
      expect(plan.locationAllocations['A-01']?['trackedQuantityAfter'], 6);
    });

    test('rejects a product stock different from the submitted snapshot', () {
      final request = _request(
        stock: 4,
        lines: [_line(lot: 'LOT-A', quantity: 4, location: 'A-01')],
      );

      expect(
        () => LotReconciliationApprovalPlan.validate(
          request: request,
          currentProductStock: 5,
          currentInventoryRevision: 3,
          currentStockSnapshots: const {},
          existingLotBalanceIds: const [],
        ),
        throwsStateError,
      );
    });

    test('rejects changed revisions and changed location balances', () {
      final submitted = _stockSnapshot(
        location: 'A-01',
        quantity: 1,
        trackedQuantity: 0,
      );
      final changed = _stockSnapshot(
        location: 'A-01',
        quantity: 2,
        trackedQuantity: 0,
      );
      final request = _request(
        stock: 1,
        lines: [_line(lot: 'LOT-A', quantity: 1, location: 'A-01')],
        snapshots: {'A-01': submitted},
      );

      expect(
        () => LotReconciliationApprovalPlan.validate(
          request: request,
          currentProductStock: 1,
          currentInventoryRevision: 4,
          currentStockSnapshots: {'A-01': submitted},
          existingLotBalanceIds: const [],
        ),
        throwsStateError,
      );
      expect(
        () => LotReconciliationApprovalPlan.validate(
          request: request,
          currentProductStock: 1,
          currentInventoryRevision: 3,
          currentStockSnapshots: {'A-01': changed},
          existingLotBalanceIds: const [],
        ),
        throwsStateError,
      );
    });

    test('a failed approval precondition does not mutate stored snapshots', () {
      final snapshot = _stockSnapshot(
        location: 'A-01',
        quantity: 3,
        trackedQuantity: 1,
      );
      final before = Map<String, Object?>.from(snapshot.fields);

      expect(
        () => _approvalPlan(
          lines: [_line(lot: 'LOT-A', quantity: 3, location: 'A-01')],
          submittedSnapshots: {'A-01': snapshot},
          currentSnapshots: {'A-01': snapshot},
          existingLotBalanceIds: const ['appeared-during-review'],
          stock: 3,
        ),
        throwsStateError,
      );
      expect(snapshot.fields, before);
    });

    test('service rejects an approval request from an unauthorized role', () {
      final service = LotReconciliationService(
        user: _UnauthorizedUser(),
        displayName: 'Usuario',
        actorRole: 'Caja',
      );
      final request = _request(
        stock: 1,
        lines: [_line(lot: 'LOT-A', quantity: 1, location: 'A-01')],
      );

      expect(
        () => service.decide(request: request, approved: true, reason: ''),
        throwsStateError,
      );
    });

    test(
      'keeps the approved aggregate stock equal to the original snapshot',
      () {
        final plan = _approvalPlan(
          lines: [_line(lot: 'LOT-A', quantity: 4, location: 'A-01')],
          submittedSnapshots: const {},
          currentSnapshots: const {},
          stock: 4,
        );

        expect(plan.stockBefore, 4);
      },
    );
  });
}

class _UnauthorizedUser implements User {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

LotReconciliationLine _line({
  required String lot,
  required int quantity,
  required String location,
  DateTime? expirationDate,
}) => LotReconciliationLine(
  lotCode: lot,
  quantity: quantity,
  locationId: location,
  locationCode: location,
  locationName: 'Ubicación $location',
  expirationDate: expirationDate,
);

LotReconciliationStockSnapshot _stockSnapshot({
  required String location,
  required int quantity,
  required int trackedQuantity,
}) => LotReconciliationStockSnapshot.fromDocument(
  documentId: '${location}_product-1',
  productId: 'product-1',
  data: {
    'locationId': location,
    'locationCode': location,
    'locationName': 'Ubicación $location',
    'productId': 'product-1',
    'productName': 'Producto',
    'sku': 'SKU-1',
    'quantity': quantity,
    'trackedQuantity': trackedQuantity,
  },
);

LotReconciliationApprovalPlan _approvalPlan({
  required List<LotReconciliationLine> lines,
  required Map<String, LotReconciliationStockSnapshot> submittedSnapshots,
  required Map<String, LotReconciliationStockSnapshot> currentSnapshots,
  Iterable<String> existingLotBalanceIds = const [],
  int stock = 1,
}) => LotReconciliationApprovalPlan.validate(
  request: _request(stock: stock, lines: lines, snapshots: submittedSnapshots),
  currentProductStock: stock,
  currentInventoryRevision: 3,
  currentStockSnapshots: currentSnapshots,
  existingLotBalanceIds: existingLotBalanceIds,
);

LotReconciliationRequest _request({
  required int stock,
  required List<LotReconciliationLine> lines,
  Map<String, LotReconciliationStockSnapshot> snapshots = const {},
  bool hasSnapshots = true,
}) {
  final draft = LotReconciliationDraft.validate(
    productStock: stock,
    lines: lines,
  );
  return LotReconciliationRequest(
    id: 'reconciliation-1',
    productId: 'product-1',
    productName: 'Producto',
    sku: 'SKU-1',
    stockSnapshot: stock,
    inventoryRevision: 3,
    totalQuantity: draft.totalQuantity,
    locationTotals: draft.locationTotals,
    lines: lines,
    status: 'pending',
    createdBy: 'aisle-user',
    createdByName: 'Pasillo',
    createdAt: DateTime(2026, 12, 5),
    locationStockSnapshots: snapshots,
    hasLocationStockSnapshots: hasSnapshots,
  );
}
