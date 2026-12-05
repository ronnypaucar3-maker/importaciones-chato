part of '../warehouse_page.dart';

class WarehouseManagementPanel extends StatelessWidget {
  const WarehouseManagementPanel({
    required this.inventory,
    required this.warehouse,
    required this.workflow,
    required this.canCreateOrders,
    required this.canManageLocations,
    required this.canViewCosts,
    super.key,
  });

  final InventoryService inventory;
  final WarehouseService warehouse;
  final PurchaseWorkflowService workflow;
  final bool canCreateOrders;
  final bool canManageLocations;
  final bool canViewCosts;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: _WarehouseSectionTitle(
                        title: 'Órdenes para Almacén',
                        subtitle: 'Prepara órdenes que Pasillo recibirá y registrará.',
                      ),
                    ),
                    if (canCreateOrders)
                      FilledButton.icon(
                        onPressed: () => _prepareOrder(context),
                        icon: const Icon(Icons.add),
                        label: const Text('Solicitar compra'),
                      ),
                  ],
                ),
                if (canCreateOrders)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => _addSupplier(context),
                      icon: const Icon(Icons.storefront_outlined),
                      label: const Text('Registrar proveedor comercial'),
                    ),
                  ),
                const SizedBox(height: 12),
                StreamBuilder<List<WarehouseOrder>>(
                  stream: warehouse.watchOpenOrders(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return _WarehouseError(
                        message:
                            'No se pudieron cargar las órdenes: ${snapshot.error}',
                      );
                    }
                    if (!snapshot.hasData) return const _WarehouseLoading();
                    if (snapshot.data!.isEmpty) {
                      return const _WarehouseEmpty(
                        icon: Icons.assignment_outlined,
                        message: 'No hay órdenes pendientes.',
                      );
                    }
                    return Column(
                      children: snapshot.data!
                          .map(
                            (order) => _ManagementOrderTile(
                              order: order,
                              canProtectLegacyCost:
                                  canViewCosts && !order.costSeparated,
                              onProtectLegacyCost: () =>
                                  _protectLegacyCost(context, order),
                            ),
                          )
                          .toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _WarehouseSectionTitle(
                  title: 'Existencias por ubicación',
                  subtitle: 'Stock separado entre almacén y pasillos.',
                ),
                const SizedBox(height: 8),
                StreamBuilder<List<WarehouseStock>>(
                  stream: warehouse.watchAllStocks(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return _WarehouseError(
                        message:
                            'No se pudieron cargar las existencias: '
                            '${snapshot.error}',
                      );
                    }
                    if (!snapshot.hasData) return const _WarehouseLoading();
                    if (snapshot.data!.isEmpty) {
                      return const _WarehouseEmpty(
                        icon: Icons.inventory_2_outlined,
                        message: 'Aún no hay stock registrado por ubicación.',
                      );
                    }
                    return Column(
                      children: snapshot.data!
                          .map(
                            (stock) => ListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(stock.productName),
                              subtitle: Text(
                                '${stock.sku} · ${stock.locationCode} '
                                '${stock.locationName}\n'
                                '${stock.hasConsistentTracking ? 'Por lote: ${stock.trackedQuantity} u. · Sin lote: ${stock.unassignedQuantity} u.' : 'Requiere conciliación'}',
                              ),
                              trailing: Text(
                                '${stock.quantity} u.',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: _WarehouseSectionTitle(
                        title: 'Ubicaciones',
                        subtitle:
                            'Destinos disponibles para recibir mercadería.',
                      ),
                    ),
                    if (canManageLocations)
                      OutlinedButton.icon(
                        onPressed: () => _addLocation(context),
                        icon: const Icon(Icons.add_location_alt_outlined),
                        label: const Text('Agregar'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                StreamBuilder<List<WarehouseLocation>>(
                  stream: warehouse.watchAllLocations(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return _WarehouseError(
                        message:
                            'No se pudieron cargar las ubicaciones: '
                            '${snapshot.error}',
                      );
                    }
                    if (!snapshot.hasData) return const _WarehouseLoading();
                    if (snapshot.data!.isEmpty) {
                      return const _WarehouseEmpty(
                        icon: Icons.warehouse_outlined,
                        message:
                            'Agrega una ubicación antes de recibir órdenes.',
                      );
                    }
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: snapshot.data!
                          .map(
                            (location) => Chip(
                              avatar: Icon(
                                location.active
                                    ? Icons.location_on_outlined
                                    : Icons.location_off_outlined,
                                size: 18,
                              ),
                              label: Text(
                                location.label,
                                style: TextStyle(
                                  color: location.active
                                      ? _warehouseInk
                                      : _warehouseMuted,
                                ),
                              ),
                              backgroundColor: location.active
                                  ? _warehousePale
                                  : const Color(0xFFF0F2F1),
                            ),
                          )
                          .toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _WarehouseSectionTitle(
                  title: 'Recepciones recientes',
                  subtitle: 'Registros realizados por las cuentas de Pasillo.',
                ),
                const SizedBox(height: 8),
                StreamBuilder<List<WarehouseReceipt>>(
                  stream: warehouse.watchAllReceipts(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return _WarehouseError(
                        message:
                            'No se pudieron cargar las recepciones: ${snapshot.error}',
                      );
                    }
                    if (!snapshot.hasData) return const _WarehouseLoading();
                    final receipts = snapshot.data!.take(5).toList();
                    if (receipts.isEmpty) {
                      return const _WarehouseEmpty(
                        icon: Icons.receipt_long_outlined,
                        message: 'Aún no hay recepciones registradas.',
                      );
                    }
                    return Column(
                      children: receipts
                          .map(
                            (receipt) => _WarehouseReceiptTile(
                              receipt: receipt,
                              showActor: true,
                            ),
                          )
                          .toList(),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _prepareOrder(BuildContext context) async {
    try {
      final catalog = await inventory.watchProductCatalog().first;
      final products = catalog.products;
      if (!context.mounted) return;
      if (catalog.issues.isNotEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(catalog.warningMessage)));
      }
      final active = products.where((product) => product.active).toList();
      if (active.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No hay productos activos para ordenar.'),
          ),
        );
        return;
      }
      final suppliers = await workflow.watchSuppliers().first;
      if (!context.mounted) return;
      if (suppliers.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Primero registra un proveedor activo.'),
          ),
        );
        return;
      }
      final input = await showDialog<_OrderInput>(
        context: context,
        builder: (_) =>
            _PrepareOrderDialog(products: active, suppliers: suppliers),
      );
      if (input == null || !context.mounted) return;
      final orderNumber = await workflow.createPurchaseRequest(
        product: input.product,
        quantity: input.quantity,
        supplier: input.supplier,
        reference: input.reference,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Solicitud $orderNumber enviada a Gerencia General para cotización.',
            ),
          ),
        );
      }
    } on FirebaseException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'No se pudo preparar la orden: ${error.message ?? error.code}',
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

  Future<void> _addSupplier(BuildContext context) async {
    final input = await showDialog<_SupplierInput>(
      context: context,
      builder: (_) => const _AddSupplierDialog(),
    );
    if (input == null || !context.mounted) return;
    try {
      await workflow.createSupplier(name: input.name, email: input.email);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Proveedor comercial registrado.')),
        );
      }
    } on FirebaseException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'No se pudo guardar el proveedor: ${error.message ?? error.code}',
            ),
          ),
        );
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

  Future<void> _protectLegacyCost(
    BuildContext context,
    WarehouseOrder order,
  ) async {
    try {
      await workflow.protectLegacyOrderCost(order.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Costo protegido; la orden ya puede recibir mercancía.',
            ),
          ),
        );
      }
    } on FirebaseException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'No se pudo proteger el costo: ${error.message ?? error.code}',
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

  Future<void> _addLocation(BuildContext context) async {
    final input = await showDialog<_LocationInput>(
      context: context,
      builder: (_) => const _AddLocationDialog(),
    );
    if (input == null || !context.mounted) return;
    try {
      await warehouse.createLocation(
        code: input.code,
        name: input.name,
        zoneType: input.zoneType,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ubicación ${input.code} agregada.')),
        );
      }
    } on FirebaseException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'No se pudo guardar la ubicación: '
              '${error.message ?? error.code}',
            ),
          ),
        );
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
}

