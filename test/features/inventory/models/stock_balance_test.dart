import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/core/models/product.dart';
import 'package:flutter_application_1/features/inventory/models/stock_balance.dart';

void main() {
  StockLocationTotals locations(
    Map<String, ({int quantity, int tracked})> rows,
  ) {
    return StockLocationTotals.fromDocuments(
      rows.entries.map((entry) {
        final locationId = entry.key;
        return MapEntry('${locationId}_product-1', {
          'locationId': locationId,
          'locationCode': locationId,
          'productId': 'product-1',
          'quantity': entry.value.quantity,
          'trackedQuantity': entry.value.tracked,
        });
      }),
      productId: 'product-1',
    );
  }

  StockLotTotals lots(Map<String, int> byLocation) {
    return StockLotTotals(
      quantity: byLocation.values.fold(
        0,
        (total, quantity) => total + quantity,
      ),
      byLocation: byLocation,
    );
  }

  group('StockBalancePlan', () {
    test('positive adjustment increases only unassigned stock', () {
      final locationBalances = locations({'WH1': (quantity: 7, tracked: 4)});
      final lotBalances = lots({'WH1': 4});

      final plan = StockBalancePlan.calculate(
        stockBefore: 10,
        lotTrackedStock: 4,
        locationTotals: locationBalances,
        lotTotals: lotBalances,
        stockAfter: 13,
      );

      expect(plan.unassignedBefore, 6);
      expect(plan.unassignedAfter, 9);
      expect(plan.unlocatedAfter, 6);
      expect(plan.locationReductions, isEmpty);
      expect(lotBalances.quantity, 4);
      expect(lotBalances.byLocation, {'WH1': 4});
    });

    test('consumes unlocated stock first, then located unassigned stock', () {
      final plan = StockBalancePlan.calculate(
        stockBefore: 10,
        lotTrackedStock: 4,
        locationTotals: locations({
          'WH1': (quantity: 6, tracked: 2),
          'WH2': (quantity: 3, tracked: 2),
        }),
        lotTotals: lots({'WH1': 2, 'WH2': 2}),
        stockAfter: 7,
      );

      expect(plan.unlocatedConsumed, 1);
      expect(plan.locationReductions, {'WH1_product-1': 2});
      expect(plan.unassignedAfter, 3);
      expect(plan.locatedStockAfter, 7);
      expect(plan.unlocatedAfter, 0);
      expect(plan.lotTrackedStock, 4);
    });

    test('blocks reduction beyond all unassigned stock', () {
      expect(
        () => StockBalancePlan.calculate(
          stockBefore: 10,
          lotTrackedStock: 4,
          locationTotals: locations({'WH1': (quantity: 7, tracked: 4)}),
          lotTotals: lots({'WH1': 4}),
          stockAfter: 3,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('never changes a reconciled lot when reducing unassigned stock', () {
      final lotBalances = lots({'WH1': 2, 'WH2': 2});
      final beforeByLocation = Map<String, int>.of(lotBalances.byLocation);

      final plan = StockBalancePlan.calculate(
        stockBefore: 10,
        lotTrackedStock: 4,
        locationTotals: locations({
          'WH1': (quantity: 6, tracked: 2),
          'WH2': (quantity: 3, tracked: 2),
        }),
        lotTotals: lotBalances,
        stockAfter: 7,
      );

      expect(plan.lotTrackedStock, 4);
      expect(lotBalances.byLocation, beforeByLocation);
      expect(lotBalances.quantity, 4);
    });

    test('transfer preserves aggregate and reconciled quantities', () {
      final before = locations({
        'WH1': (quantity: 4, tracked: 4),
        'WH2': (quantity: 5, tracked: 2),
      });
      final after = locations({
        'WH1': (quantity: 3, tracked: 3),
        'WH2': (quantity: 6, tracked: 3),
      });

      final plan = StockBalancePlan.calculate(
        stockBefore: 9,
        lotTrackedStock: 6,
        locationTotals: after,
        lotTotals: lots({'WH1': 3, 'WH2': 3}),
        stockAfter: 9,
      );

      expect(after.quantity, before.quantity);
      expect(after.trackedQuantity, before.trackedQuantity);
      expect(plan.stockAfter, plan.stockBefore);
    });

    test('rejects discrepancies between aggregate, locations, and lots', () {
      expect(
        () => StockBalancePlan.calculate(
          stockBefore: 10,
          lotTrackedStock: 4,
          locationTotals: locations({'WH1': (quantity: 7, tracked: 4)}),
          lotTotals: lots({'WH1': 3}),
          stockAfter: 10,
        ),
        throwsA(isA<StateError>()),
      );
      expect(
        () => StockBalancePlan.calculate(
          stockBefore: 6,
          lotTrackedStock: 4,
          locationTotals: locations({'WH1': (quantity: 7, tracked: 4)}),
          lotTotals: lots({'WH1': 4}),
          stockAfter: 6,
        ),
        throwsA(isA<StateError>()),
      );
    });

    test('rejects equal lot totals assigned to the wrong locations', () {
      expect(
        () => StockBalancePlan.calculate(
          stockBefore: 10,
          lotTrackedStock: 4,
          locationTotals: locations({
            'WH1': (quantity: 6, tracked: 2),
            'WH2': (quantity: 4, tracked: 2),
          }),
          lotTotals: lots({'WH1': 1, 'WH2': 3}),
          stockAfter: 10,
        ),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('strict stock counters', () {
    test('rejects absent, malformed, and negative aggregate counters', () {
      expect(() => readStockCounter({}, 'stock'), throwsA(isA<StateError>()));
      expect(
        () => readStockCounter({'stock': '8'}, 'stock'),
        throwsA(isA<StateError>()),
      );
      expect(
        () => readStockCounter({'stock': -1}, 'stock'),
        throwsA(isA<StateError>()),
      );
    });

    test('Product.fromData rejects invalid and inconsistent counters', () {
      final valid = <String, dynamic>{
        'stock': 8,
        'lotTrackedStock': 3,
        'minStock': 1,
        'maxStock': 10,
      };
      expect(
        () => Product.fromData(id: 'product-1', data: {...valid, 'stock': -1}),
        throwsA(isA<StateError>()),
      );
      expect(
        () => Product.fromData(id: 'product-1', data: {'stock': 8}),
        throwsA(isA<StateError>()),
      );
      expect(
        () => Product.fromData(
          id: 'product-1',
          data: {...valid, 'lotTrackedStock': 9},
        ),
        throwsA(isA<StateError>()),
      );
      final withoutMaximum = Product.fromData(
        id: 'product-1',
        data: {...valid}..remove('maxStock'),
      );
      expect(withoutMaximum.maxStock, isNull);
      expect(
        () =>
            Product.fromData(id: 'product-1', data: {...valid, 'minStock': -1}),
        throwsA(isA<StateError>()),
      );
      final legacy = Product.fromData(
        id: 'legacy-product',
        data: {'stock': 8, 'minStock': 1},
      );
      expect(legacy.lotTrackedStock, isNull);
      expect(legacy.maxStock, isNull);
      expect(legacy.hasConsistentLotTracking, isFalse);
      expect(legacy.hasLegacyLotTracking, isTrue);
      expect(legacy.canAttemptUnassignedMovement, isTrue);
      expect(legacy.unassignedStock, isNull);
      expect(
        () => Product.fromData(
          id: 'product-1',
          data: {...valid, 'lotTrackedStock': null},
        ),
        throwsA(isA<StateError>()),
      );
      expect(
        () => Product.fromData(
          id: 'product-1',
          data: {...valid, 'maxStock': '10'},
        ),
        throwsA(isA<StateError>()),
      );
    });

    test(
      'treats a missing historical counter as unassigned only when balances agree',
      () {
        final emptyLocations = locations({});
        final emptyLots = lots({});
        final tracked = resolveLotTrackedStock(
          productData: {'stock': 8},
          productId: 'legacy-product',
          locationTotals: emptyLocations,
          lotTotals: emptyLots,
        );

        expect(tracked, 0);
        final plan = StockBalancePlan.calculate(
          stockBefore: 8,
          lotTrackedStock: tracked,
          locationTotals: emptyLocations,
          lotTotals: emptyLots,
          stockAfter: 6,
        );
        expect(plan.unassignedBefore, 8);
        expect(plan.unlocatedConsumed, 2);
        expect(plan.locationReductions, isEmpty);
        final entryPlan = StockBalancePlan.calculate(
          stockBefore: 8,
          lotTrackedStock: tracked,
          locationTotals: emptyLocations,
          lotTotals: emptyLots,
          stockAfter: 11,
        );
        expect(entryPlan.unassignedAfter, 11);

        expect(
          resolveLotTrackedStock(
            productData: {'stock': 8},
            productId: 'legacy-product',
            locationTotals: locations({'WH1': (quantity: 5, tracked: 2)}),
            lotTotals: lots({'WH1': 2}),
          ),
          2,
        );
      },
    );

    test('rejects absent historical counters when balances disagree', () {
      expect(
        () => resolveLotTrackedStock(
          productData: {'stock': 8},
          productId: 'legacy-product',
          locationTotals: locations({'WH1': (quantity: 5, tracked: 2)}),
          lotTotals: lots({'WH1': 1}),
        ),
        throwsA(isA<StateError>()),
      );
        expect(
          () => resolveLotTrackedStock(
            productData: {'lotTrackedStock': null},
            productId: 'invalid-product',
            locationTotals: locations({}),
            lotTotals: lots({}),
          ),
          throwsA(isA<StateError>()),
        );
    });

    test(
      'rejects incomplete location balances instead of treating them as zero',
      () {
        expect(
          () => StockLocationTotals.fromDocuments([
            MapEntry('WH1_product-1', {
              'locationId': 'WH1',
              'locationCode': 'WH1',
              'productId': 'product-1',
              'quantity': 5,
            }),
          ], productId: 'product-1'),
          throwsA(isA<StateError>()),
        );
      },
    );

    test('rejects malformed lot remaining counters', () {
      expect(
        () => StockLotTotals.fromDocuments([
          MapEntry('receipt-1__WH1', {
            'receiptId': 'receipt-1',
            'productId': 'product-1',
            'locationId': 'WH1',
            'remainingQuantity': '4',
          }),
        ], productId: 'product-1'),
        throwsA(isA<StateError>()),
      );
    });
  });

  group('product catalog integrity', () {
    test('isolates invalid products without assigning fallback counters', () {
      final valid = <String, dynamic>{
        'stock': 8,
        'lotTrackedStock': 3,
        'minStock': 1,
        'maxStock': 10,
      };
      final catalog = ProductCatalog.fromEntries([
        MapEntry('product-valid', valid),
        MapEntry('legacy-product', {
          'name': 'Medias para adultos',
          'sku': '9058364589',
          'stock': 20,
          'minStock': 10,
        }),
        MapEntry('product-invalid', {
          'name': 'Producto con contador nulo',
          'stock': 20,
          'minStock': 10,
          'lotTrackedStock': null,
        }),
      ]);

      expect(catalog.products.map((product) => product.id), [
        'product-valid',
        'legacy-product',
      ]);
      expect(
        catalog.products
            .firstWhere((product) => product.id == 'product-valid')
            .lotTrackedStock,
        3,
      );
      expect(catalog.issues, hasLength(1));
      expect(catalog.issues.single.productId, 'product-invalid');
      expect(catalog.issues.single.field, 'lotTrackedStock');
      expect(catalog.issues.single.name, 'Producto con contador nulo');
      expect(catalog.legacyLotTrackingProducts.map((product) => product.id), [
        'legacy-product',
      ]);
      expect(catalog.issues.single.message, contains('ausente o inválido'));
    });
  });
}
