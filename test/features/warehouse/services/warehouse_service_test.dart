import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/warehouse/models/warehouse_models.dart';
import 'package:flutter_application_1/features/warehouse/services/warehouse_service.dart';

void main() {
  group('WarehouseReceipt', () {
    test('keeps internal id separate from delivery document and lot code', () {
      final receipt = WarehouseReceipt.fromData(
        id: 'internal-receipt-id',
        data: {
          'deliveryDocument': 'GR-000045',
          'orderNumber': 'OC-2026-IZMJSUXR',
          'productName': 'Ayudin',
          'quantity': 13,
          'lotCode': 'LC-2655',
          'expirationDate': Timestamp.fromDate(DateTime(2026, 12, 8)),
          'locationCode': 'A-03',
          'locationName': 'Estante 3',
          'actorName': 'Operador',
          'receivedAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
        },
      );

      expect(receipt.id, 'internal-receipt-id');
      expect(receipt.deliveryDocument, 'GR-000045');
      expect(receipt.lotCode, 'LC-2655');
    });
  });

  group('WarehouseService.nextReceivedDeliveryDocuments', () {
    test('allows one guide on different orders and appends new guides', () {
      final firstOrder = WarehouseService.nextReceivedDeliveryDocuments(
        existing: null,
        deliveryDocument: 'GR-000045',
      );
      final secondOrder = WarehouseService.nextReceivedDeliveryDocuments(
        existing: null,
        deliveryDocument: 'GR-000045',
      );

      expect(firstOrder, ['GR-000045']);
      expect(secondOrder, ['GR-000045']);
      expect(
        WarehouseService.nextReceivedDeliveryDocuments(
          existing: firstOrder,
          deliveryDocument: 'GR-000046',
        ),
        ['GR-000045', 'GR-000046'],
      );
    });

    test('rejects duplicate guides and malformed historical data', () {
      expect(
        () => WarehouseService.nextReceivedDeliveryDocuments(
          existing: ['GR-000045'],
          deliveryDocument: 'GR-000045',
        ),
        throwsA(isA<StateError>()),
      );
      expect(
        () => WarehouseService.nextReceivedDeliveryDocuments(
          existing: null,
          deliveryDocument: 'GR-000045',
          lastReceiptId: 'GR-000045',
        ),
        throwsA(isA<StateError>()),
      );
      expect(
        () => WarehouseService.nextReceivedDeliveryDocuments(
          existing: ['GR-000045', 12],
          deliveryDocument: 'GR-000046',
        ),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('warehouse balance validation', () {
    test('rejects missing and malformed location quantities', () {
      expect(
        () => WarehouseStock.fromData(
          id: 'WH1_product-1',
          data: {
            'locationId': 'WH1',
            'productId': 'product-1',
            'locationCode': 'WH1',
            'locationName': 'Almacén',
            'productName': 'Producto',
            'sku': 'SKU-1',
          },
        ),
        throwsA(isA<StateError>()),
      );
      expect(
        () => WarehouseStock.fromData(
          id: 'WH1_product-1',
          data: {
            'locationId': 'WH1',
            'productId': 'product-1',
            'locationCode': 'WH1',
            'locationName': 'Almacén',
            'productName': 'Producto',
            'sku': 'SKU-1',
            'quantity': 4,
          },
        ),
        throwsA(isA<StateError>()),
      );
      expect(
        () => WarehouseStock.fromData(
          id: 'WH1_product-1',
          data: {
            'locationId': 'WH1',
            'productId': 'product-1',
            'locationCode': 'WH1',
            'locationName': 'Almacén',
            'productName': 'Producto',
            'sku': 'SKU-1',
            'quantity': 4,
            'trackedQuantity': '3',
          },
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects lot balances without a valid expiration timestamp', () {
      expect(
        () => WarehouseLotBalance.fromData(
          id: 'receipt-1__WH1',
          data: {
            'receiptId': 'receipt-1',
            'productId': 'product-1',
            'productName': 'Producto',
            'sku': 'SKU-1',
            'lotCode': 'LOT-1',
            'locationId': 'WH1',
            'locationCode': 'WH1',
            'locationName': 'Almacén',
            'remainingQuantity': 4,
          },
        ),
        throwsA(isA<StateError>()),
      );
      final balance = WarehouseLotBalance.fromData(
        id: 'receipt-1__WH1',
        data: {
          'receiptId': 'receipt-1',
          'productId': 'product-1',
          'productName': 'Producto',
          'sku': 'SKU-1',
          'lotCode': 'LOT-1',
          'expirationDate': Timestamp.fromDate(DateTime(2026, 12, 31)),
          'locationId': 'WH1',
          'locationCode': 'WH1',
          'locationName': 'Almacén',
          'remainingQuantity': 4,
        },
      );
      expect(balance.remainingQuantity, 4);
    });
  });

  group('WarehouseService.expirationDateForFirestore', () {
    final now = DateTime(2026, 11, 25, 10, 17);

    test('allows today and stores the end of its local calendar day', () {
      expect(
        WarehouseService.expirationDateForFirestore(
          DateTime(2026, 11, 25),
          now: now,
        ),
        DateTime(2026, 11, 25, 23, 59, 59, 999, 999),
      );
    });

    test('rejects dates before today', () {
      expect(
        () => WarehouseService.expirationDateForFirestore(
          DateTime(2026, 11, 24),
          now: now,
        ),
        throwsA(isA<ArgumentError>()),
      );
    });
  });

  group('warehouse lot balances', () {
    final receivedAt = DateTime(2026, 1, 1);

    WarehouseLotBalance lot({
      required String id,
      required DateTime expirationDate,
      required int remainingQuantity,
    }) {
      return WarehouseLotBalance(
        id: id,
        receiptId: 'receipt-$id',
        productId: 'product-1',
        productName: 'Producto',
        sku: 'SKU-1',
        lotCode: 'LOT-$id',
        expirationDate: expirationDate,
        locationId: 'WH1',
        locationCode: 'WH1',
        locationName: 'Almacén',
        remainingQuantity: remainingQuantity,
      );
    }

    test('receipt quantity becomes the initial remaining lot quantity', () {
      final balance = WarehouseLotBalance.fromReceipt(
        receiptId: 'receipt-1',
        productId: 'product-1',
        productName: 'Producto',
        sku: 'SKU-1',
        lotCode: 'LOT-1',
        expirationDate: receivedAt.add(const Duration(days: 90)),
        locationId: 'WH1',
        locationCode: 'WH1',
        locationName: 'Almacén',
        receivedQuantity: 8,
      );

      expect(balance.remainingQuantity, 8);
      expect(balance.id, 'receipt-1__WH1');
      expect(
        () => WarehouseLotBalance.fromReceipt(
          receiptId: 'receipt-2',
          productId: 'product-1',
          productName: 'Producto',
          sku: 'SKU-1',
          lotCode: 'LOT-2',
          expirationDate: receivedAt,
          locationId: 'WH1',
          locationCode: 'WH1',
          locationName: 'Almacén',
          receivedQuantity: 0,
        ),
        throwsArgumentError,
      );
    });

    test(
      'transfer moves only the requested quantity without changing total',
      () {
        final receiptBalance = WarehouseLotBalance.fromReceipt(
          receiptId: 'receipt-1',
          productId: 'product-1',
          productName: 'Producto',
          sku: 'SKU-1',
          lotCode: 'LOT-1',
          expirationDate: receivedAt.add(const Duration(days: 90)),
          locationId: 'WH1',
          locationCode: 'WH1',
          locationName: 'Almacén',
          receivedQuantity: 8,
        );
        final moved = WarehouseService.transferLotQuantities(
          sourceRemaining: receiptBalance.remainingQuantity,
          destinationRemaining: 0,
          quantity: 3,
        );

        expect(moved.sourceAfter, 5);
        expect(moved.destinationAfter, 3);
        expect(moved.sourceAfter + moved.destinationAfter, 8);
      },
    );

    test(
      'selects one available lot by earliest expiry, not a split balance',
      () {
        final lots = [
          lot(
            id: 'later',
            expirationDate: receivedAt.add(const Duration(days: 40)),
            remainingQuantity: 4,
          ),
          lot(
            id: 'earlier',
            expirationDate: receivedAt.add(const Duration(days: 20)),
            remainingQuantity: 2,
          ),
        ];

        expect(
          WarehouseService.selectLotForTransfer(
            balances: lots,
            quantity: 3,
          )?.id,
          'later',
        );
        expect(
          WarehouseService.selectLotForTransfer(balances: lots, quantity: 5),
          isNull,
        );
      },
    );

    test(
      'expiry list uses remaining quantities and excludes zero balances',
      () {
        final now = DateTime(2026, 2, 1);
        final expiring = WarehouseService.filterExpiringLots(
          [
            lot(
              id: 'expired',
              expirationDate: now.subtract(const Duration(days: 1)),
              remainingQuantity: 2,
            ),
            lot(
              id: 'soon',
              expirationDate: now.add(const Duration(days: 10)),
              remainingQuantity: 5,
            ),
            lot(
              id: 'empty',
              expirationDate: now.add(const Duration(days: 2)),
              remainingQuantity: 0,
            ),
            lot(
              id: 'later',
              expirationDate: now.add(const Duration(days: 40)),
              remainingQuantity: 7,
            ),
          ],
          now: now,
          daysAhead: 30,
        );

        expect(expiring.map((balance) => balance.id), ['expired', 'soon']);
        expect(expiring.map((balance) => balance.remainingQuantity), [2, 5]);
      },
    );

    test('scan reports invalid lot documents omitted by expiry filtering', () {
      final scan = WarehouseService.scanLotBalances([
        MapEntry('receipt-invalid__WH1', {
          'receiptId': 'receipt-invalid',
          'productId': 'product-1',
          'locationId': 'WH1',
          'remainingQuantity': 4,
        }),
      ]);

      expect(scan.balances, isEmpty);
      expect(scan.issues, hasLength(1));
      expect(scan.issues.single.documentId, 'receipt-invalid__WH1');
      expect(scan.issues.single.productId, 'product-1');
    });

    test(
      'legacy aggregate stock stays unassigned and invalid counters fail',
      () {
        expect(
          WarehouseService.unassignedQuantity(
            aggregateQuantity: 12,
            trackedQuantity: 0,
          ),
          12,
        );
        expect(
          WarehouseService.unassignedQuantity(
            aggregateQuantity: 12,
            trackedQuantity: 7,
          ),
          5,
        );
        expect(
          () => WarehouseService.unassignedQuantity(
            aggregateQuantity: 6,
            trackedQuantity: 7,
          ),
          throwsStateError,
        );
      },
    );

    test('explicit zero tracked stock remains unassigned', () {
      const stock = WarehouseStock(
        locationId: 'WH1',
        locationCode: 'WH1',
        locationName: 'Almacén',
        productId: 'product-1',
        productName: 'Producto',
        sku: 'SKU-1',
        quantity: 12,
        trackedQuantity: 0,
      );

      expect(stock.hasConsistentTracking, isTrue);
      expect(stock.trackedQuantity, 0);
      expect(stock.unassignedQuantity, 12);
    });
  });
}
