class PurchaseLedgerEntry {
  const PurchaseLedgerEntry({
    required this.id,
    required this.data,
    required this.unitCost,
    required this.total,
  });

  final String id;
  final Map<String, dynamic> data;
  final double unitCost;
  final double total;
}
