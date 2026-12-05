part of '../../operations/views/operations_page.dart';

class _InventoryPage extends StatefulWidget {
  const _InventoryPage({
    required this.user,
    required this.displayName,
    required this.actorRole,
    required this.inventory,
    required this.warehouse,
    required this.canManage,
    required this.canRequestAdjustment,
    required this.canViewLotBreakdown,
    required this.adjustments,
    required this.reconciliations,
  });

  final User user;
  final String displayName;
  final String actorRole;
  final InventoryService inventory;
  final WarehouseService warehouse;
  final bool canManage;
  final bool canRequestAdjustment;
  final bool canViewLotBreakdown;
  final StockAdjustmentService adjustments;
  final LotReconciliationService reconciliations;

  @override
  State<_InventoryPage> createState() => _InventoryPageState();
}

class _InventoryPageState extends State<_InventoryPage> {
  String _query = '';
  String? _error;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PageHeading(
          eyebrow: 'OPERACIÓN DE PISO / EXISTENCIAS',
          title: 'Cada producto, en su lugar',
          subtitle: 'Consulta stock y registra entradas, salidas o ajustes.',
          action: widget.canViewLotBreakdown
              ? OutlinedButton.icon(
                  onPressed: _openLotReconciliation,
                  icon: const Icon(Icons.fact_check_outlined),
                  label: const Text('Conciliación de lotes'),
                )
              : null,
        ),
        const SizedBox(height: 16),
        if (_error != null) _ErrorCard(message: _error!),
        TextField(
          onChanged: (value) => setState(() => _query = value.trim()),
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'Buscar producto o SKU',
          ),
        ),
        const SizedBox(height: 12),
        StreamBuilder<ProductCatalog>(
          stream: widget.inventory.watchProductCatalog(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _ErrorCard(message: '${snapshot.error}');
            }
            if (!snapshot.hasData) return const _LoadingCard();
            final catalog = snapshot.data!;
            final products = catalog.products
                .where((product) => product.active)
                .where((product) {
                  final query = _query.toLowerCase();
                  return product.name.toLowerCase().contains(query) ||
                      product.sku.toLowerCase().contains(query);
                })
                .toList();
            final productIssues = catalog.issues.where((issue) {
              final query = _query.toLowerCase();
              return issue.active != false &&
                  (query.isEmpty ||
                      (issue.name?.toLowerCase().contains(query) ?? false) ||
                      (issue.sku?.toLowerCase().contains(query) ?? false) ||
                      issue.productId.toLowerCase().contains(query));
            }).toList();
            return Column(
              children: [
                _ProductIntegrityWarning(issues: catalog.issues),
                if (catalog.issues.isNotEmpty) const SizedBox(height: 12),
                if (products.isEmpty && productIssues.isEmpty)
                  const _EmptyCard(
                    message: 'No hay productos que coincidan con la búsqueda.',
                  )
                else
                  Card(
                    child: Column(
                      children: [
                        ...products.map(_productTile),
                        ...productIssues.map(
                          (issue) => _ProductIntegrityTile(issue: issue),
                        ),
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _productTile(Product product) {
    final leading = Icon(
      product.isLowStock
          ? Icons.warning_amber_outlined
          : Icons.inventory_2_outlined,
      color: product.isLowStock ? const Color(0xFF88620B) : _green,
    );
    final details = [
      '${product.sku} · ${product.category} · Mínimo ${product.minStock}',
      if (product.hasLegacyLotTracking)
        'Contador de lotes ausente (esquema histórico)',
    ].join('\n');
    final actions = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '${product.stock} u.',
          style: TextStyle(
            color: product.isLowStock ? const Color(0xFF88620B) : _ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (widget.canManage && product.canAttemptUnassignedMovement)
          IconButton(
            tooltip: 'Registrar movimiento',
            onPressed: () => _movement(product),
            icon: const Icon(Icons.add_box_outlined),
          ),
        if (widget.canRequestAdjustment && product.canAttemptUnassignedMovement)
          IconButton(
            tooltip: 'Solicitar ajuste de stock',
            onPressed: () => _requestAdjustment(product),
            icon: const Icon(Icons.fact_check_outlined),
          ),
        if (!product.canAttemptUnassignedMovement &&
            (widget.canManage || widget.canRequestAdjustment))
          const Tooltip(
            message: 'El producto tiene contadores inválidos; operaciones bloqueadas.',
            child: Padding(
              padding: EdgeInsets.all(8),
              child: Icon(Icons.lock_outline),
            ),
          ),
      ],
    );
    if (!widget.canViewLotBreakdown) {
      return ListTile(
        leading: leading,
        title: Text(product.name),
        subtitle: Text(details),
        trailing: actions,
      );
    }

    return Row(
      children: [
        Expanded(
          child: ExpansionTile(
            leading: leading,
            title: Text(product.name),
            subtitle: Text(details),
            children: [
              _ProductLotBreakdownPanel(
                product: product,
                warehouse: widget.warehouse,
              ),
            ],
          ),
        ),
        actions,
      ],
    );
  }

  void _openLotReconciliation() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LotReconciliationPage(
          user: widget.user,
          displayName: widget.displayName,
          actorRole: widget.actorRole,
          inventory: widget.inventory,
          warehouse: widget.warehouse,
          reconciliations: widget.reconciliations,
        ),
      ),
    );
  }

  Future<void> _movement(Product product) async {
    if (!product.canAttemptUnassignedMovement) {
      setState(
        () => _error =
            'El producto tiene contadores de stock inválidos; '
            'no se puede registrar un movimiento.',
      );
      return;
    }
    final input = await showDialog<_MovementInput>(
      context: context,
      builder: (_) => const _MovementDialog(),
    );
    if (input == null || !mounted) return;
    try {
      await widget.inventory.adjustStock(
        product: product,
        operation: input.operation,
        quantity: input.quantity,
        reason: input.reason,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Movimiento de stock registrado.')),
        );
      }
    } on FirebaseException catch (error) {
      if (mounted) setState(() => _error = _firebaseMessage(error));
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _requestAdjustment(Product product) async {
    if (!product.canAttemptUnassignedMovement) {
      setState(
        () => _error =
            'El producto tiene contadores de stock inválidos; '
            'no se puede solicitar un ajuste.',
      );
      return;
    }
    final input = await showDialog<_AdjustmentInput>(
      context: context,
      builder: (_) => _AdjustmentRequestDialog(product: product),
    );
    if (input == null || !mounted) return;
    try {
      await widget.adjustments.requestAdjustment(
        productId: product.id,
        requestedStock: input.requestedStock,
        reason: input.reason,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Solicitud enviada a Gerencia para aprobación.'),
          ),
        );
      }
    } on FirebaseException catch (error) {
      if (mounted) setState(() => _error = _firebaseMessage(error));
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on ArgumentError catch (error) {
      if (mounted) setState(() => _error = error.message.toString());
    }
  }
}

class _AdjustmentRequestDialog extends StatefulWidget {
  const _AdjustmentRequestDialog({required this.product});

  final Product product;

  @override
  State<_AdjustmentRequestDialog> createState() =>
      _AdjustmentRequestDialogState();
}

class _AdjustmentRequestDialogState extends State<_AdjustmentRequestDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _stock = TextEditingController(
    text: widget.product.stock.toString(),
  );
  final _reason = TextEditingController();

  @override
  void dispose() {
    _stock.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Solicitar ajuste de stock'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${widget.product.name} · Stock actual: ${widget.product.stock}',
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _stock,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Stock contado'),
              validator: (value) {
                final number = int.tryParse(value?.trim() ?? '');
                return number == null || number < 0
                    ? 'Ingresa un entero no negativo.'
                    : null;
              },
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _reason,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Motivo'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Indica el motivo.'
                  : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              _AdjustmentInput(
                requestedStock: int.parse(_stock.text.trim()),
                reason: _reason.text.trim(),
              ),
            );
          },
          child: const Text('Enviar solicitud'),
        ),
      ],
    );
  }
}