class _PrepareOrderDialog extends StatefulWidget {
  const _PrepareOrderDialog({required this.products, required this.suppliers});

  final List<Product> products;
  final List<SupplierProfile> suppliers;

  @override
  State<_PrepareOrderDialog> createState() => _PrepareOrderDialogState();
}

class _PrepareOrderDialogState extends State<_PrepareOrderDialog> {
  final _formKey = GlobalKey<FormState>();
  final _quantity = TextEditingController(text: '1');
  final _reference = TextEditingController();
  late String _productId = widget.products.first.id;
  late String _supplierId = widget.suppliers.first.id;

  @override
  void dispose() {
    _quantity.dispose();
    _reference.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Preparar orden de almacén'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _productId,
                  decoration: const InputDecoration(labelText: 'Producto'),
                  items: widget.products
                      .map(
                        (product) => DropdownMenuItem(
                          value: product.id,
                          child: Text(
                            '${product.sku} · ${product.name}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) =>
                      setState(() => _productId = value ?? _productId),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _quantity,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Cantidad solicitada *',
                    suffixText: 'u.',
                  ),
                  validator: (value) {
                    final quantity = int.tryParse(value?.trim() ?? '');
                    return quantity == null || quantity <= 0
                        ? 'Ingresa una cantidad positiva.'
                        : null;
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _supplierId,
                  decoration: const InputDecoration(labelText: 'Proveedor *'),
                  items: widget.suppliers
                      .map(
                        (supplier) => DropdownMenuItem(
                          value: supplier.id,
                          child: Text(
                            supplier.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) =>
                      setState(() => _supplierId = value ?? _supplierId),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _reference,
                  decoration: const InputDecoration(
                    labelText: 'Referencia de gerencia (opcional)',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton.icon(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              _OrderInput(
                product: widget.products.firstWhere(
                  (product) => product.id == _productId,
                ),
                quantity: int.parse(_quantity.text.trim()),
                supplier: widget.suppliers.firstWhere(
                  (supplier) => supplier.id == _supplierId,
                ),
                reference: _reference.text.trim(),
              ),
            );
          },
          icon: const Icon(Icons.assignment_turned_in_outlined),
          label: const Text('Enviar solicitud'),
        ),
      ],
    );
  }
}

class _AddLocationDialog extends StatefulWidget {
  const _AddLocationDialog();

  @override
  State<_AddLocationDialog> createState() => _AddLocationDialogState();
}

class _AddLocationDialogState extends State<_AddLocationDialog> {
  final _formKey = GlobalKey<FormState>();
  final _code = TextEditingController();
  final _name = TextEditingController();
  String _zoneType = 'warehouse';

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Agregar ubicación'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _code,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Código *',
                hintText: 'A-01',
              ),
              validator: (value) {
                try {
                  normalizeWarehouseCode(value ?? '', 'code');
                  return null;
                } on ArgumentError {
                  return 'Usa letras, números y guiones.';
                }
              },
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: _zoneType,
              decoration: const InputDecoration(labelText: 'Tipo de ubicación'),
              items: const [
                DropdownMenuItem(value: 'warehouse', child: Text('Almacén')),
                DropdownMenuItem(value: 'aisle', child: Text('Pasillo')),
              ],
              onChanged: (value) =>
                  setState(() => _zoneType = value ?? 'warehouse'),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Nombre del estante o zona *',
                hintText: 'Estante 02',
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Ingresa un nombre.'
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
              _LocationInput(
                code: normalizeWarehouseCode(_code.text, 'code'),
                name: _name.text.trim(),
                zoneType: _zoneType,
              ),
            );
          },
          child: const Text('Guardar ubicación'),
        ),
      ],
    );
  }
}

