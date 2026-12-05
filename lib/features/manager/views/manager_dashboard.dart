part of '../../operations/views/operations_page.dart';

class _OverviewPage extends StatelessWidget {
  const _OverviewPage({
    required this.inventory,
    required this.displayName,
    required this.role,
    required this.onSelect,
  });

  final InventoryService inventory;
  final String displayName;
  final String role;
  final ValueChanged<OperationsSection> onSelect;

  @override
  Widget build(BuildContext context) {
    if (UserRoles.canonicalize(role) == UserRoles.generalManager &&
        MediaQuery.sizeOf(context).width < 600) {
      return _GerenciaMobileDashboard(
        inventory: inventory,
        displayName: displayName,
        onSelect: onSelect,
      );
    }

    final canSeeBusiness =
        role == 'Administrador' ||
        UserRoles.canonicalize(role) == UserRoles.generalManager;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PageHeading(
          eyebrow: canSeeBusiness
              ? 'CONTROL GENERAL / $role'.toUpperCase()
              : 'OPERACIÓN / $role'.toUpperCase(),
          title: canSeeBusiness
              ? 'Buenos días, $displayName'
              : role == 'Caja'
              ? 'Productos y existencias'
              : 'Cada producto, en su lugar',
          subtitle: canSeeBusiness
              ? 'Tu operación de hoy, de un vistazo. Sede principal de Chincha.'
              : role == 'Caja'
              ? 'Consulta precios y existencias autorizadas.'
              : 'Consulta existencias y registra movimientos autorizados.',
        ),
        const SizedBox(height: 18),
        StreamBuilder<ProductCatalog>(
          stream: inventory.watchProductCatalog(),
          builder: (context, productSnapshot) {
            if (productSnapshot.hasError) {
              return _ErrorCard(
                message:
                    'No se pudieron cargar los productos: '
                    '${productSnapshot.error}',
              );
            }
            if (!productSnapshot.hasData) return const _LoadingCard();
            final catalog = productSnapshot.data!;
            final products = catalog.products;
            final active = products.where((product) => product.active).toList();
            final lowStock = active
                .where((product) => product.isLowStock)
                .toList();
            return Column(
              children: [
                _ProductIntegrityWarning(issues: catalog.issues),
                if (catalog.issues.isNotEmpty) const SizedBox(height: 12),
                _MetricGrid(
                  children: [
                    _MetricCard(
                      label: 'Productos activos',
                      value: '${active.length}',
                      detail: '${_categoryCount(active)} categorías',
                      icon: Icons.inventory_2_outlined,
                    ),
                    _MetricCard(
                      label: 'Productos con stock bajo',
                      value: '${lowStock.length}',
                      detail: 'Requieren revisión o reposición',
                      icon: Icons.warning_amber_outlined,
                    ),
                  ],
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            const Expanded(
              child: Text(
                'Productos por revisar',
                style: TextStyle(
                  color: _ink,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton(
              onPressed: () => onSelect(OperationsSection.inventory),
              child: const Text('Abrir existencias'),
            ),
          ],
        ),
        StreamBuilder<ProductCatalog>(
          stream: inventory.watchProductCatalog(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _ErrorCard(message: '${snapshot.error}');
            }
            if (!snapshot.hasData) return const _LoadingCard();
            final catalog = snapshot.data!;
            final low = catalog.products
                .where((product) => product.active && product.isLowStock)
                .take(5)
                .toList();
            return Column(
              children: [
                _ProductIntegrityWarning(issues: catalog.issues),
                if (catalog.issues.isNotEmpty) const SizedBox(height: 12),
                if (low.isEmpty)
                  const _EmptyCard(
                    message: 'No hay productos por debajo del stock mínimo.',
                  )
                else
                  Card(
                    child: Column(
                      children: low.map((product) {
                        return ListTile(
                          leading: const Icon(
                            Icons.inventory_2_outlined,
                            color: _green,
                          ),
                          title: Text(product.name),
                          subtitle: Text(
                            '${product.sku} · ${product.category}',
                          ),
                          trailing: Text(
                            '${product.stock} / mín. ${product.minStock}',
                            style: const TextStyle(
                              color: Color(0xFF88620B),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _GerenciaMobileDashboard extends StatelessWidget {
  const _GerenciaMobileDashboard({
    required this.inventory,
    required this.displayName,
    required this.onSelect,
  });

  final InventoryService inventory;
  final String displayName;
  final ValueChanged<OperationsSection> onSelect;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<ProductCatalog>(
      stream: inventory.watchProductCatalog(),
      builder: (context, productSnapshot) {
        if (productSnapshot.hasError) {
          return _ErrorCard(
            message:
                'No se pudieron cargar los productos: '
                '${productSnapshot.error}',
          );
        }
        if (!productSnapshot.hasData) return const _LoadingCard();

        final catalog = productSnapshot.data!;
        final products = catalog.products
            .where((product) => product.active)
            .toList();
        final lowStock =
            products.where((product) => product.isLowStock).toList()
              ..sort((a, b) => a.stock.compareTo(b.stock));

        return StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
          stream: inventory.watchRecentMovements(includeTeam: true),
          builder: (context, movementsSnapshot) {
            return StreamBuilder<Map<String, double>>(
              stream: inventory.watchProductCosts(),
              builder: (context, costsSnapshot) {
                return _GerenciaDashboardContent(
                  displayName: displayName,
                  products: products,
                  productIssues: catalog.issues,
                  lowStock: lowStock,
                  movements: movementsSnapshot.data ?? const [],
                  movementsError: movementsSnapshot.error,
                  costs: costsSnapshot.data ?? const {},
                  costsError: costsSnapshot.error,
                  onSelect: onSelect,
                );
              },
            );
          },
        );
      },
    );
  }
}

class _GerenciaDashboardContent extends StatelessWidget {
  const _GerenciaDashboardContent({
    required this.displayName,
    required this.products,
    required this.productIssues,
    required this.lowStock,
    required this.movements,
    required this.movementsError,
    required this.costs,
    required this.costsError,
    required this.onSelect,
  });

  final String displayName;
  final List<Product> products;
  final List<ProductCatalogIssue> productIssues;
  final List<Product> lowStock;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> movements;
  final Object? movementsError;
  final Map<String, double> costs;
  final Object? costsError;
  final ValueChanged<OperationsSection> onSelect;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final inventoryValue = products.fold<double>(
      0,
      (total, product) => total + (costs[product.id] ?? 0) * product.stock,
    );
    final stockUnits = products.fold<int>(
      0,
      (total, product) => total + product.stock,
    );
    final categories = _categoryCount(products);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ProductIntegrityWarning(issues: productIssues),
        if (productIssues.isNotEmpty) const SizedBox(height: 12),
        _GerenciaWelcomeCard(displayName: displayName, date: _mobileDate(now)),
        const SizedBox(height: 14),
        _GerenciaPriorityCard(
          lowStockCount: lowStock.length,
          onReview: () => onSelect(OperationsSection.inventory),
          onPurchase: () => onSelect(OperationsSection.purchases),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _GerenciaMetricCard(
                label: 'Productos activos',
                value: '${products.length}',
                detail: '$categories categorías',
                icon: Icons.inventory_2_outlined,
                tint: const Color(0xFFE7F5EF),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _GerenciaMetricCard(
                label: 'Stock bajo',
                value: '${lowStock.length}',
                detail: 'Por reponer',
                icon: Icons.warning_amber_outlined,
                tint: const Color(0xFFFFF3D0),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _GerenciaMetricCard(
                label: 'Valor al costo',
                value: costsError != null || productIssues.isNotEmpty
                    ? '—'
                    : _money(inventoryValue),
                detail: productIssues.isNotEmpty
                    ? 'Total incompleto por productos en conciliación'
                    : costsError != null
                    ? 'No se pudieron cargar los costos'
                    : 'Inventario actual',
                icon: Icons.payments_outlined,
                tint: const Color(0xFFEAF1FF),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _GerenciaMetricCard(
                label: 'Unidades en stock',
                value: productIssues.isNotEmpty ? '—' : '$stockUnits',
                detail: productIssues.isNotEmpty
                    ? 'Total incompleto'
                    : 'En productos activos',
                icon: Icons.warehouse_outlined,
                tint: const Color(0xFFF0EAFE),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _GerenciaSectionHeader(
          title: 'Atención al stock',
          actionLabel: 'Ver todo',
          onAction: () => onSelect(OperationsSection.inventory),
          count: lowStock.length,
        ),
        const SizedBox(height: 6),
        if (lowStock.isEmpty)
          const _EmptyCard(message: 'No hay productos por debajo del mínimo.')
        else
          _GerenciaLowStockList(products: lowStock.take(4).toList()),
        const SizedBox(height: 12),
        _GerenciaSectionHeader(
          title: 'Historial reciente',
          actionLabel: 'Ver todo',
          onAction: () => onSelect(OperationsSection.history),
        ),
        const SizedBox(height: 6),
        if (movementsError != null)
          _ErrorCard(message: 'No se pudo cargar el historial: $movementsError')
        else if (movements.isEmpty)
          const _EmptyCard(message: 'Aún no hay movimientos registrados.')
        else
          _GerenciaMovementList(movements: movements),
        const SizedBox(height: 10),
      ],
    );
  }
}

class _GerenciaWelcomeCard extends StatelessWidget {
  const _GerenciaWelcomeCard({required this.displayName, required this.date});

  final String displayName;
  final String date;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFDCE7E1)),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFFE7F5EF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.space_dashboard_outlined,
                  color: _green,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PANEL DE GERENCIA',
                      style: TextStyle(
                        color: _green,
                        fontSize: 10,
                        letterSpacing: 1,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'SEDE PRINCIPAL · CHINCHA',
                      style: TextStyle(
                        color: _muted,
                        fontSize: 9,
                        letterSpacing: 0.4,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Buenos días, $displayName',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _ink,
              fontSize: 21,
              height: 1.15,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Tu operación de hoy, de un vistazo.',
            style: TextStyle(color: _muted, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(
                Icons.calendar_today_outlined,
                size: 13,
                color: _green,
              ),
              const SizedBox(width: 6),
              Text(
                date,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GerenciaPriorityCard extends StatelessWidget {
  const _GerenciaPriorityCard({
    required this.lowStockCount,
    required this.onReview,
    required this.onPurchase,
  });

  final int lowStockCount;
  final VoidCallback onReview;
  final VoidCallback onPurchase;

  @override
  Widget build(BuildContext context) {
    final needsAttention = lowStockCount > 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_forest, Color(0xFF0D5944)],
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A07382D),
            blurRadius: 12,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'ESTADO DE EXISTENCIAS',
                  style: TextStyle(
                    color: Color(0xFFB8D3C9),
                    fontSize: 10,
                    letterSpacing: 1,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: needsAttention
                      ? const Color(0xFFFFE6A4)
                      : const Color(0xFFCCF1E1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  needsAttention ? '$lowStockCount por revisar' : 'Al día',
                  style: const TextStyle(
                    color: _forest,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            needsAttention
                ? 'Revisa tu stock con tiempo.'
                : 'Todo está en orden.',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            needsAttention
                ? '$lowStockCount productos están en el mínimo o por debajo.'
                : 'No hay productos que requieran reposición inmediata.',
            style: const TextStyle(
              color: Color(0xFFB8D3C9),
              fontSize: 12,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onReview,
                  style: FilledButton.styleFrom(
                    backgroundColor: _green,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                  ),
                  icon: const Icon(Icons.fact_check_outlined, size: 17),
                  label: const Text(
                    'Revisar stock',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onPurchase,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFE0F3E9),
                    side: const BorderSide(color: Color(0xFF7FAF9D)),
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  icon: const Icon(Icons.local_shipping_outlined, size: 17),
                  label: const Text('Compras', style: TextStyle(fontSize: 12)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GerenciaMetricCard extends StatelessWidget {
  const _GerenciaMetricCard({
    required this.label,
    required this.value,
    required this.detail,
    required this.icon,
    required this.tint,
  });

  final String label;
  final String value;
  final String detail;
  final IconData icon;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 122),
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: tint,
                    child: Icon(icon, size: 17, color: _green),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _muted,
                        fontSize: 11,
                        height: 1.15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                detail,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 10,
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GerenciaSectionHeader extends StatelessWidget {
  const _GerenciaSectionHeader({
    required this.title,
    required this.actionLabel,
    required this.onAction,
    this.count,
  });

  final String title;
  final String actionLabel;
  final VoidCallback onAction;
  final int? count;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (count != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE7F5EF),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '$count',
                    style: const TextStyle(
                      color: _green,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        TextButton(
          onPressed: onAction,
          style: TextButton.styleFrom(
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.only(left: 8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(actionLabel, style: const TextStyle(fontSize: 11)),
              const SizedBox(width: 2),
              const Icon(Icons.chevron_right, size: 16),
            ],
          ),
        ),
      ],
    );
  }
}

class _GerenciaLowStockList extends StatelessWidget {
  const _GerenciaLowStockList({required this.products});

  final List<Product> products;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          for (var index = 0; index < products.length; index++) ...[
            if (index > 0) const Divider(height: 1, indent: 12, endIndent: 12),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14),
              visualDensity: const VisualDensity(vertical: -1),
              leading: const CircleAvatar(
                radius: 17,
                backgroundColor: Color(0xFFFFF3D0),
                child: Icon(
                  Icons.warning_amber_outlined,
                  size: 18,
                  color: Color(0xFFAD7900),
                ),
              ),
              title: Text(
                products[index].name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                '${products[index].sku} · ${products[index].category}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _muted, fontSize: 10),
              ),
              trailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF3D0),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  '${products[index].stock} / ${products[index].minStock}',
                  style: const TextStyle(
                    color: Color(0xFF88620B),
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GerenciaMovementList extends StatelessWidget {
  const _GerenciaMovementList({required this.movements});

  final List<QueryDocumentSnapshot<Map<String, dynamic>>> movements;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          for (var index = 0; index < movements.length; index++) ...[
            if (index > 0) const Divider(height: 1, indent: 12, endIndent: 12),
            Builder(
              builder: (context) {
                final data = movements[index].data();
                final type = data['type'] as String? ?? '';
                final description = switch (type) {
                  'sale' => 'Salida de stock',
                  'entry' => 'Entrada de stock',
                  'exit' => 'Salida de stock',
                  'adjustment' => 'Ajuste de inventario',
                  'purchase' => 'Compra recibida',
                  _ => 'Movimiento',
                };
                final timestamp = data['occurredAt'];
                final when = timestamp is Timestamp
                    ? _formatDateTime(timestamp.toDate())
                    : 'Registrando…';
                final isOutgoing = type == 'sale' || type == 'exit';
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                  visualDensity: const VisualDensity(vertical: -1),
                  leading: CircleAvatar(
                    radius: 17,
                    backgroundColor: isOutgoing
                        ? const Color(0xFFFFF3D0)
                        : const Color(0xFFE7F5EF),
                    child: Icon(
                      isOutgoing
                          ? Icons.south_west_rounded
                          : Icons.north_east_rounded,
                      size: 15,
                      color: isOutgoing ? const Color(0xFFAD7900) : _green,
                    ),
                  ),
                  title: Text(
                    '$description · ${data['productName'] ?? 'Producto'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    '${data['actorName'] ?? ''} · $when',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _muted, fontSize: 10),
                  ),
                  trailing: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isOutgoing
                          ? const Color(0xFFFFF3D0)
                          : const Color(0xFFE7F5EF),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      '${isOutgoing ? '-' : '+'}${data['quantity'] ?? 0}',
                      style: TextStyle(
                        color: isOutgoing ? const Color(0xFF88620B) : _green,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

String _mobileDate(DateTime date) {
  const months = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre',
  ];
  return '${date.day} de ${months[date.month - 1]} de ${date.year}';
}
