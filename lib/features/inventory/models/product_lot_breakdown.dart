import '../../../core/models/product.dart';
import '../../warehouse/models/warehouse_models.dart';

enum ProductLotBreakdownStatus { notRegistered, consistent, inconsistent }

class ProductLotBreakdown {
  const ProductLotBreakdown({
    required this.status,
    required this.lots,
    required this.locations,
    required this.trackedQuantity,
    required this.unassignedQuantity,
    this.issue,
  });

  final ProductLotBreakdownStatus status;
  final List<WarehouseLotBalance> lots;
  final List<WarehouseStock> locations;
  final int? trackedQuantity;
  final int? unassignedQuantity;
  final String? issue;

  factory ProductLotBreakdown.fromSources({
    required Product product,
    required Iterable<WarehouseStock> warehouseStocks,
    required WarehouseLotBalanceScan lotScan,
  }) {
    final locations =
        warehouseStocks.where((stock) => stock.productId == product.id).toList()
          ..sort((a, b) => a.locationCode.compareTo(b.locationCode));
    final lots =
        lotScan.balances
            .where((balance) => balance.productId == product.id)
            .toList()
          ..sort((a, b) {
            final firstExpiration = a.expirationDate;
            final secondExpiration = b.expirationDate;
            final byExpiration = firstExpiration == null
                ? (secondExpiration == null ? 0 : 1)
                : secondExpiration == null
                ? -1
                : firstExpiration.compareTo(secondExpiration);
            if (byExpiration != 0) return byExpiration;
            final byLocation = a.locationCode.compareTo(b.locationCode);
            return byLocation != 0
                ? byLocation
                : a.lotCode.compareTo(b.lotCode);
          });
    final lotIssues = lotScan.issues
        .where((issue) => issue.productId == product.id)
        .toList();
    final lotIssue = lotIssues.isEmpty ? null : lotIssues.first;
    if (lotIssue != null) {
      return ProductLotBreakdown(
        status: ProductLotBreakdownStatus.inconsistent,
        lots: List.unmodifiable(lots),
        locations: List.unmodifiable(locations),
        trackedQuantity: null,
        unassignedQuantity: null,
        issue: lotIssue.message,
      );
    }

    final lotTotals = <String, int>{};
    for (final lot in lots) {
      lotTotals.update(
        lot.locationId,
        (quantity) => quantity + lot.remainingQuantity,
        ifAbsent: () => lot.remainingQuantity,
      );
    }
    final locationTracked = <String, int>{};
    var locatedQuantity = 0;
    var locatedTrackedQuantity = 0;
    final hasInvalidLocation = locations.any(
      (location) => !location.hasConsistentTracking,
    );
    for (final location in locations) {
      locatedQuantity += location.quantity;
      locatedTrackedQuantity += location.trackedQuantity;
      locationTracked.update(
        location.locationId,
        (quantity) => quantity + location.trackedQuantity,
        ifAbsent: () => location.trackedQuantity,
      );
    }
    final lotQuantity = lots.fold<int>(
      0,
      (total, lot) => total + lot.remainingQuantity,
    );
    final lotLocationIds = <String>{...lotTotals.keys, ...locationTracked.keys};
    final locationsDisagree = lotLocationIds.any(
      (locationId) =>
          (lotTotals[locationId] ?? 0) != (locationTracked[locationId] ?? 0),
    );

    if (product.lotTrackedStock == null && lots.isEmpty) {
      if (hasInvalidLocation ||
          locatedTrackedQuantity > 0 ||
          locatedQuantity > product.stock) {
        return ProductLotBreakdown(
          status: ProductLotBreakdownStatus.inconsistent,
          lots: List.unmodifiable(lots),
          locations: List.unmodifiable(locations),
          trackedQuantity: null,
          unassignedQuantity: null,
          issue: hasInvalidLocation
              ? 'Hay una existencia por ubicación con cantidades inválidas.'
              : locatedTrackedQuantity > 0
              ? 'Las ubicaciones registran cantidades por lote, pero no hay '
                    'balances de lote asociados.'
              : 'El total de ubicaciones supera el stock agregado.',
        );
      }
      return ProductLotBreakdown(
        status: ProductLotBreakdownStatus.notRegistered,
        lots: List.unmodifiable(lots),
        locations: List.unmodifiable(locations),
        trackedQuantity: null,
        unassignedQuantity: null,
      );
    }

    final trackedQuantity = product.lotTrackedStock ?? lotQuantity;
    final issue =
        trackedQuantity < 0 ||
            trackedQuantity > product.stock ||
            locatedQuantity > product.stock ||
            hasInvalidLocation ||
            locatedTrackedQuantity != trackedQuantity ||
            lotQuantity != trackedQuantity ||
            locationsDisagree
        ? 'El stock agregado, las ubicaciones y los balances de lotes no '
              'coinciden.'
        : null;
    return ProductLotBreakdown(
      status: issue == null
          ? ProductLotBreakdownStatus.consistent
          : ProductLotBreakdownStatus.inconsistent,
      lots: List.unmodifiable(lots),
      locations: List.unmodifiable(locations),
      trackedQuantity: issue == null ? trackedQuantity : null,
      unassignedQuantity: issue == null
          ? product.stock - trackedQuantity
          : null,
      issue: issue,
    );
  }
}
