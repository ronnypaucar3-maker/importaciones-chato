import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/models/product.dart';
import '../../../core/models/user_roles.dart';
import '../../warehouse/models/warehouse_models.dart';
import '../../warehouse/services/warehouse_service.dart';
import '../models/lot_reconciliation.dart';
import '../services/inventory_service.dart';
import '../services/lot_reconciliation_service.dart';

class LotReconciliationPage extends StatefulWidget {
  const LotReconciliationPage({
    required this.user,
    required this.displayName,
    required this.actorRole,
    required this.inventory,
    required this.warehouse,
    required this.reconciliations,
    super.key,
  });

  final User user;
  final String displayName;
  final String actorRole;
  final InventoryService inventory;
  final WarehouseService warehouse;
  final LotReconciliationService reconciliations;

  @override
  State<LotReconciliationPage> createState() => _LotReconciliationPageState();
}

class _LotReconciliationPageState extends State<LotReconciliationPage> {
  final _formKey = GlobalKey<FormState>();
  final List<_LotLineInput> _lines = [];
  String? _productId;
  bool _submitting = false;
  String? _error;

  bool get _isAisle =>
      UserRoles.canonicalize(widget.actorRole) == UserRoles.aisle;

  bool get _isAdministrator =>
      UserRoles.canonicalize(widget.actorRole) == UserRoles.administrator;

  @override
  void initState() {
    super.initState();
    if (_isAisle) _addLine();
  }

