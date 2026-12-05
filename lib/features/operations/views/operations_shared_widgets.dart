part of 'operations_page.dart';

class _Brand extends StatelessWidget {
  const _Brand({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: compact ? 36 : 42,
          height: compact ? 36 : 42,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: _gold,
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Text(
            'CH',
            style: TextStyle(
              color: _forest,
              fontWeight: FontWeight.w900,
              fontSize: 17,
            ),
          ),
        ),
        const SizedBox(width: 9),
        const Text(
          'IMPORTACIONES\nCHATO',
          style: TextStyle(
            color: Colors.white,
            height: 1.05,
            letterSpacing: 1,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _PageHeading extends StatelessWidget {
  const _PageHeading({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    this.action,
  });

  final String eyebrow;
  final String title;
  final String subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final heading = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(
                color: const Color(0xFFE5F4ED),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                eyebrow,
                style: const TextStyle(
                  color: _green,
                  letterSpacing: 1,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              title,
              style: const TextStyle(
                color: _ink,
                fontSize: 28,
                height: 1.12,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 7),
            Text(
              subtitle,
              style: const TextStyle(color: _muted, fontSize: 14, height: 1.45),
            ),
          ],
        );
        if (action == null) return heading;
        if (constraints.maxWidth < 700) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [heading, const SizedBox(height: 12), action!],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(child: heading),
            action!,
          ],
        );
      },
    );
  }
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1000
            ? 3
            : constraints.maxWidth >= 560
            ? 2
            : 1;
        const spacing = 12.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: children
              .map((child) => SizedBox(width: width, child: child))
              .toList(),
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.label,
    required this.value,
    required this.detail,
    required this.icon,
  });

  final String label;
  final String value;
  final String detail;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      color: _muted,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5F4ED),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 19, color: _green),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              value,
              style: const TextStyle(
                color: _ink,
                fontSize: 28,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              detail,
              style: const TextStyle(color: Color(0xFF71847B), fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadingCard extends StatelessWidget {
  const _LoadingCard();

  @override
  Widget build(BuildContext context) => const Card(
    child: Padding(
      padding: EdgeInsets.all(28),
      child: Center(child: CircularProgressIndicator()),
    ),
  );
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: _muted),
        ),
      ),
    ),
  );
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFAE4545)),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    ),
  );
}

class _ProductIntegrityWarning extends StatelessWidget {
  const _ProductIntegrityWarning({required this.issues});

  final List<ProductCatalogIssue> issues;

  @override
  Widget build(BuildContext context) {
    if (issues.isEmpty) return const SizedBox.shrink();
    return Card(
      child: ListTile(
        leading: const Icon(Icons.info_outline, color: Color(0xFF88620B)),
        title: Text('${issues.length} productos tienen contadores inválidos'),
        subtitle: const Text(
          'Los registros con contadores inválidos se conservan visibles como '
          'incidencias y no están habilitados para operaciones de stock.',
        ),
      ),
    );
  }
}

class _ProductLotBreakdownPanel extends StatelessWidget {
  const _ProductLotBreakdownPanel({
    required this.product,
    required this.warehouse,
  });