class _AdjustmentInput {
  const _AdjustmentInput({required this.requestedStock, required this.reason});

  final int requestedStock;
  final String reason;
}

class _MovementDialog extends StatefulWidget {
  const _MovementDialog();

  @override
  State<_MovementDialog> createState() => _MovementDialogState();
}

class _MovementDialogState extends State<_MovementDialog> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController();
  final _reason = TextEditingController();
  String _operation = 'entry';

  @override
  void dispose() {
    _quantity.dispose();
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = switch (_operation) {
      'entry' => 'Cantidad que ingresa',
      _ => 'Cantidad que sale',
    };
    return AlertDialog(
      title: const Text('Registrar movimiento'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: _operation,
              decoration: const InputDecoration(labelText: 'Tipo'),
              items: const [
                DropdownMenuItem(value: 'entry', child: Text('Entrada')),
                DropdownMenuItem(value: 'exit', child: Text('Salida')),
              ],
              onChanged: (value) =>
                  setState(() => _operation = value ?? 'entry'),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _quantity,
              autofocus: true,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: label),
              validator: (value) {
                final number = int.tryParse(value?.trim() ?? '');
                return number == null ||
                        number < 0 ||
                        (_operation != 'adjustment' && number == 0)
                    ? 'Ingresa una cantidad válida.'
                    : null;
              },
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _reason,
              decoration: const InputDecoration(labelText: 'Motivo'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Indica el motivo del movimiento.'
                  : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              _MovementInput(
                operation: _operation,
                quantity: int.parse(_quantity.text.trim()),
                reason: _reason.text.trim(),
              ),
            );
          },
          child: const Text('Guardar movimiento'),
        ),
      ],
    );
  }
}

class _MovementInput {
  const _MovementInput({
    required this.operation,
    required this.quantity,
    required this.reason,
  });

  final String operation;
  final int quantity;
  final String reason;
}