class _OrderInput {
  const _OrderInput({
    required this.product,
    required this.quantity,
    required this.supplier,
    required this.reference,
  });

  final Product product;
  final int quantity;
  final SupplierProfile supplier;
  final String reference;
}

class _SupplierInput {
  const _SupplierInput({required this.name, required this.email});

  final String name;
  final String email;
}

class _AddSupplierDialog extends StatefulWidget {
  const _AddSupplierDialog();

  @override
  State<_AddSupplierDialog> createState() => _AddSupplierDialogState();
}

class _AddSupplierDialogState extends State<_AddSupplierDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Registrar proveedor comercial'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Nombre *'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'Ingresa un nombre.'
                  : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Correo de contacto *',
              ),
              validator: (value) =>
                  RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                      .hasMatch(value?.trim() ?? '')
                  ? null
                  : 'Ingresa un correo válido.',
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
              _SupplierInput(
                name: _name.text.trim(),
                email: _email.text.trim(),
              ),
            );
          },
          child: const Text('Guardar proveedor'),
        ),
      ],
    );
  }
}

class _LocationInput {
  const _LocationInput({
    required this.code,
    required this.name,
    required this.zoneType,
  });

  final String code;
  final String name;
  final String zoneType;
}

class _WarehouseOrderCard extends StatelessWidget {
  const _WarehouseOrderCard({required this.order, required this.onReceive});