  final Product product;
  final WarehouseService warehouse;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<WarehouseStock>>(
      stream: warehouse.watchProductStocks(product.id),
      builder: (context, stockSnapshot) {
        if (stockSnapshot.hasError) {
          return _ErrorCard(
            message:
                'No se pudieron leer las ubicaciones del producto: '
                '${stockSnapshot.error}',
          );
        }
        if (!stockSnapshot.hasData) return const _LoadingCard();
        return StreamBuilder<WarehouseLotBalanceScan>(
          stream: warehouse.watchProductLotBalanceScan(product.id),
          builder: (context, lotSnapshot) {
            if (lotSnapshot.hasError) {
              return _ErrorCard(
                message:
                    'No se pudieron leer los lotes del producto: '
                    '${lotSnapshot.error}',
              );
            }
            if (!lotSnapshot.hasData) return const _LoadingCard();
            final breakdown = ProductLotBreakdown.fromSources(
              product: product,
              warehouseStocks: stockSnapshot.data!,
              lotScan: lotSnapshot.data!,
            );
            return _buildBreakdown(breakdown);
          },
        );
      },
    );
  }

  Widget _buildBreakdown(ProductLotBreakdown breakdown) {
    if (breakdown.status == ProductLotBreakdownStatus.notRegistered) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(72, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Desglose histórico no registrado',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Se conserva el stock agregado de ${product.stock} u. '
              'El desglose no se completa con datos inventados.',
            ),
            for (final location in breakdown.locations)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${location.locationCode} · ${location.locationName}',
                ),
                subtitle: const Text(
                  'Existencia por ubicación registrada; desglose de lotes '
                  'no registrado.',
                ),
                trailing: Text('${location.quantity} u.'),
              ),
          ],
        ),
      );
    }

    if (breakdown.status == ProductLotBreakdownStatus.inconsistent) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(56, 0, 16, 16),
        child: _ErrorCard(
          message:
              breakdown.issue ??
              'Los saldos del producto necesitan revisión.',
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(72, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Stock agregado: ${product.stock} u. · '
            'Por lote: ${breakdown.trackedQuantity} u. · '
            'Sin lote registrado: ${breakdown.unassignedQuantity} u.',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          if (product.hasLegacyLotTracking)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'El contador del producto no existe; el total por lote se '
                'deriva de balances registrados consistentes y no se guarda.',
              ),
            ),
          if (breakdown.lots.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('No hay balances de lote registrados.'),
            )
          else
            ...breakdown.lots.map(
              (lot) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.qr_code_2_outlined),
                title: Text('Lote ${lot.lotCode} · ${lot.remainingQuantity} u.'),
                subtitle: Text(
                  '${lot.expirationDate == null ? 'Vencimiento no registrado' : 'Vence ${_dateOnly(lot.expirationDate!)}'} · '
                  '${lot.locationCode} · ${lot.locationName}',
                ),
              ),
            ),
          if (breakdown.locations.isNotEmpty) ...[
            const Divider(),
            for (final location in breakdown.locations)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.location_on_outlined),
                title: Text(
                  '${location.locationCode} · ${location.locationName}',
                ),
                subtitle: Text(
                  'Ubicación: ${location.quantity} u. · '
                  'Por lote: ${location.trackedQuantity} u. · '
                  'Sin lote: ${location.unassignedQuantity} u.',
                ),
              ),
          ],
        ],
      ),
    );
  }

  String _dateOnly(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';
}

class _ProductIntegrityTile extends StatelessWidget {
  const _ProductIntegrityTile({required this.issue});

  final ProductCatalogIssue issue;

  @override
  Widget build(BuildContext context) {
    final details = <String>[
      issue.sku == null ? 'SKU no disponible' : 'SKU ${issue.sku}',
      if (issue.category != null) issue.category!,
      issue.stock == null
          ? 'Stock reportado no disponible'
          : 'Stock reportado: ${issue.stock} u.',
      'Campo con problema: ${issue.field}',
      issue.message,
      if (issue.active == false) 'Archivado',
    ].join(' · ');
    return ListTile(
      leading: const Icon(
        Icons.warning_amber_outlined,
        color: Color(0xFF88620B),
      ),
      title: Text(issue.name ?? issue.productId),
      subtitle: Text('$details\nCódigo: ${issue.productId}'),
      trailing: const Tooltip(
        message: 'Operaciones bloqueadas hasta corregir el dato indicado',
        child: Icon(Icons.lock_outline),
      ),
    );
  }
}

String _initials(String value) => value
    .split(' ')
    .where((part) => part.isNotEmpty)
    .map((part) => part[0])
    .take(2)
    .join()
    .toUpperCase();

int _categoryCount(Iterable<Product> products) =>
    products.map((product) => product.category).toSet().length;

double _double(Object? value) => value is num ? value.toDouble() : 0;

String _money(double value) => 'S/ ${value.toStringAsFixed(2)}';

String _formatDateTime(DateTime timestamp) =>
    '${timestamp.day.toString().padLeft(2, '0')}/'
    '${timestamp.month.toString().padLeft(2, '0')}/'
    '${timestamp.year} · '
    '${timestamp.hour.toString().padLeft(2, '0')}:'
    '${timestamp.minute.toString().padLeft(2, '0')}';

DateTime _timestamp(Object? value) => value is Timestamp
    ? value.toDate()
    : DateTime.fromMillisecondsSinceEpoch(0);

String _firebaseMessage(FirebaseException error) {
  return switch (error.code) {
    'permission-denied' => 'La operación no está permitida. Verifica las reglas publicadas de Firestore.',
    'unauthenticated' => 'Tu sesión venció. Inicia sesión nuevamente.',
    'unavailable' =>
      'No se pudo conectar con Firebase. Revisa internet e inténtalo otra vez.',
    'already-exists' => 'Ya existe un registro con esos datos.',
    _ => 'No se completó la operación (${error.code}).',
  };
}
