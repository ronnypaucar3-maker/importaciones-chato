part of '../../operations/views/operations_page.dart';

class _PurchaseApprovalsPage extends StatelessWidget {
  const _PurchaseApprovalsPage({
    required this.workflow,
    required this.adjustments,
  });

  final PurchaseWorkflowService workflow;
  final StockAdjustmentService adjustments;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _PageHeading(
          eyebrow: 'GERENCIA GENERAL / COMPRAS',
          title: 'Gestión de compras',
          subtitle: 'Registra cotizaciones, decide las compras y confirma la entrega.',
        ),
        const SizedBox(height: 16),
        StreamBuilder<List<WarehouseOrder>>(
          stream: workflow.watchOrdersForManagement(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _ErrorCard(
                message:
                    'No se pudieron cargar las solicitudes: ${snapshot.error}',
              );
            }
            if (!snapshot.hasData) return const _LoadingCard();
            final quoteOrders = snapshot.data!
                .where(
                  (order) => const {
                    'awaiting_quote',
                    'awaiting_provider',
                  }.contains(order.status),
                )
                .toList();
            final approvalOrders = snapshot.data!
                .where((order) => order.status == 'pending_approval')
                .toList();
            final deliveryOrders = snapshot.data!
                .where((order) => order.status == 'approved')
                .toList();
            if (quoteOrders.isEmpty &&
                approvalOrders.isEmpty &&
                deliveryOrders.isEmpty) {
              return const _EmptyCard(
                message:
                    'No hay cotizaciones, aprobaciones ni entregas pendientes.',
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (quoteOrders.isNotEmpty) ...[
                  const _PageHeading(
                    eyebrow: 'COTIZACIONES',
                    title: 'Pendientes de cotizar',
                    subtitle:
                        'Registra disponibilidad, costo y fecha estimada.',
                  ),
                  const SizedBox(height: 8),
                  for (final order in quoteOrders)
                    _ManagerQuoteCard(order: order, workflow: workflow),
                  const SizedBox(height: 16),
                ],
                if (approvalOrders.isNotEmpty) ...[
                  const _PageHeading(
                    eyebrow: 'APROBACIÓN',
                    title: 'Cotizaciones recibidas',
                    subtitle: 'Aprueba o rechaza cada solicitud de compra.',
                  ),
                  const SizedBox(height: 8),
                  for (final order in approvalOrders)
                    _PurchaseApprovalCard(
                      order: order,
                      onDecide: (approved) => _decide(context, order, approved),
                    ),
                  const SizedBox(height: 16),
                ],
                if (deliveryOrders.isNotEmpty) ...[
                  const _PageHeading(
                    eyebrow: 'ENTREGAS',
                    title: 'Compras aprobadas',
                    subtitle: 'Confirma la entrega para que Pasillo la reciba.',
                  ),
                  const SizedBox(height: 8),
                  for (final order in deliveryOrders)
                    _ManagerDeliveryCard(order: order, workflow: workflow),
                ],
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        const _PageHeading(
          eyebrow: 'GERENCIA / INVENTARIO',
          title: 'Ajustes de stock',
          subtitle: 'Aprueba o rechaza los conteos manuales enviados por Administración.',
        ),
        const SizedBox(height: 12),
        StreamBuilder<List<StockAdjustmentRequest>>(
          stream: adjustments.watchPendingRequests(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _ErrorCard(
                message: 'No se pudieron cargar los ajustes: ${snapshot.error}',
              );
            }
            if (!snapshot.hasData) return const _LoadingCard();
            if (snapshot.data!.isEmpty) {
              return const _EmptyCard(
                message: 'No hay ajustes de stock pendientes.',
              );
            }
            return Column(
              children: snapshot.data!
                  .map(
                    (request) => _StockAdjustmentApprovalCard(
                      request: request,
                      service: adjustments,
                    ),
                  )
                  .toList(),
            );
          },
        ),
      ],
    );
  }

  Future<void> _decide(
    BuildContext context,
    WarehouseOrder order,
    bool approved,
  ) async {
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(approved ? 'Aprobar compra' : 'Rechazar compra'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${order.orderNumber} · ${order.productName}'),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              decoration: InputDecoration(
                labelText: approved ? 'Comentario (opcional)' : 'Motivo',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(approved ? 'Aprobar' : 'Rechazar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      reasonController.dispose();
      return;
    }

    try {
      await workflow.decidePurchase(
        orderId: order.id,
        approved: approved,
        reason: reasonController.text,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(approved ? 'Compra aprobada.' : 'Compra rechazada.'),
          ),
        );
      }
    } on FirebaseException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_firebaseMessage(error))));
      }
    } on StateError catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    } finally {
      reasonController.dispose();
    }
  }
}

