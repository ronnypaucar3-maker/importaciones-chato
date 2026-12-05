import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/core/models/product.dart';
import 'package:flutter_application_1/features/inventory/models/product_lot_breakdown.dart';
import 'package:flutter_application_1/features/warehouse/models/warehouse_models.dart';

void main() {
  Product product({int stock = 15, int? lotTrackedStock}) => Product(
    id: 'product-1',
    sku: 'SKU-1',
    name: 'Producto de prueba',
    description: '',
    category: 'General',
    price: 1,
    stock: stock,
    minStock: 0,
    lotTrackedStock: lotTrackedStock,
    maxStock: null,
    active: true,
  );

  WarehouseStock location({
    required String id,
    required int quantity,
    required int tracked,
  }) => WarehouseStock(
    locationId: id,
    locationCode: id,
    locationName: 'Almacén $id',
    productId: 'product-1',
    productName: 'Producto de prueba',
    sku: 'SKU-1',
    quantity: quantity,
    trackedQuantity: tracked,
  );

  WarehouseLotBalance lot({
    required String receiptId,
    required String locationId,
    required int quantity,
  }) => WarehouseLotBalance(
    id: '${receiptId}__$locationId',
    receiptId: receiptId,
    productId: 'product-1',
    productName: 'Producto de prueba',
    sku: 'SKU-1',
    lotCode: 'LOTE-$receiptId',
    expirationDate: DateTime(2027, 1, 1),
    locationId: locationId,
    locationCode: locationId,
    locationName: 'Almacén $locationId',
    remainingQuantity: quantity,
  );

  group('ProductLotBreakdown', () {
    test('preserves historical stock when no lot/location breakdown exists',
        () {
      final result = ProductLotBreakdown.fromSources(
        product: product(stock: 40),
        warehouseStocks: const [],
        lotScan: const WarehouseLotBalanceScan(balances: [], issues: []),
      );

      expect(result.status, ProductLotBreakdownStatus.notRegistered);
      expect(result.trackedQuantity, isNull);
      expect(result.unassignedQuantity, isNull);
      expect(result.lots, isEmpty);
      expect(result.locations, isEmpty);
    });

    test('flags historical location totals greater than aggregate stock', () {
      final result = ProductLotBreakdown.fromSources(
        product: product(stock: 40),
        warehouseStocks: [
          location(id: 'WH1', quantity: 41, tracked: 0),
        ],
        lotScan: const WarehouseLotBalanceScan(balances: [], issues: []),
      );

      expect(result.status, ProductLotBreakdownStatus.inconsistent);
      expect(result.issue, contains('supera el stock agregado'));
    });

    test('shows lot and location totals across multiple locations', () {
      final result = ProductLotBreakdown.fromSources(
        product: product(lotTrackedStock: 6),
        warehouseStocks: [
          location(id: 'WH1', quantity: 6, tracked: 4),
          location(id: 'WH2', quantity: 5, tracked: 2),
        ],
        lotScan: WarehouseLotBalanceScan(
          balances: [
            lot(receiptId: 'R1', locationId: 'WH1', quantity: 2),
            lot(receiptId: 'R2', locationId: 'WH1', quantity: 2),
            lot(receiptId: 'R3', locationId: 'WH2', quantity: 2),
          ],
          issues: const [],
        ),
      );

      expect(result.status, ProductLotBreakdownStatus.consistent);
      expect(result.trackedQuantity, 6);
      expect(result.unassignedQuantity, 9);
      expect(result.lots, hasLength(3));
      expect(result.locations.map((stock) => stock.locationId), [
        'WH1',
        'WH2',
      ]);
    });

    test('does not present discrepant location and lot balances as valid', () {
      final result = ProductLotBreakdown.fromSources(
        product: product(lotTrackedStock: 5),
        warehouseStocks: [
          location(id: 'WH1', quantity: 7, tracked: 5),
        ],
        lotScan: WarehouseLotBalanceScan(
          balances: [lot(receiptId: 'R1', locationId: 'WH1', quantity: 4)],
          issues: const [],
        ),
      );

      expect(result.status, ProductLotBreakdownStatus.inconsistent);
      expect(result.trackedQuantity, isNull);
      expect(result.unassignedQuantity, isNull);
      expect(result.issue, isNotNull);
    });

    test('surfaces malformed balances reported for the product', () {
      final result = ProductLotBreakdown.fromSources(
        product: product(lotTrackedStock: 0),
        warehouseStocks: const [],
        lotScan: const WarehouseLotBalanceScan(
          balances: [],
          issues: [
            WarehouseLotBalanceIssue(
              documentId: 'bad-balance',
              productId: 'product-1',
              message: 'Cantidad de lote inválida',
            ),
          ],
        ),
      );

      expect(result.status, ProductLotBreakdownStatus.inconsistent);
      expect(result.issue, 'Cantidad de lote inválida');
    });
  });
}