  final WarehouseOrder order;
  final VoidCallback onReceive;

  @override
  Widget build(BuildContext context) {
    final remaining = order.remainingQuantity;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.local_shipping_outlined,
                  color: _warehouseGreen,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    order.orderNumber,
                    style: const TextStyle(
                      color: _warehouseInk,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                _StatusBadge(
                  label: order.status == 'partial' ? 'Parcial' : 'Pendiente',
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              order.productName,
              style: const TextStyle(
                color: _warehouseInk,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${order.sku} · ${order.supplier}'
              '${order.reference.isEmpty ? '' : ' · ${order.reference}'}',
              style: const TextStyle(color: _warehouseMuted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Solicitado ${order.quantity} u. · '
                    'Recibido ${order.receivedQuantity} u.',
                    style: const TextStyle(
                      color: _warehouseMuted,
                      fontSize: 12,
                    ),
                  ),
                ),
                Text(
                  'Pendiente $remaining u.',
                  style: const TextStyle(
                    color: _warehouseInk,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: remaining <= 0 ? null : onReceive,
              icon: const Icon(Icons.move_to_inbox_outlined),
              label: const Text('Registrar recepción'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ManagementOrderTile extends StatelessWidget {
  const _ManagementOrderTile({
    required this.order,
    this.canProtectLegacyCost = false,
    this.onProtectLegacyCost,
  });

  final WarehouseOrder order;
  final bool canProtectLegacyCost;
  final VoidCallback? onProtectLegacyCost;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const CircleAvatar(
        backgroundColor: _warehousePale,
        child: Icon(Icons.assignment_outlined, color: _warehouseGreen),
      ),
      title: Text('${order.orderNumber} · ${order.productName}'),
      subtitle: Text(
        '${order.supplier} · ${order.remainingQuantity} u. pendientes · '
        'Preparada por ${order.createdByName}',
      ),
      trailing: canProtectLegacyCost
          ? TextButton(
              onPressed: onProtectLegacyCost,
              child: const Text('Proteger costo'),
            )
          : _StatusBadge(
              label: order.status == 'partial'
                  ? 'Parcial'
                  : order.status == 'delivered'
                  ? 'Entregada'
                  : 'Pendiente',
            ),
    );
  }
}

class _WarehouseReceiptTile extends StatelessWidget {
  const _WarehouseReceiptTile({required this.receipt, this.showActor = false});

  final WarehouseReceipt receipt;
  final bool showActor;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: const CircleAvatar(
        backgroundColor: _warehousePale,
        child: Icon(Icons.receipt_long_outlined, color: _warehouseGreen),
      ),
      title: Text(
        '${receipt.productName} · Recibidas: ${receipt.quantity} u.',
        style: const TextStyle(
          color: _warehouseInk,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Text(
        '${receipt.deliveryDocument} · ${receipt.orderNumber} · '
        'Lote ${receipt.lotCode} · ${receipt.locationCode} '
        '${receipt.locationName} · Vence ${_formatWarehouseDate(receipt.expirationDate)}'
        '${showActor ? ' · ${receipt.actorName}' : ''}',
        style: const TextStyle(color: _warehouseMuted, fontSize: 11),
      ),
      trailing: Text(
        _formatWarehouseDate(receipt.receivedAt),
        style: const TextStyle(color: _warehouseMuted, fontSize: 11),
      ),
    );
  }
}

class _OrderSummary extends StatelessWidget {
  const _OrderSummary({required this.order});

  final WarehouseOrder order;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFFF5F8F6),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.verified_outlined,
                  color: _warehouseGreen,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Orden preparada por ${order.createdByName}',
                    style: const TextStyle(
                      color: _warehouseInk,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              '${order.productName} · ${order.sku}',
              style: const TextStyle(color: _warehouseInk),
            ),
            Text(
              '${order.supplier} · ${order.remainingQuantity} u. pendientes',
              style: const TextStyle(color: _warehouseMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _StockPreview extends StatelessWidget {
  const _StockPreview({required this.before, required this.quantity});

  final int before;
  final int quantity;

  @override
  Widget build(BuildContext context) {
    final values = [
      ('Actual', '$before', Icons.inventory_2_outlined),
      ('Movimiento', '+$quantity', Icons.add_circle_outline),
      ('Después', '${before + quantity}', Icons.check_circle_outline),
    ];
    return Row(
      children: [
        for (var index = 0; index < values.length; index++) ...[
          if (index > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              decoration: BoxDecoration(
                color: _warehousePale,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                children: [
                  Icon(values[index].$3, color: _warehouseGreen, size: 18),
                  const SizedBox(height: 3),
                  Text(
                    values[index].$2,
                    style: const TextStyle(
                      color: _warehouseInk,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    values[index].$1,
                    style: const TextStyle(
                      color: _warehouseMuted,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFFE8F4EE),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        child: Text(
          label,
          style: const TextStyle(
            color: _warehouseGreen,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _WarehouseHeading extends StatelessWidget {
  const _WarehouseHeading({
    required this.eyebrow,
    required this.title,
    required this.subtitle,
  });

  final String eyebrow;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          eyebrow,
          style: const TextStyle(
            color: _warehouseGreen,
            fontSize: 11,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          title,
          style: const TextStyle(
            color: _warehouseInk,
            fontSize: 26,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(subtitle, style: const TextStyle(color: _warehouseMuted)),
      ],
    );
  }
}

class _WarehouseSectionTitle extends StatelessWidget {
  const _WarehouseSectionTitle({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: _warehouseInk,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          subtitle,
          style: const TextStyle(color: _warehouseMuted, fontSize: 12),
        ),
      ],
    );
  }
}

class _WarehouseEmpty extends StatelessWidget {
  const _WarehouseEmpty({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            Icon(icon, color: _warehouseGreen),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(color: _warehouseMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WarehouseError extends StatelessWidget {
  const _WarehouseError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFFFFF3E2),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Text(message, style: const TextStyle(color: Color(0xFF805900))),
      ),
    );
  }
}

class _WarehouseLoading extends StatelessWidget {
  const _WarehouseLoading();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(18),
        child: Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

String _formatWarehouseDate(DateTime date) {
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${twoDigits(date.day)}/${twoDigits(date.month)}/${date.year}';
}