class _ManagerQuoteCard extends StatelessWidget {
  const _ManagerQuoteCard({required this.order, required this.workflow});

  final WarehouseOrder order;
  final PurchaseWorkflowService workflow;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${order.orderNumber} · ${order.productName}',
              style: const TextStyle(
                color: _ink,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${order.supplier} · ${order.quantity} unidades · '
              'Solicitada por ${order.createdByName}',
              style: const TextStyle(color: _muted),
            ),
            if (order.reference.trim().isNotEmpty)
              Text(
                'Referencia: ${order.reference}',
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => _submit(context, hasStock: false),
                  child: const Text('Sin disponibilidad'),
                ),
                FilledButton(
                  onPressed: () => _submit(context, hasStock: true),
                  child: const Text('Registrar cotización'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit(BuildContext context, {required bool hasStock}) async {
    _ManagerQuote? quote;
    if (hasStock) {
      quote = await showDialog<_ManagerQuote>(
        context: context,
        builder: (_) => const _ManagerQuoteDialog(),
      );
      if (quote == null || !context.mounted) return;
    }

    try {
      await workflow.submitManagerQuote(
        orderId: order.id,
        hasStock: hasStock,
        unitCost: quote?.unitCost,
        expectedDeliveryAt: quote?.expectedDeliveryAt,
      );
    } on FirebaseException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_firebaseMessage(error))));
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

class _ManagerDeliveryCard extends StatelessWidget {
  const _ManagerDeliveryCard({required this.order, required this.workflow});

  final WarehouseOrder order;
  final PurchaseWorkflowService workflow;

  @override
  Widget build(BuildContext context) {
    final unitCost = order.quotedUnitCost;
    return Card(
      child: ListTile(
        title: Text('${order.orderNumber} · ${order.productName}'),
        subtitle: Text(
          '${order.supplier} · ${order.quantity} unidades'
          '${unitCost == null ? '' : ' · ${_money(unitCost)} por unidad'}'
          '${order.expectedDeliveryAt == null ? '' : ' · Entrega estimada ${_workflowDate(order.expectedDeliveryAt!)}'}',
        ),
        trailing: FilledButton(
          onPressed: () => _markDelivered(context),
          child: const Text('Marcar entregado'),
        ),
      ),
    );
  }

  Future<void> _markDelivered(BuildContext context) async {
    try {
      await workflow.markDelivered(order.id);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Orden marcada como entregada.')),
        );
      }
    } on FirebaseException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_firebaseMessage(error))));
      }
    } on StateError catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }
}

class _StockAdjustmentApprovalCard extends StatelessWidget {
  const _StockAdjustmentApprovalCard({
    required this.request,
    required this.service,
  });

  final StockAdjustmentRequest request;
  final StockAdjustmentService service;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              request.productName,
              style: const TextStyle(
                color: _ink,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${request.sku} · Stock: ${request.beforeStock} → '
              '${request.requestedStock}',
              style: const TextStyle(color: _muted),
            ),
            Text(
              'Solicitado por ${request.createdByName} · ${request.reason}',
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => _decide(context, approved: false),
                  child: const Text('Rechazar'),
                ),
                FilledButton(
                  onPressed: () => _decide(context, approved: true),
                  child: const Text('Aprobar ajuste'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _decide(BuildContext context, {required bool approved}) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(approved ? 'Aprobar ajuste' : 'Rechazar ajuste'),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            labelText: approved
                ? 'Comentario (opcional)'
                : 'Motivo del rechazo',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(approved ? 'Aprobar' : 'Rechazar'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      controller.dispose();
      return;
    }
    try {
      await service.decideRequest(
        request: request,
        approved: approved,
        reason: controller.text,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(approved ? 'Ajuste aprobado.' : 'Ajuste rechazado.'),
          ),
        );
      }
    } on FirebaseException catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_firebaseMessage(error))));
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
    } finally {
      controller.dispose();
    }
  }
}

