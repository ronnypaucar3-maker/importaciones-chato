part of '../warehouse_page.dart';

class WarehousePage extends StatelessWidget {
  const WarehousePage({
    required this.warehouse,
    required this.inventory,
    super.key,
  });

  final WarehouseService warehouse;
  final InventoryService inventory;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _WarehouseHeading(
          eyebrow: 'RECEPCIÓN · PASILLO',
          title: 'Almacén',
          subtitle:
              'Recibe órdenes preparadas por Gerencia y registra lote, '
              'vencimiento y ubicación.',
        ),
        const SizedBox(height: 18),
        if (warehouse.actorRole == 'Pasillo')
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: () => _transferStock(context),
              icon: const Icon(Icons.swap_horiz),
              label: const Text('Trasladar a pasillo'),
            ),
          ),
        if (warehouse.actorRole == 'Pasillo') const SizedBox(height: 12),
        const _WarehouseSectionTitle(
          title: 'Órdenes por recibir',
          subtitle:
              'Solo aparecen órdenes pendientes o parcialmente recibidas.',
        ),
        StreamBuilder<List<WarehouseOrder>>(
          stream: warehouse.watchOpenOrders(),
          builder: (context, ordersSnapshot) {
            if (ordersSnapshot.hasError) {
              return _WarehouseError(
                message:
                    'No se pudieron cargar las órdenes: '
                    '${ordersSnapshot.error}',
              );
            }
            if (!ordersSnapshot.hasData) return const _WarehouseLoading();
            final orders = ordersSnapshot.data!;
            if (orders.isEmpty) {
              return const _WarehouseEmpty(
                icon: Icons.task_alt_outlined,
                message: 'No hay órdenes pendientes de recepción.',
              );
            }
            return Column(
              children: [
                for (final order in orders)
                  _WarehouseOrderCard(
                    order: order,
                    onReceive: () => _receive(context, order),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        const _WarehouseSectionTitle(
          title: 'Existencias por ubicación',
          subtitle:
              'Consulta cuánto producto hay en almacén y en cada pasillo.',
        ),
        StreamBuilder<List<WarehouseStock>>(
          stream: warehouse.watchAllStocks(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _WarehouseError(
                message:
                    'No se pudieron cargar las existencias: ${snapshot.error}',
              );
            }
            if (!snapshot.hasData) return const _WarehouseLoading();
            if (snapshot.data!.isEmpty) {
              return const _WarehouseEmpty(
                icon: Icons.inventory_2_outlined,
                message: 'Aún no hay stock distribuido por ubicación.',
              );
            }
            return Card(
              child: Column(
                children: snapshot.data!
                    .map(
                      (stock) => ListTile(
                        leading: const Icon(
                          Icons.location_on_outlined,
                          color: _warehouseGreen,
                        ),
                        title: Text(stock.productName),
                        subtitle: Text(
                          '${stock.sku} · ${stock.locationCode} '
                          '${stock.locationName}\n'
                          '${stock.hasConsistentTracking ? 'Por lote: ${stock.trackedQuantity} u. · Sin lote: ${stock.unassignedQuantity} u.' : 'Requiere conciliación'}',
                        ),
                        trailing: Text(
                          '${stock.quantity} u.',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    )
                    .toList(),
              ),
            );
          },
        ),
        const SizedBox(height: 18),
        const _WarehouseSectionTitle(
          title: 'Traslados recientes',
          subtitle: 'Movimientos de almacén hacia pasillo con responsable.',
        ),
        StreamBuilder<List<WarehouseTransfer>>(
          stream: warehouse.watchRecentTransfers(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _WarehouseError(
                message:
                    'No se pudieron cargar los traslados: ${snapshot.error}',
              );
            }
            if (!snapshot.hasData) return const _WarehouseLoading();
            final transfers = snapshot.data!.take(10).toList();
            if (transfers.isEmpty) {
              return const _WarehouseEmpty(
                icon: Icons.swap_horiz,
                message: 'Todavía no hay traslados registrados.',
              );
            }
            return Card(
              child: Column(
                children: transfers
                    .map(
                      (transfer) => ListTile(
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
        const SizedBox(height: 18),
        const _WarehouseSectionTitle(
          title: 'Mis recepciones',
          subtitle: 'Actividad registrada por tu cuenta.',
        ),
        StreamBuilder<List<WarehouseReceipt>>(
          stream: warehouse.watchMyReceipts(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _WarehouseError(
                message: 'No se pudo cargar tu historial: ${snapshot.error}',
              );
            }
            if (!snapshot.hasData) return const _WarehouseLoading();
            final receipts = snapshot.data!.take(10).toList();
            if (receipts.isEmpty) {
              return const _WarehouseEmpty(
                icon: Icons.inventory_2_outlined,
                message: 'Aún no has registrado recepciones.',
              );
            }
            return Card(
              child: Column(
                children: [
                  for (var index = 0; index < receipts.length; index++) ...[
                    if (index > 0) const Divider(height: 1, indent: 64),
                    _WarehouseReceiptTile(receipt: receipts[index]),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Future<void> _transferStock(BuildContext context) async {
    try {
      final catalog = await inventory.watchProductCatalog().first;
      final products = catalog.products
          .where(
            (product) =>
                product.active && product.hasConsistentLotTracking,
          )
          .toList();
      if (!context.mounted) return;
      if (catalog.issues.isNotEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(catalog.warningMessage)));
      }
      if (catalog.legacyLotTrackingProducts.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${catalog.legacyLotTrackingProducts.length} productos '
              'históricos no tienen un lote y una ubicación de origen '
              'registrados; no se ofrecen para traslado.',
            ),
          ),
        );
      }
      final locations = await warehouse.getActiveLocations();
      if (!context.mounted) return;
      final warehouses = locations
          .where((location) => location.zoneType == 'warehouse')
          .toList();
      final aisles = locations
          .where((location) => location.zoneType == 'aisle')
          .toList();
      if (products.isEmpty || warehouses.isEmpty || aisles.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Se requiere un producto activo con desglose por lote '
              'conciliado, un almacén y un pasillo.',
            ),
          ),
        );
        return;
      }
      final input = await showDialog<_WarehouseTransferInput>(
        context: context,
        builder: (_) => _WarehouseTransferDialog(
          products: products,
          warehouses: warehouses,
          aisles: aisles,
        ),
      );
      if (input == null || !context.mounted) return;
      await warehouse.transferStock(
        product: input.product,
        quantity: input.quantity,
        from: input.from,
        to: input.to,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Traslado registrado correctamente.')),
        );
      }
    } on FirebaseException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message ?? error.code)));
      }
    } on StateError catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } on ArgumentError catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message.toString())));
      }
    }
  }

  Future<void> _receive(BuildContext context, WarehouseOrder order) async {
    try {
      final locations = (await warehouse.getActiveLocations())
          .where((location) => location.zoneType == 'warehouse')
          .toList();
      if (!context.mounted) return;
      if (locations.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Gerencia debe registrar una ubicación activa de Almacén antes de recibir.',
            ),
          ),
        );
        return;
      }

      final currentStock = await warehouse.getProductStock(order.productId);
      if (!context.mounted) return;
      final result = await showDialog<WarehouseReceiptResult>(
        context: context,
        builder: (_) => WarehouseReceiptDialog(
          order: order,
          locations: locations,
          currentStock: currentStock,
          onReceive:
              ({
                required quantity,
                required deliveryDocument,
                required lotCode,
                required expirationDate,
                required location,
              }) => warehouse.receiveOrder(
                order: order,
                quantity: quantity,
                deliveryDocument: deliveryDocument,
                lotCode: lotCode,
                expirationDate: expirationDate,
                location: location,
              ),
        ),
      );
      if (result != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Recepción ${result.deliveryDocument} guardada: '
              '${result.receivedQuantity} u. · stock '
              '${result.beforeStock} → ${result.afterStock}.',
            ),
          ),
        );
      }
    } on FirebaseException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'No se pudo abrir la recepción: ${error.message ?? error.code}',
            ),
          ),
        );
      }
    } on StateError catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }
}

