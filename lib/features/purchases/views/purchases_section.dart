part of '../../operations/views/operations_page.dart';

class _PurchasesPage extends StatelessWidget {
  const _PurchasesPage({
    required this.inventory,
    required this.warehouse,
    required this.workflow,
    required this.canViewCosts,
    required this.canCreateOrders,
  });

  final InventoryService inventory;
  final WarehouseService warehouse;
  final PurchaseWorkflowService workflow;
  final bool canViewCosts;
  final bool canCreateOrders;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PageHeading(
          eyebrow: 'ABASTECIMIENTO / ALMACÉN',
          title: 'Compras y recepción',
          subtitle: 'Registra mercadería recibida y actualiza existencias.',
        ),
        const SizedBox(height: 16),
        WarehouseManagementPanel(
          inventory: inventory,
          warehouse: warehouse,
          workflow: workflow,
          canCreateOrders: canCreateOrders,
          canManageLocations: canCreateOrders,
          canViewCosts: canViewCosts,
        ),
        const SizedBox(height: 16),
        if (canViewCosts)
          StreamBuilder<List<PurchaseLedgerEntry>>(
            stream: inventory.watchPurchases(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _ErrorCard(
                  message:
                      'No se pudieron cargar las compras: ${snapshot.error}',
                );
              }
              if (!snapshot.hasData) return const _LoadingCard();
              final purchases = snapshot.data!.toList()
                ..sort(
                  (a, b) =>
                      _timestamp(b.data['occurredAt'])
                          .compareTo(_timestamp(a.data['occurredAt'])),
                );
              if (purchases.isEmpty) {
                return const _EmptyCard(
                  message: 'Aún no se han registrado recepciones.',
                );
              }
              return Card(
                child: Column(
                  children: purchases.map((purchase) {
                    final data = purchase.data;
                    return ListTile(
                      leading: const Icon(
                        Icons.local_shipping_outlined,
                        color: _green,
                      ),
                      title: Text(data['productName'] as String? ?? 'Producto'),
                      subtitle: Text(
                        '${data['supplier'] ?? 'Proveedor sin nombre'} · '
                        '${data['quantity'] ?? 0} u. · '
                        '${data['reference'] ?? 'Sin referencia'}',
                      ),
                      trailing: Text(_money(purchase.total)),
                    );
                  }).toList(),
                ),
              );
            },
          ),
      ],
    );
  }
}
