part of '../../operations/views/operations_page.dart';

class _ReportsPage extends StatefulWidget {
  const _ReportsPage({
    required this.inventory,
    required this.warehouse,
    required this.canViewCosts,
  });

  final InventoryService inventory;
  final WarehouseService warehouse;
  final bool canViewCosts;

  @override
  State<_ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<_ReportsPage> {
  late DateTime _start = DateUtils.dateOnly(
    DateTime.now().subtract(const Duration(days: 30)),
  );
  late DateTime _end = DateUtils.dateOnly(DateTime.now());
  late final Stream<ProductCatalog> _productCatalogStream;
  late final Stream<List<WarehouseStock>> _stocksStream;
  late final Stream<Map<String, double>> _productCostsStream;
  late final Stream<WarehouseLotBalanceScan> _lotBalanceScan;
  late Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  _movementsStream;
  late Stream<List<WarehouseTransfer>> _transfersStream;
  String _roleFilter = 'Todos';

  @override
  void initState() {
    super.initState();
    _productCatalogStream = widget.inventory.watchProductCatalog();
    _stocksStream = widget.warehouse.watchAllStocks();
    _productCostsStream = widget.inventory.watchProductCosts();
    _lotBalanceScan = widget.warehouse.watchLotBalanceScan();
    _refreshDateStreams();
  }

  void _refreshDateStreams() {
    final endExclusive = _end.add(const Duration(days: 1));
    _movementsStream = widget.inventory.watchMovementsBetween(
      _start,
      endExclusive,
    );
    _transfersStream = widget.warehouse.watchTransfersBetween(
      _start,
      endExclusive,
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<WarehouseLotBalanceScan>(
      stream: _lotBalanceScan,
      builder: (context, lotScanSnapshot) {
        final lotScan = lotScanSnapshot.data;
        final lotScanError = lotScanSnapshot.hasError
            ? '${lotScanSnapshot.error}'
            : null;
        final lotScanIsLoading =
            !lotScanSnapshot.hasData && !lotScanSnapshot.hasError;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _PageHeading(
              eyebrow: 'CONTROL GENERAL / GERENCIA',
              title: 'Reportes de operación',
              subtitle: 'Existencias y productos que necesitan reposición.',
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _chooseDateRange,
                  icon: const Icon(Icons.date_range_outlined),
                  label: Text('${_dateLabel(_start)} – ${_dateLabel(_end)}'),
                ),
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String>(
                    initialValue: _roleFilter,
                    decoration: const InputDecoration(
                      labelText: 'Filtrar por rol',
                    ),
                    items: const [
                      DropdownMenuItem(value: 'Todos', child: Text('Todos')),
                      DropdownMenuItem(
                        value: 'Administrador',
                        child: Text('Administrador'),
                      ),
                      DropdownMenuItem(
                        value: 'Gerente General',
                        child: Text('Gerente General'),
                      ),
                      DropdownMenuItem(value: 'Caja', child: Text('Caja')),
                      DropdownMenuItem(
                        value: 'Pasillo',
                        child: Text('Pasillo'),
                      ),
                      DropdownMenuItem(
                        value: 'Sin dato',
                        child: Text('Sin dato'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _roleFilter = value);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            StreamBuilder<ProductCatalog>(
              stream: _productCatalogStream,
              builder: (context, productSnapshot) {
                if (productSnapshot.hasError) {
                  return _ErrorCard(message: '${productSnapshot.error}');
                }
                if (!productSnapshot.hasData) return const _LoadingCard();
                final catalog = productSnapshot.data!;
                final allProducts = catalog.products;
                final active = allProducts.where((product) => product.active);
                final low = active
                    .where((product) => product.isLowStock)
                    .toList();
                return StreamBuilder<List<WarehouseStock>>(
                  stream: _stocksStream,
                  builder: (context, stocksSnapshot) {
                    if (stocksSnapshot.hasError) {
                      return _ErrorCard(
                        message:
                            'No se pudieron cargar los saldos por ubicación: '
                            '${stocksSnapshot.error}',
                      );
                    }
                    if (!stocksSnapshot.hasData) return const _LoadingCard();
                    if (!widget.canViewCosts) {
                      return _reportContent(
                        active,
                        low,
                        stocksSnapshot.data!,
                        allProducts: allProducts,
                        productIssues: catalog.issues,
                        lotScan: lotScan,
                        lotScanIsLoading: lotScanIsLoading,
                        lotScanError: lotScanError,
                      );
                    }
                    return StreamBuilder<Map<String, double>>(
                      stream: _productCostsStream,
                      builder: (context, costSnapshot) {
                        if (costSnapshot.hasError) {
                          return _ErrorCard(
                            message:
                                'No se pudieron cargar los costos: '
                                '${costSnapshot.error}',
                          );
                        }
                        if (!costSnapshot.hasData) {
                          return const _LoadingCard();
                        }
                        final inventoryValue = catalog.issues.isEmpty
                            ? active.fold<double>(
                                0,
                                (subtotal, product) =>
                                    subtotal +
                                    (costSnapshot.data![product.id] ?? 0) *
                                        product.stock,
                              )
                            : null;
                        return _reportContent(
                          active,
                          low,
                          stocksSnapshot.data!,
                          allProducts: allProducts,
                          productIssues: catalog.issues,
                          lotScan: lotScan,
                          lotScanIsLoading: lotScanIsLoading,
                          lotScanError: lotScanError,
                          inventoryValue: inventoryValue,
                        );
                      },
                    );
                  },
                );
              },
            ),
            const SizedBox(height: 20),
            const _PageHeading(
              eyebrow: 'ALERTAS / LOTES',
              title: 'Productos por vencer',
              subtitle: 'Saldo actual por lote; el stock histórico sin lote no se atribuye.',
            ),
            const SizedBox(height: 12),
            Builder(
              builder: (context) {
                final snapshot = lotScanSnapshot;
                if (snapshot.hasError) {
                  return _ErrorCard(
                    message:
                        'No se pudieron cargar vencimientos: ${snapshot.error}',
                  );
                }
                if (!snapshot.hasData) return const _LoadingCard();
                final scan = snapshot.data!;
                final expiring = WarehouseService.filterExpiringLots(
                  scan.balances,
                  now: DateTime.now(),
                  daysAhead: 30,
                );
                if (scan.issues.isEmpty && expiring.isEmpty) {
                  return const _EmptyCard(
                    message: 'No hay lotes vencidos ni próximos a vencer.',
                  );
                }
                return Column(
                  children: [
                    if (scan.issues.isNotEmpty)
                      Card(
                        color: const Color(0xFFFFF3E0),
                        child: Column(
                          children: [
                            const ListTile(
                              leading: Icon(Icons.error_outline),
                              title: Text(
                                'Balances de lote que requieren revisión',
                              ),
                              subtitle: Text(
                                'Estos documentos se revisaron fuera del filtro '
                                'normal de vencimientos porque sus campos no son válidos.',
                              ),
                            ),
                            ...scan.issues.map(
                              (issue) => ListTile(
                                title: Text(issue.documentId),
                                subtitle: Text(
                                  '${issue.productId == null ? '' : 'Producto ${issue.productId} · '}${issue.message}',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (expiring.isEmpty)
                      const _EmptyCard(
                        message: 'No hay lotes válidos vencidos o próximos a vencer.',
                      )
                    else
                      Card(
                        child: Column(
                          children: expiring.map((balance) {
                            final isExpired = balance.expirationDate!.isBefore(
                              DateTime.now(),
                            );
                            return ListTile(
                              leading: Icon(
                                isExpired
                                    ? Icons.error_outline
                                    : Icons.warning_amber_outlined,
                                color: isExpired
                                    ? const Color(0xFFAE4545)
                                    : const Color(0xFF88620B),
                              ),
                              title: Text(balance.productName),
                              subtitle: Text(
                                'Lote ${balance.lotCode} · ${balance.locationCode} · '
                                'Vence ${_formatDateTime(balance.expirationDate!)}',
                              ),
                              trailing: Text(
                                '${balance.remainingQuantity} disp.',
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            const _PageHeading(
              eyebrow: 'KARDEX / ACTIVIDAD',
              title: 'Productos con más movimiento',
              subtitle: 'Filtra entradas, salidas y ajustes por fechas y rol.',
            ),
            const SizedBox(height: 12),
            StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
              stream: _movementsStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _ErrorCard(
                    message:
                        'No se pudieron cargar los movimientos: ${snapshot.error}',
                  );
                }
                if (!snapshot.hasData) return const _LoadingCard();
                return _movementContent(snapshot.data!);
              },
            ),
            const SizedBox(height: 12),
            StreamBuilder<List<WarehouseTransfer>>(
              stream: _transfersStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _ErrorCard(
                    message:
                        'No se pudieron cargar los traslados: ${snapshot.error}',
                  );
                }
                if (!snapshot.hasData) return const _LoadingCard();
                final transfers = snapshot.data!
                    .where(
                      (transfer) =>
                          _roleFilter == 'Todos' ||
                          UserRoles.canonicalize(transfer.actorRole) ==
                              _roleFilter,
                    )
                    .toList();
                if (transfers.isEmpty) {
                  return const _EmptyCard(
                    message:
                        'No hay traslados para las fechas y el rol elegido.',
                  );
                }
                return Card(
                  child: Column(
                    children: transfers
                        .map(
                          (transfer) => ListTile(
                            leading: const Icon(
                              Icons.swap_horiz,
                              color: _green,
                            ),
                            title: Text(transfer.productName),
                            subtitle: Text(
                              '${transfer.fromLocationCode} → '
                              '${transfer.toLocationCode} · Lote ${transfer.lotCode} · '
                              '${transfer.actorName}',
                            ),
                            trailing: Text('${transfer.quantity} u.'),
                          ),
                        )
                        .toList(),
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Future<void> _chooseDateRange() async {
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateUtils.dateOnly(DateTime.now()),
      initialDateRange: DateTimeRange(start: _start, end: _end),
    );
    if (selected == null || !mounted) return;
    setState(() {
      _start = DateUtils.dateOnly(selected.start);
      _end = DateUtils.dateOnly(selected.end);
      _refreshDateStreams();
    });
  }

  Widget _movementContent(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> documents,
  ) {
    final filtered = documents.where((document) {
      final role = document.data()['actorRole'] as String? ?? 'Sin dato';
      return _roleFilter == 'Todos' ||
          UserRoles.canonicalize(role) == _roleFilter;
    });
    final quantities = <String, int>{};
    final names = <String, String>{};
    var totalEvents = 0;
    var totalUnits = 0;
    for (final document in filtered) {
      final data = document.data();
      final productId = data['productId'] as String? ?? document.id;
      final quantity = (data['quantity'] as num?)?.toInt() ?? 0;
      quantities.update(
        productId,
        (value) => value + quantity,
        ifAbsent: () => quantity,
      );
      names[productId] = data['productName'] as String? ?? 'Producto';
      totalEvents++;
      totalUnits += quantity;
    }
    final busiest = quantities.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (totalEvents == 0) {
      return const _EmptyCard(
        message: 'No hay movimientos para las fechas y el rol seleccionados.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MetricGrid(
          children: [
            _MetricCard(
              label: 'Movimientos',
              value: '$totalEvents',
              detail: 'En el periodo seleccionado',
              icon: Icons.swap_horiz,
            ),
            _MetricCard(
              label: 'Unidades movidas',
              value: '$totalUnits',
              detail: 'Suma de cantidades registradas',
              icon: Icons.inventory_2_outlined,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Card(
          child: Column(
            children: busiest.take(10).map((entry) {
              return ListTile(
                title: Text(names[entry.key] ?? 'Producto'),
                subtitle: Text('Código ${entry.key}'),
                trailing: Text('${entry.value} u.'),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  String _dateLabel(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  Widget _reportContent(
    Iterable<Product> active,
    List<Product> low,
    List<WarehouseStock> warehouseStocks, {
    required List<Product> allProducts,
    required List<ProductCatalogIssue> productIssues,
    required WarehouseLotBalanceScan? lotScan,
    required bool lotScanIsLoading,
    required String? lotScanError,
    double? inventoryValue,
  }) {
    final overMax = active.where((product) => product.isOverMaxStock).toList();
    final products = allProducts;
    final productsById = {for (final product in products) product.id: product};
    final stocksByProduct = <String, List<WarehouseStock>>{};
    final lotTotalsByProduct = <String, int>{};
    for (final stock in warehouseStocks) {
      stocksByProduct.putIfAbsent(stock.productId, () => []).add(stock);
    }
    if (lotScan != null) {
      for (final balance in lotScan.balances) {
        lotTotalsByProduct.update(
          balance.productId,
          (quantity) => quantity + balance.remainingQuantity,
          ifAbsent: () => balance.remainingQuantity,
        );
      }
    }
    var hasInconsistentTracking = productIssues.isNotEmpty;
    final productIds = productsById.keys.toSet();
    final orphanedLotProductIds = lotTotalsByProduct.keys
        .where((productId) => !productIds.contains(productId))
        .toSet();
    final orphanedStockProductIds = stocksByProduct.keys
        .where((productId) => !productIds.contains(productId))
        .toSet();
    var unassignedStock = 0;
    final unassignedByLocation = <WarehouseStock>[];
    final unlocatedByProduct = <Product, int>{};
    final unregisteredBreakdownProducts = <Product>[];
    final inconsistentProducts = <Product>[];
    if (lotScan != null) {
      for (final product in products) {
        final productStocks = stocksByProduct[product.id] ?? const [];
        final breakdown = ProductLotBreakdown.fromSources(
          product: product,
          warehouseStocks: productStocks,
          lotScan: lotScan,
        );
        if (breakdown.status == ProductLotBreakdownStatus.notRegistered) {
          unregisteredBreakdownProducts.add(product);
          continue;
        }
        if (breakdown.status == ProductLotBreakdownStatus.inconsistent) {
          hasInconsistentTracking = true;
          inconsistentProducts.add(product);
          continue;
        }
        final productUnassignedStock = breakdown.unassignedQuantity!;
        final locatedUnassigned = productStocks.fold<int>(
          0,
          (total, stock) => total + stock.unassignedQuantity,
        );
        if (locatedUnassigned > productUnassignedStock) {
          hasInconsistentTracking = true;
          inconsistentProducts.add(product);
        } else {
          unassignedStock += productUnassignedStock;
          unassignedByLocation.addAll(
            productStocks.where((stock) => stock.unassignedQuantity > 0),
          );
          final unlocated = productUnassignedStock - locatedUnassigned;
          if (unlocated > 0) unlocatedByProduct[product] = unlocated;
        }
      }
    }
    if ((lotScan?.issues.isNotEmpty ?? false) ||
        orphanedLotProductIds.isNotEmpty ||
        orphanedStockProductIds.isNotEmpty) {
      hasInconsistentTracking = true;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ProductIntegrityWarning(issues: productIssues),
        if (productIssues.isNotEmpty) const SizedBox(height: 12),
        _MetricGrid(
          children: [
            if (inventoryValue != null)
              _MetricCard(
                label: 'Valor de inventario al costo',
                value: _money(inventoryValue),
                detail: '${active.length} productos activos',
                icon: Icons.account_balance_wallet_outlined,
              ),
            _MetricCard(
              label: 'Productos bajo mínimo',
              value: '${low.length}',
              detail: 'Stock actual menor o igual al mínimo',
              icon: Icons.warning_amber_outlined,
            ),
            _MetricCard(
              label: 'Productos sobre máximo',
              value: '${overMax.length}',
              detail: 'Revisar exceso de existencias',
              icon: Icons.inventory_outlined,
            ),
          ],
        ),
        const SizedBox(height: 16),
        const Text(
          'Stock no asignado a lotes',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (lotScan == null && lotScanError != null)
          _ErrorCard(
            message:
                'No se pudieron verificar los balances de lotes: '
                '$lotScanError',
          ),
        if (lotScan == null && lotScanError == null && lotScanIsLoading)
          const Card(
            child: ListTile(
              leading: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              title: Text('Verificando balances de lotes'),
              subtitle: Text(
                'El resumen de existencias y reposición ya está disponible; '
                'este desglose se mostrará cuando termine la consulta.',
              ),
            ),
          ),
        if (hasInconsistentTracking)
          const _ErrorCard(
            message:
                'Hay balances de producto, ubicación o lote incompletos o '
                'inconsistentes. No se asignaron cantidades por defecto; '
                'reconcílialos con un conteo físico o una fuente histórica '
                'verificable.',
          ),
        if ((lotScan?.issues.isNotEmpty ?? false) ||
            orphanedLotProductIds.isNotEmpty ||
            orphanedStockProductIds.isNotEmpty)
          _ErrorCard(
            message: [
              if (lotScan?.issues.isNotEmpty ?? false)
                '${lotScan!.issues.length} documentos de lote inválidos: '
                    '${lotScan.issues.map((issue) => issue.documentId).join(', ')}',
              if (orphanedLotProductIds.isNotEmpty)
                'Balances de lote asociados a productos inexistentes: '
                    '${orphanedLotProductIds.join(', ')}',
              if (orphanedStockProductIds.isNotEmpty)
                'Saldos por ubicación asociados a productos inexistentes: '
                    '${orphanedStockProductIds.join(', ')}',
            ].join('. '),
          ),
        if (lotScan != null &&
            unassignedStock == 0 &&
            !hasInconsistentTracking &&
            unregisteredBreakdownProducts.isEmpty)
          const _EmptyCard(
            message: 'Todo el stock actual está conciliado por lote.',
          ),
        if (unregisteredBreakdownProducts.isNotEmpty)
          Card(
            child: Column(
              children: [
                const ListTile(
                  leading: Icon(Icons.info_outline),
                  title: Text('Desglose histórico no registrado'),
                  subtitle: Text(
                    'Se conserva el stock agregado; no se atribuyen cantidades '
                    'a lotes ni ubicaciones sin registros verificables.',
                  ),
                ),
                ...unregisteredBreakdownProducts.map(
                  (product) => ListTile(
                    title: Text(product.name),
                    subtitle: Text(
                      '${product.sku} · Stock agregado conservado',
                    ),
                    trailing: Text('${product.stock} u.'),
                  ),
                ),
              ],
            ),
          ),
        if (unassignedStock > 0) ...[
          Card(
            child: ListTile(
              leading: const Icon(Icons.info_outline),
              title: Text(
                productIssues.isEmpty
                    ? '$unassignedStock unidades confirmadas sin lote asignado'
                    : 'Al menos $unassignedStock unidades confirmadas en '
                          'productos válidos; total incompleto',
              ),
              subtitle: const Text(
                'Incluye saldos históricos y ajustes sin evidencia de lote. '
                'No se inventan vencimientos ni se usan para traslados por lote.',
              ),
            ),
          ),
          if (unassignedByLocation.isNotEmpty || unlocatedByProduct.isNotEmpty)
            Card(
              child: Column(
                children: [
                  ...unassignedByLocation.map(
                    (stock) => ListTile(
                      title: Text(stock.productName),
                      subtitle: Text(
                        '${stock.sku} · ${stock.locationCode} · '
                        '${stock.locationName} · Sin lote asignado'
                        '${productsById[stock.productId]?.active == false ? ' · Producto inactivo' : ''}',
                      ),
                      trailing: Text('${stock.unassignedQuantity} u.'),
                    ),
                  ),
                  ...unlocatedByProduct.entries.map(
                    (entry) => ListTile(
                      title: Text(entry.key.name),
                      subtitle: Text(
                        '${entry.key.sku} · Sin ubicación ni lote asignados'
                        '${entry.key.active ? '' : ' · Producto inactivo'}',
                      ),
                      trailing: Text('${entry.value} u.'),
                    ),
                  ),
                ],
              ),
            ),
        ],
        if (inconsistentProducts.isNotEmpty)
          Card(
            child: Column(
              children: inconsistentProducts
                  .map(
                    (product) => ListTile(
                      title: Text(product.name),
                      subtitle: Text(
                        '${product.sku} · '
                        '${product.hasLegacyLotTracking ? 'El saldo por lotes no coincide con los registros' : 'Balance inconsistente; requiere conciliación'}'
                        '${product.active ? '' : ' · Producto inactivo'}',
                      ),
                      trailing: Text('${product.stock} u. reportadas'),
                    ),
                  )
                  .toList(),
            ),
          ),
        const SizedBox(height: 16),
        const Text(
          'Reposición prioritaria',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        if (low.isEmpty)
          const _EmptyCard(message: 'No hay productos bajo el stock mínimo.')
        else
          Card(
            child: Column(
              children: low
                  .map(
                    (product) => ListTile(
                      title: Text(product.name),
                      subtitle: Text('${product.sku} · ${product.category}'),
                      trailing: Text(
                        '${product.stock} / ${product.minStock} u.',
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        if (overMax.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'Sobre el stock máximo',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: overMax
                  .map(
                    (product) => ListTile(
                      title: Text(product.name),
                      subtitle: Text('${product.sku} · ${product.category}'),
                      trailing: Text(
                        '${product.stock} / '
                        '${product.maxStock?.toString() ?? 'No registrado'} u.',
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ],
      ],
    );
  }
}