  @override
  void dispose() {
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Conciliación de lotes'),
        backgroundColor: const Color(0xFF07382D),
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            _isAisle
                ? 'Registrar conteo físico'
                : _isAdministrator
                ? 'Revisar conciliaciones'
                : 'Supervisar conciliaciones',
            style: const TextStyle(
              color: Color(0xFF17362D),
              fontSize: 24,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _isAisle
                ? 'Registra únicamente lotes y cantidades verificados. '
                      'El total debe coincidir con el stock agregado.'
                : _isAdministrator
                ? 'Aprueba solo solicitudes cuya evidencia física y suma '
                      'sean correctas.'
                : 'Vista de solo lectura; las conciliaciones no se pueden '
                      'aprobar ni modificar desde este rol.',
          ),
          const SizedBox(height: 16),
          if (_error != null) _errorCard(_error!),
          if (_isAisle) ...[
            _buildSubmissionForm(),
            const SizedBox(height: 20),
            const Text(
              'Mis solicitudes',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            _buildRequests(widget.reconciliations.watchMyRequests()),
          ] else
            _buildRequests(widget.reconciliations.watchAllRequests()),
        ],
      ),
    );
  }

  Widget _buildSubmissionForm() {
    return StreamBuilder<ProductCatalog>(
      stream: widget.inventory.watchProductCatalog(),
      builder: (context, productSnapshot) {
        if (productSnapshot.hasError) {
          return _errorCard('No se pudieron leer los productos: '
              '${productSnapshot.error}');
        }
        if (!productSnapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final products = productSnapshot.data!.products
            .where((product) => product.active && product.hasLegacyLotTracking)
            .toList();
        final selected = products
            .where((product) => product.id == _productId)
            .firstOrNull;
        if (selected == null && _productId != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) setState(() => _productId = null);
          });
        }
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selected?.id,
                    decoration: const InputDecoration(
                      labelText: 'Producto histórico',
                      border: OutlineInputBorder(),
                    ),
                    items: products
                        .map(
                          (product) => DropdownMenuItem(
                            value: product.id,
                            child: Text('${product.name} · ${product.sku}'),
                          ),
                        )
                        .toList(),
                    onChanged: _submitting
                        ? null
                        : (value) => setState(() => _productId = value),
                    validator: (value) =>
                        value == null ? 'Selecciona un producto.' : null,
                  ),
                  if (products.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 12),
                      child: Text(
                        'No hay productos activos con contador histórico '
                        'de lotes ausente.',
                      ),
                    ),
                  if (selected != null) ...[
                    const SizedBox(height: 12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.inventory_2_outlined),
                      title: Text('Stock agregado: ${selected.stock} u.'),
                      subtitle: const Text(
                        'No se cambiará este stock. Los lotes deben sumar '
                        'exactamente la cantidad indicada.',
                      ),
                    ),
                    StreamBuilder<List<WarehouseLocation>>(
                      stream: widget.warehouse.watchActiveLocations(),
                      builder: (context, locationSnapshot) {
                        if (locationSnapshot.hasError) {
                          return _errorCard(
                            'No se pudieron leer ubicaciones activas: '
                            '${locationSnapshot.error}',
                          );
                        }
                        if (!locationSnapshot.hasData) {
                          return const Padding(
                            padding: EdgeInsets.all(16),
                            child: Center(
                              child: CircularProgressIndicator(),
                            ),
                          );
                        }
                        return _buildLinesForm(
                          selected,
                          locationSnapshot.data!,
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildLinesForm(
    Product product,
    List<WarehouseLocation> locations,
  ) {
    final sum = _lines.fold<int>(
      0,
      (total, line) => total + (int.tryParse(line.quantity.text) ?? 0),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < _lines.length; index++)
          _buildLine(index, locations),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _submitting ||
                    _lines.length >= LotReconciliationDraft.maxLines
                ? null
                : _addLine,
            icon: const Icon(Icons.add),
            label: const Text('Agregar lote'),
          ),
        ),
        Text(
          'Suma registrada: $sum / ${product.stock} u.',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: sum == product.stock
                ? const Color(0xFF07835F)
                : const Color(0xFF88620B),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _submitting ? null : () => _submit(product, locations),
          icon: _submitting
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.send_outlined),
          label: const Text('Enviar para aprobación'),
        ),
      ],
    );
  }

  Widget _buildLine(int index, List<WarehouseLocation> locations) {
    final line = _lines[index];
    final locationIds = locations.map((location) => location.code).toSet();
    final selectedLocation = locationIds.contains(line.locationId)
        ? line.locationId
        : null;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Lote ${index + 1}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: 'Eliminar línea',
                  onPressed: _submitting || _lines.length == 1
                      ? null
                      : () => _removeLine(index),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            TextFormField(
              controller: line.lotCode,
              enabled: !_submitting,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Código real del lote',
                helperText: 'Tal como aparece en el empaque.',
              ),
              validator: (value) {
                final text = value?.trim().toUpperCase() ?? '';
                if (text.isEmpty || text.length > 40) {
                  return 'Ingresa un código de lote válido.';
                }
                if (!RegExp(r'^[A-Z0-9]+(-[A-Z0-9]+)*$').hasMatch(text)) {
                  return 'Usa letras, números y guiones.';
                }
                return null;
              },
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: line.quantity,
              enabled: !_submitting,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Cantidad contada',
                suffixText: 'u.',
              ),
              validator: (value) {
                final quantity = int.tryParse(value ?? '');
                return quantity == null || quantity <= 0
                    ? 'Ingresa una cantidad positiva.'
                    : null;
              },
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: selectedLocation,
              decoration: const InputDecoration(
                labelText: 'Ubicación física',
              ),
              items: locations
                  .map(
                    (location) => DropdownMenuItem(
                      value: location.code,
                      child: Text(location.label),
                    ),
                  )
                  .toList(),
              onChanged: _submitting
                  ? null
                  : (value) => setState(() => line.locationId = value),
              validator: (value) =>
                  value == null ? 'Selecciona una ubicación.' : null,
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: line.noExpiration,
              onChanged: _submitting
                  ? null
                  : (value) => setState(
                      () => line.noExpiration = value ?? true,
                    ),
              title: const Text('El empaque no indica vencimiento'),
            ),
            if (!line.noExpiration)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  line.expirationDate == null
                      ? 'Seleccionar vencimiento'
                      : 'Vence ${_formatDate(line.expirationDate!)}',
                ),
                trailing: const Icon(Icons.calendar_today_outlined),
                onTap: _submitting ? null : () => _selectDate(line),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _selectDate(_LotLineInput line) async {
    final today = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: line.expirationDate ?? today,
      firstDate: DateTime(today.year - 30),
      lastDate: DateTime(today.year + 50),
    );
    if (selected != null) {
      setState(() => line.expirationDate = selected);
    }
  }

  Future<void> _submit(
    Product product,
    List<WarehouseLocation> locations,
  ) async {
    if (!_formKey.currentState!.validate()) return;
    final locationByCode = {
      for (final location in locations) location.code: location,
    };
    final lines = <LotReconciliationLine>[];
    for (final input in _lines) {
      final code = input.lotCode.text.trim().toUpperCase();
      final quantity = int.parse(input.quantity.text);
      final location = locationByCode[input.locationId];
      if (location == null) {
        setState(() => _error = 'Selecciona una ubicación activa.');
        return;
      }
      if (!input.noExpiration && input.expirationDate == null) {
        setState(
          () => _error =
              'Selecciona el vencimiento o indica que el empaque no lo muestra.',
        );
        return;
      }
      lines.add(
        LotReconciliationLine(
          lotCode: code,
          quantity: quantity,
          expirationDate:
              input.noExpiration ? null : input.expirationDate,
          locationId: location.code,
          locationCode: location.code,
          locationName: location.name,
        ),
      );
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final id = await widget.reconciliations.submit(
        product: product,
        lines: lines,
      );
      for (final line in _lines) {
        line.clear();
      }
      if (!mounted) return;
      setState(() {
        _productId = null;
        _error = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Solicitud $id enviada a Administración.')),
      );
    } on FirebaseException catch (error) {
      if (mounted) setState(() => _error = _firebaseMessage(error));
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on ArgumentError catch (error) {
      if (mounted) setState(() => _error = error.message.toString());
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _buildRequests(
    Stream<List<LotReconciliationRequest>> stream,
  ) {
    return StreamBuilder<List<LotReconciliationRequest>>(
      stream: stream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return _errorCard(
            'No se pudieron leer las conciliaciones: ${snapshot.error}',
          );
        }
        if (!snapshot.hasData) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.data!.isEmpty) {
          return const Card(
            child: ListTile(
              leading: Icon(Icons.inbox_outlined),
              title: Text('No hay conciliaciones registradas.'),
            ),
          );
        }
        return Column(
          children: snapshot.data!
              .map((request) => _requestCard(request))
              .toList(),
        );
      },
    );
  }

  Widget _requestCard(LotReconciliationRequest request) {
    final isPending = request.status == 'pending';
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: ExpansionTile(
        title: Text('${request.productName} · ${request.sku}'),
        subtitle: Text(
          'Stock ${request.stockSnapshot} u. · '
          '${request.lines.length} lotes · ${_statusLabel(request.status)}',
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text('Solicitó ${request.createdByName}'),
          ),
          for (final line in request.lines)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${line.lotCode} · ${line.quantity} u.'),
              subtitle: Text(
                '${line.locationCode} · ${line.locationName} · '
                '${line.expirationDate == null ? 'Vencimiento no indicado' : 'Vence ${_formatDate(line.expirationDate!)}'}',
              ),
            ),
          if (request.reviewReason?.isNotEmpty == true)
            Align(
              alignment: Alignment.centerLeft,
              child: Text('Motivo de revisión: ${request.reviewReason}'),
            ),
          if (_isAdministrator && isPending)
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _review(request, approved: false),
                  icon: const Icon(Icons.close),
                  label: const Text('Rechazar'),
                ),
                FilledButton.icon(
                  onPressed: () => _review(request, approved: true),
                  icon: const Icon(Icons.check),
                  label: const Text('Aprobar conciliación'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _review(
    LotReconciliationRequest request, {
    required bool approved,
  }) async {
    final reason = await _reviewReason(approved);
    if (reason == null || !mounted) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.reconciliations.decide(
        request: request,
        approved: approved,
        reason: reason,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              approved
                  ? 'Conciliación aprobada; el stock agregado se conservó.'
                  : 'Conciliación rechazada.',
            ),
          ),
        );
      }
    } on FirebaseException catch (error) {
      debugPrint(
        'No se pudo ${approved ? 'aprobar' : 'rechazar'} '
        'la conciliación ${request.id}: ${error.code} ${error.message}',
      );
      if (mounted) setState(() => _error = _firebaseMessage(error));
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<String?> _reviewReason(bool approved) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(approved ? 'Aprobar conciliación' : 'Rechazar solicitud'),
        content: TextField(
          controller: controller,
          maxLength: 500,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: approved ? 'Observación opcional' : 'Motivo obligatorio',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              final value = controller.text.trim();
              if (!approved && value.isEmpty) return;
              Navigator.pop(context, value);
            },
            child: Text(approved ? 'Aprobar' : 'Rechazar'),
          ),
        ],
      ),
    );
    controller.dispose();
    return result;
  }

  void _addLine() => setState(() => _lines.add(_LotLineInput()));

  void _removeLine(int index) {
    final line = _lines.removeAt(index);
    line.dispose();
    setState(() {});
  }

  Widget _errorCard(String message) => Card(
    color: const Color(0xFFFFF0EE),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Text(message),
    ),
  );

  String _statusLabel(String status) => switch (status) {
    'pending' => 'Pendiente',
    'approved' => 'Aprobada',
    'rejected' => 'Rechazada',
    _ => status,
  };

  String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/'
      '${date.month.toString().padLeft(2, '0')}/${date.year}';

  String _firebaseMessage(FirebaseException error) => switch (error.code) {
    'permission-denied' =>
      'Firestore denegó la revisión. Las reglas ya están publicadas; confirma '
      'que la sesión tenga rol Administrador activo y que la solicitud siga '
      'pendiente.',
    'unavailable' => 'No hay conexión con Firestore; intenta nuevamente.',
    'unauthenticated' => 'La sesión expiró; vuelve a iniciar sesión.',
    _ => 'No se completó la operación (${error.code}).',
  };
}

class _LotLineInput {
  final TextEditingController lotCode = TextEditingController();
  final TextEditingController quantity = TextEditingController();
  String? locationId;
  DateTime? expirationDate;
  bool noExpiration = true;

  void clear() {
    lotCode.clear();
    quantity.clear();
    locationId = null;
    expirationDate = null;
    noExpiration = true;
  }

  void dispose() {
    lotCode.dispose();
    quantity.dispose();
  }
}
