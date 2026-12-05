part of '../../operations/views/operations_page.dart';

class _HistoryPage extends StatelessWidget {
  const _HistoryPage({
    required this.inventory,
    required this.showAllAccounts,
    required this.canViewCosts,
  });

  final InventoryService inventory;
  final bool showAllAccounts;
  final bool canViewCosts;

  @override
  Widget build(BuildContext context) {
    if (showAllAccounts) {
      return _ManagementHistoryPage(
        inventory: inventory,
        canViewCosts: canViewCosts,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _PageHeading(
          eyebrow: 'ACTIVIDAD / USUARIO',
          title: 'Mi historial',
          subtitle: 'Consulta los movimientos registrados por tu cuenta.',
        ),
        const SizedBox(height: 16),
        StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
          stream: inventory.watchMyMovements(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _ErrorCard(
                message: 'No se pudo cargar tu historial: ${snapshot.error}',
              );
            }
            if (!snapshot.hasData) return const _LoadingCard();
            final movements = snapshot.data!.toList()
              ..sort(
                (a, b) =>
                    _timestamp(b.data()['occurredAt'])
                        .compareTo(_timestamp(a.data()['occurredAt'])),
              );
            if (movements.isEmpty) {
              return const _EmptyCard(
                message: 'Todavía no tienes operaciones registradas.',
              );
            }
            return Card(
              child: Column(
                children: movements.map((movement) {
                  final data = movement.data();
                  final type = data['type'] as String? ?? '';
                  final label = switch (type) {
                    'sale' => 'Salida de stock',
                    'entry' => 'Entrada de stock',
                    'exit' => 'Salida de stock',
                    'adjustment' => 'Ajuste de inventario',
                    'purchase' => 'Compra recibida',
                    _ => 'Movimiento',
                  };
                  final rawTimestamp = data['occurredAt'];
                  final date = rawTimestamp is Timestamp
                      ? _formatDateTime(rawTimestamp.toDate())
                      : 'Registrando…';
                  final before = (data['beforeStock'] as num?)?.toInt() ?? 0;
                  final after = (data['afterStock'] as num?)?.toInt() ?? 0;
                  return ListTile(
                    leading: Icon(
                      type == 'sale' || type == 'exit'
                          ? Icons.south_west
                          : Icons.north_east,
                      color: type == 'sale' || type == 'exit'
                          ? const Color(0xFF88620B)
                          : _green,
                    ),
                    title: Text(
                      '$label · ${data['productName'] ?? 'Producto'}',
                    ),
                    subtitle: Text(
                      '${data['reason'] ?? ''} · $date · $before → $after u.',
                    ),
                    trailing: Text(
                      '${data['quantity'] ?? 0} u.',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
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

class _ManagementHistoryPage extends StatelessWidget {
  const _ManagementHistoryPage({
    required this.inventory,
    required this.canViewCosts,
  });

  final InventoryService inventory;
  final bool canViewCosts;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _PageHeading(
          eyebrow: 'ACTIVIDAD / ADMINISTRACIÓN',
          title: 'Historial de todas las cuentas',
          subtitle: 'Inventario, compras y gestión de usuarios.',
        ),
        const SizedBox(height: 16),
        StreamBuilder<List<ManagementHistoryEntry>>(
          stream: inventory.watchManagementHistory(
            includePurchaseCosts: canViewCosts,
          ),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _ErrorCard(
                message:
                    'No se pudo cargar el historial completo: ${snapshot.error}',
              );
            }
            if (!snapshot.hasData) return const _LoadingCard();
            final entries = snapshot.data!;
            if (entries.isEmpty) {
              return const _EmptyCard(
                message: 'Todavía no hay actividad registrada en las cuentas.',
              );
            }
            return Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var index = 0; index < entries.length; index++) ...[
                    if (index > 0) const Divider(height: 1, indent: 64),
                    _ManagementHistoryTile(
                      entry: entries[index],
                      onTap: () => _openEntry(context, entries[index]),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Future<void> _openEntry(
    BuildContext context,
    ManagementHistoryEntry entry,
  ) async {
    final data = entry.data;
    final details = switch (entry.type) {
      'movement' => [
        _historyDetail(
          'Producto',
          '${data['productName'] ?? 'Producto'} · ${data['sku'] ?? ''}',
        ),
        _historyDetail('Operación', _movementTitle(data['type'] as String?)),
        _historyDetail('Cantidad', '${data['quantity'] ?? 0} unidades'),
        _historyDetail(
          'Stock',
          '${data['beforeStock'] ?? 0} → ${data['afterStock'] ?? 0} unidades',
        ),
        _historyDetail('Motivo', data['reason'] as String? ?? 'Sin detalle'),
        _historyDetail(
          'Realizado por',
          data['actorName'] as String? ?? 'No disponible',
        ),
        _historyDetail('UID', data['actorUid'] as String? ?? 'No disponible'),
        _historyDetail('Fecha', _historyDate(entry.occurredAt)),
      ],
      'purchase' => [
        _historyDetail(
          'Producto',
          '${data['productName'] ?? 'Producto'} · ${data['sku'] ?? ''}',
        ),
        _historyDetail('Cantidad', '${data['quantity'] ?? 0} unidades'),
        _historyDetail('Costo unitario', _money(_double(data['unitCost']))),
        _historyDetail('Total', _money(_double(data['total']))),
        _historyDetail(
          'Proveedor',
          data['supplier'] as String? ?? 'No indicado',
        ),
        _historyDetail(
          'Referencia',
          data['reference'] as String? ?? 'No indicada',
        ),
        _historyDetail(
          'Registrado por',
          data['createdByName'] as String? ?? 'No disponible',
        ),
        _historyDetail('UID', data['createdBy'] as String? ?? 'No disponible'),
        _historyDetail('Fecha', _historyDate(entry.occurredAt)),
      ],
      'transfer' => [
        _historyDetail(
          'Producto',
          '${data['productName'] ?? 'Producto'} · ${data['sku'] ?? ''}',
        ),
        _historyDetail('Cantidad', '${data['quantity'] ?? 0} unidades'),
        _historyDetail(
          'Origen',
          '${data['fromLocationCode'] ?? ''} · '
              '${data['fromLocationName'] ?? ''}',
        ),
        _historyDetail(
          'Destino',
          '${data['toLocationCode'] ?? ''} · '
              '${data['toLocationName'] ?? ''}',
        ),
        _historyDetail(
          'Realizado por',
          data['actorName'] as String? ?? 'No disponible',
        ),
        _historyDetail('UID', data['actorUid'] as String? ?? 'No disponible'),
        _historyDetail('Fecha', _historyDate(entry.occurredAt)),
      ],
      'account' => [
        _historyDetail('Acción', _accountAction(data['action'] as String?)),
        _historyDetail(
          'Realizado por',
          data['actorEmail'] as String? ?? 'No disponible',
        ),
        _historyDetail(
          'Cuenta afectada',
          data['targetUid'] as String? ?? 'No disponible',
        ),
        _historyDetail('Rol', data['targetRole'] as String? ?? 'No disponible'),
        _historyDetail('Fecha', _historyDate(entry.occurredAt)),
      ],
      _ => [_historyDetail('Fecha', _historyDate(entry.occurredAt))],
    };

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_historyTitle(entry)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: details,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
  }
}

class _ManagementHistoryTile extends StatelessWidget {
  const _ManagementHistoryTile({required this.entry, required this.onTap});

  final ManagementHistoryEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final data = entry.data;
    final actor = switch (entry.type) {
      'sale' => data['createdByName'] as String? ?? 'Cuenta',
      'purchase' => data['createdByName'] as String? ?? 'Cuenta',
      'movement' => data['actorName'] as String? ?? 'Cuenta',
      'transfer' => data['actorName'] as String? ?? 'Cuenta',
      'account' => data['actorEmail'] as String? ?? 'Administración',
      _ => 'Cuenta',
    };
    final summary = switch (entry.type) {
      'movement' =>
        '${data['reason'] ?? _movementTitle(data['type'] as String?)} · ${data['beforeStock'] ?? 0} → ${data['afterStock'] ?? 0} u.',
      'purchase' =>
        '${data['quantity'] ?? 0} unidades · ${_money(_double(data['total']))}',
      'transfer' =>
        '${data['quantity'] ?? 0} unidades · '
            '${data['fromLocationCode'] ?? ''} → ${data['toLocationCode'] ?? ''}',
      'account' =>
        '${_accountAction(data['action'] as String?)} · ${data['targetRole'] ?? ''}',
      _ => '',
    };

    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: const Color(0xFFE5F4ED),
        child: Icon(_historyIcon(entry), color: _green),
      ),
      title: Text(_historyTitle(entry)),
      subtitle: Text(
        '$actor · ${_historyDate(entry.occurredAt)}\n$summary',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      isThreeLine: true,
      trailing: TextButton.icon(
        onPressed: onTap,
        icon: const Icon(Icons.info_outline),
        label: const Text('Ver detalles'),
      ),
    );
  }
}

Widget _historyDetail(String label, String value) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 112,
          child: Text(
            label,
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(color: _ink, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

String _historyTitle(ManagementHistoryEntry entry) {
  final data = entry.data;
  return switch (entry.type) {
    'movement' =>
      '${_movementTitle(data['type'] as String?)} · ${data['productName'] ?? 'Producto'}',
    'purchase' => 'Compra recibida · ${data['productName'] ?? 'Producto'}',
    'transfer' => 'Traslado · ${data['productName'] ?? 'Producto'}',
    'account' => _accountAction(data['action'] as String?),
    _ => 'Actividad',
  };
}

IconData _historyIcon(ManagementHistoryEntry entry) {
  return switch (entry.type) {
    'movement' => Icons.inventory_2_outlined,
    'purchase' => Icons.local_shipping_outlined,
    'transfer' => Icons.swap_horiz,
    'account' => Icons.manage_accounts_outlined,
    _ => Icons.history,
  };
}

String _movementTitle(String? type) => switch (type) {
  'sale' => 'Salida de stock',
  'entry' => 'Entrada de stock',
  'exit' => 'Salida de stock',
  'adjustment' => 'Ajuste de inventario',
  'purchase' => 'Ingreso por compra',
  _ => 'Movimiento de stock',
};

String _accountAction(String? action) => switch (action) {
  'user_created' => 'Cuenta creada',
  'user_activated' => 'Cuenta activada',
  'user_deactivated' => 'Cuenta desactivada',
  _ => 'Gestión de cuenta',
};

String _historyDate(DateTime? date) =>
    date == null ? 'Fecha no disponible' : _formatDateTime(date.toLocal());