class _WarehouseTransferDialog extends StatefulWidget {
  const _WarehouseTransferDialog({
    required this.products,
    required this.warehouses,
    required this.aisles,
  });

  final List<Product> products;
  final List<WarehouseLocation> warehouses;
  final List<WarehouseLocation> aisles;

  @override
  State<_WarehouseTransferDialog> createState() =>
      _WarehouseTransferDialogState();
}

class _WarehouseTransferDialogState extends State<_WarehouseTransferDialog> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController(text: '1');
  final _scanCode = TextEditingController();
  late String _productId = widget.products.first.id;
  late String _fromCode = widget.warehouses.first.code;
  late String _toCode = widget.aisles.first.code;
  String? _scanError;

  @override
  void dispose() {
    _quantity.dispose();
    _scanCode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Trasladar a pasillo'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _scanCode,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Escanear SKU o escribir código',
                helperText: 'El escáner puede enviar el código como teclado.',
                errorText: _scanError,
                prefixIcon: const Icon(Icons.qr_code_scanner),
              ),
              onSubmitted: _findProduct,
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _productId,
              decoration: const InputDecoration(labelText: 'Producto'),
              items: widget.products
                  .map(
                    (product) => DropdownMenuItem(
                      value: product.id,
                      child: Text('${product.sku} · ${product.name}'),
                    ),
                  )
                  .toList(),
              onChanged: (value) =>
                  setState(() => _productId = value ?? _productId),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _fromCode,
              decoration: const InputDecoration(labelText: 'Desde almacén'),
              items: widget.warehouses
                  .map(
                    (location) => DropdownMenuItem(
                      value: location.code,
                      child: Text(location.label),
                    ),
                  )
                  .toList(),
              onChanged: (value) =>
                  setState(() => _fromCode = value ?? _fromCode),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _toCode,
              decoration: const InputDecoration(labelText: 'Hacia pasillo'),
              items: widget.aisles
                  .map(
                    (location) => DropdownMenuItem(
                      value: location.code,
                      child: Text(location.label),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _toCode = value ?? _toCode),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _quantity,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Cantidad'),
              validator: (value) {
                final number = int.tryParse(value?.trim() ?? '');
                return number == null || number <= 0
                    ? 'Ingresa una cantidad positiva.'
                    : null;
              },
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
              _WarehouseTransferInput(
                product: widget.products.firstWhere(
                  (product) => product.id == _productId,
                ),
                quantity: int.parse(_quantity.text.trim()),
                from: widget.warehouses.firstWhere(
                  (location) => location.code == _fromCode,
                ),
                to: widget.aisles.firstWhere(
                  (location) => location.code == _toCode,
                ),
              ),
            );
          },
          child: const Text('Registrar traslado'),
        ),
      ],
    );
  }

  void _findProduct(String code) {
    final normalized = code.trim().toLowerCase();
    final matches = widget.products.where(
      (product) => product.sku.trim().toLowerCase() == normalized,
    );
    setState(() {
      if (matches.isEmpty) {
        _scanError = 'No se encontró un producto con ese código.';
      } else {
        _productId = matches.first.id;
        _scanError = null;
        _scanCode.clear();
      }
    });
  }
}