class _PurchaseApprovalCard extends StatelessWidget {
  const _PurchaseApprovalCard({required this.order, required this.onDecide});

  final WarehouseOrder order;
  final ValueChanged<bool> onDecide;

  @override
  Widget build(BuildContext context) {
    final quotedCost = order.quotedUnitCost ?? 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              order.orderNumber,
              style: const TextStyle(
                color: _green,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: .6,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              order.productName,
              style: const TextStyle(
                color: _ink,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 5),
            Text(
              '${order.supplier} · ${order.quantity} unidades · '
              '${_money(quotedCost)} por unidad · '
              'Total ${_money(quotedCost * order.quantity)}',
              style: const TextStyle(color: _muted, height: 1.4),
            ),
            if (order.expectedDeliveryAt != null)
              Text(
                'Entrega estimada: ${_workflowDate(order.expectedDeliveryAt!)}',
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            if (order.reference.trim().isNotEmpty)
              Text(
                'Referencia: ${order.reference}',
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => onDecide(false),
                  child: const Text('Rechazar'),
                ),
                FilledButton.icon(
                  onPressed: () => onDecide(true),
                  icon: const Icon(Icons.check),
                  label: const Text('Aprobar compra'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ManagerQuoteDialog extends StatefulWidget {
  const _ManagerQuoteDialog();

  @override
  State<_ManagerQuoteDialog> createState() => _ManagerQuoteDialogState();
}

class _ManagerQuoteDialogState extends State<_ManagerQuoteDialog> {
  final _formKey = GlobalKey<FormState>();
  final _unitCost = TextEditingController();
  DateTime? _expectedDeliveryAt;
  String? _dateError;

  @override
  void dispose() {
    _unitCost.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Registrar cotización'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _unitCost,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Precio unitario (S/)',
              ),
              validator: (value) {
                final price = double.tryParse(value?.trim() ?? '');
                return price == null || !price.isFinite || price < 0
                    ? 'Ingresa un precio válido.'
                    : null;
              },
            ),
            const SizedBox(height: 12),
            InputDecorator(
              decoration: InputDecoration(
                labelText: 'Fecha estimada de entrega',
                errorText: _dateError,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _expectedDeliveryAt == null
                          ? 'Selecciona una fecha'
                          : _workflowDate(_expectedDeliveryAt!),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Elegir fecha',
                    onPressed: _chooseDate,
                    icon: const Icon(Icons.calendar_month_outlined),
                  ),
                ],
              ),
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
          onPressed: _submit,
          child: const Text('Guardar cotización'),
        ),
      ],
    );
  }

  Future<void> _chooseDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final selected = await showDatePicker(
      context: context,
      initialDate: _expectedDeliveryAt ?? today.add(const Duration(days: 1)),
      firstDate: today,
      lastDate: DateTime(today.year + 2),
    );
    if (selected != null) {
      setState(() {
        _expectedDeliveryAt = selected;
        _dateError = null;
      });
    }
  }

  void _submit() {
    final date = _expectedDeliveryAt;
    setState(() {
      _dateError = date == null ? 'Selecciona la fecha de entrega.' : null;
    });
    if (!_formKey.currentState!.validate() || date == null) return;
    Navigator.pop(
      context,
      _ManagerQuote(
        unitCost: double.parse(_unitCost.text.trim()),
        expectedDeliveryAt: DateTime(date.year, date.month, date.day, 23, 59),
      ),
    );
  }
}

class _ManagerQuote {
  const _ManagerQuote({
    required this.unitCost,
    required this.expectedDeliveryAt,
  });

  final double unitCost;
  final DateTime expectedDeliveryAt;
}

String _workflowDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/${date.year}';