class _WarehouseTransferInput {
  const _WarehouseTransferInput({
    required this.product,
    required this.quantity,
    required this.from,
    required this.to,
  });

  final Product product;
  final int quantity;
  final WarehouseLocation from;
  final WarehouseLocation to;
}

typedef ReceiveWarehouseOrder = Future<WarehouseReceiptResult> Function({
  required int quantity,
  required String deliveryDocument,
  required String lotCode,
  required DateTime expirationDate,
  required WarehouseLocation location,
});

class WarehouseReceiptDialog extends StatefulWidget {
  const WarehouseReceiptDialog({
    required this.order,
    required this.locations,
    required this.currentStock,
    required this.onReceive,
    super.key,
  });

  final WarehouseOrder order;
  final List<WarehouseLocation> locations;
  final int currentStock;
  final ReceiveWarehouseOrder onReceive;

  @override
  State<WarehouseReceiptDialog> createState() => _WarehouseReceiptDialogState();
}

class _WarehouseReceiptDialogState extends State<WarehouseReceiptDialog> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController();
  final _deliveryDocument = TextEditingController();
  final _lotCode = TextEditingController();
  DateTime? _expirationDate;
  String? _locationCode;
  String? _dateError;
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _quantity.text = widget.order.remainingQuantity.toString();
    _locationCode = widget.locations.first.code;
  }

  @override
  void dispose() {
    _quantity.dispose();
    _deliveryDocument.dispose();
    _lotCode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final quantity = int.tryParse(_quantity.text.trim()) ?? 0;
    return AlertDialog(
      title: Text('Recibir ${widget.order.orderNumber}'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                _OrderSummary(order: widget.order),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _quantity,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Cantidad recibida *',
                    suffixText: 'u.',
                  ),
                  onChanged: (_) => setState(() {}),
                  validator: (value) {
                    final parsed = int.tryParse(value?.trim() ?? '');
                    if (parsed == null || parsed <= 0) {
                      return 'Ingresa una cantidad positiva.';
                    }
                    if (parsed > widget.order.remainingQuantity) {
                      return 'Máximo ${widget.order.remainingQuantity} u. pendientes.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _deliveryDocument,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Documento de entrega *',
                    hintText: 'GR-000041',
                  ),
                  validator: (value) => _codeError(value, 'documento'),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _lotCode,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Código de lote *',
                    hintText: 'LC-2610',
                  ),
                  validator: (value) => _codeError(value, 'lote'),
                ),
                const SizedBox(height: 10),
                InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'Fecha de vencimiento *',
                    errorText: _dateError,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: Color(0xFFDCE7E1)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _expirationDate == null
                              ? 'Selecciona la fecha'
                              : _formatWarehouseDate(_expirationDate!),
                          style: TextStyle(
                            color: _expirationDate == null
                                ? _warehouseMuted
                                : _warehouseInk,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Elegir vencimiento',
                        onPressed: _saving ? null : _selectExpirationDate,
                        icon: const Icon(Icons.calendar_month_outlined),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _locationCode,
                  decoration: const InputDecoration(
                    labelText: 'Ubicación destino *',
                  ),
                  items: widget.locations
                      .map(
                        (location) => DropdownMenuItem(
                          value: location.code,
                          child: Text(
                            location.label,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _locationCode = value),
                  validator: (value) =>
                      value == null ? 'Selecciona una ubicación.' : null,
                ),
                const SizedBox(height: 14),
                _StockPreview(before: widget.currentStock, quantity: quantity),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  _WarehouseError(message: _error!),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.fact_check_outlined),
          label: const Text('Confirmar recepción'),
        ),
      ],
    );
  }

  Future<void> _selectExpirationDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final selected = await showDatePicker(
      context: context,
      initialDate: _expirationDate ?? today.add(const Duration(days: 30)),
      firstDate: today,
      lastDate: DateTime(today.year + 30),
    );
    if (selected != null) {
      setState(() {
        _expirationDate = selected;
        _dateError = null;
      });
    }
  }

  Future<void> _submit() async {
    setState(() {
      _error = null;
      _dateError = _expirationDate == null
          ? 'Selecciona la fecha de vencimiento.'
          : null;
    });
    if (!_formKey.currentState!.validate() ||
        _expirationDate == null ||
        _locationCode == null) {
      return;
    }

    final location = widget.locations.firstWhere(
      (candidate) => candidate.code == _locationCode,
    );
    setState(() => _saving = true);
    try {
      final result = await widget.onReceive(
        quantity: int.parse(_quantity.text.trim()),
        deliveryDocument: _deliveryDocument.text.trim(),
        lotCode: _lotCode.text.trim(),
        expirationDate: _expirationDate!,
        location: location,
      );
      if (mounted) Navigator.pop(context, result);
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(
          () => _error =
              'Firebase no pudo guardar la recepción: '
              '${error.message ?? error.code}',
        );
      }
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on ArgumentError catch (error) {
      if (mounted) setState(() => _error = error.message.toString());
    } catch (error, stackTrace) {
      debugPrint('No se pudo guardar la recepción: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        setState(() => _error = 'No se pudo guardar la recepción: $error');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String? _codeError(String? value, String label) {
    try {
      normalizeWarehouseCode(value ?? '', label);
      return null;
    } on ArgumentError {
      return 'Usa letras, números y guiones, sin espacios.';
    }
  }
}
