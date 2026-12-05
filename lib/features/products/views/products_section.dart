part of '../../operations/views/operations_page.dart';

class _ProductsPage extends StatefulWidget {
  const _ProductsPage({
    required this.inventory,
    required this.warehouse,
    required this.canEdit,
    required this.canViewLotBreakdown,
  });

  final InventoryService inventory;
  final WarehouseService warehouse;
  final bool canEdit;
  final bool canViewLotBreakdown;

  @override
  State<_ProductsPage> createState() => _ProductsPageState();
}

class _ProductsPageState extends State<_ProductsPage> {
  final _search = TextEditingController();
  String _query = '';
  String _category = 'Todas';
  bool _showArchived = false;
  String? _error;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _PageHeading(
          eyebrow:
              'CATÁLOGO / ${widget.canEdit ? 'ADMINISTRACIÓN' : 'CONSULTA'}',
          title: 'Productos y categorías',
          subtitle: 'Busca artículos, precios y disponibilidad en tiempo real.',
          action: widget.canEdit
              ? FilledButton.icon(
                  onPressed: _editProduct,
                  icon: const Icon(Icons.add),
                  label: const Text('Nuevo producto'),
                )
              : null,
        ),
        const SizedBox(height: 16),
        if (_error != null) ...[
          _ErrorCard(message: _error!),
          const SizedBox(height: 12),
        ],
        StreamBuilder<ProductCatalog>(
          stream: widget.inventory.watchProductCatalog(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _ErrorCard(
                message:
                    'No se pudieron cargar los productos: '
                    '${snapshot.error}',
              );
            }
            if (!snapshot.hasData) return const _LoadingCard();
            final catalog = snapshot.data!;
            final products = catalog.products
                .where(
                  (product) => _showArchived ? !product.active : product.active,
                )
                .toList();
            final productIssues = catalog.issues
                .where(
                  (issue) => _showArchived
                      ? issue.active == false
                      : issue.active != false,
                )
                .toList();
            final categories =
                [
                      ...products.map((product) => product.category.trim()),
                      ...productIssues.map(
                        (issue) => issue.category?.trim() ?? '',
                      ),
                    ]
                    .where(
                      (category) => category.isNotEmpty && category != 'Todas',
                    )
                    .toSet()
                    .toList()
                  ..sort();
            final selectedCategory =
                _category == 'Todas' || categories.contains(_category)
                ? _category
                : 'Todas';
            final filtered = products.where((product) {
              final query = _query.toLowerCase();
              final matchesQuery =
                  query.isEmpty ||
                  product.name.toLowerCase().contains(query) ||
                  product.sku.toLowerCase().contains(query);
              return matchesQuery &&
                  (selectedCategory == 'Todas' ||
                      product.category.trim() == selectedCategory);
            }).toList();
            final filteredIssues = productIssues.where((issue) {
              final query = _query.toLowerCase();
              final matchesQuery =
                  query.isEmpty ||
                  (issue.name?.toLowerCase().contains(query) ?? false) ||
                  (issue.sku?.toLowerCase().contains(query) ?? false) ||
                  issue.productId.toLowerCase().contains(query);
              return matchesQuery &&
                  (selectedCategory == 'Todas' ||
                      issue.category?.trim() == selectedCategory);
            }).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _ProductIntegrityWarning(issues: catalog.issues),
                if (catalog.issues.isNotEmpty) const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 600;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        SizedBox(
                          width: compact ? constraints.maxWidth : 300,
                          child: TextField(
                            controller: _search,
                            onChanged: (value) =>
                                setState(() => _query = value.trim()),
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              hintText: 'Buscar por nombre o código',
                            ),
                          ),
                        ),
                        SizedBox(
                          width: compact ? constraints.maxWidth : 220,
                          child: DropdownButtonFormField<String>(
                            isExpanded: true,
                            initialValue: selectedCategory,
                            decoration: const InputDecoration(
                              labelText: 'Categoría',
                            ),
                            items: [
                              const DropdownMenuItem(
                                value: 'Todas',
                                child: Text('Todas'),
                              ),
                              ...categories.map(
                                (category) => DropdownMenuItem(
                                  value: category,
                                  child: Text(
                                    category,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (value) =>
                                setState(() => _category = value ?? 'Todas'),
                          ),
                        ),
                        if (widget.canEdit)
                          FilterChip(
                            label: const Text('Archivados'),
                            selected: _showArchived,
                            onSelected: (value) =>
                                setState(() => _showArchived = value),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                if (filtered.isEmpty && filteredIssues.isEmpty)
                  _EmptyCard(
                    message: products.isEmpty && catalog.issues.isNotEmpty
                        ? 'No hay productos válidos para mostrar. Los '
                              'documentos existentes requieren conciliación; '
                              'no agregues productos duplicados.'
                        : _showArchived
                        ? 'No hay productos archivados.'
                        : products.isEmpty
                        ? 'No hay productos para mostrar.'
                        : 'No se encontraron productos con los filtros '
                              'seleccionados.',
                  )
                else
                  Card(
                    child: Column(
                      children: <Widget>[
                        ...filtered.map(
                          (product) => _ProductTile(
                            product: product,
                            warehouse: widget.warehouse,
                            canEdit: widget.canEdit,
                            canViewLotBreakdown: widget.canViewLotBreakdown,
                            onEdit: () => _editProduct(product),
                            onArchive: () =>
                                _toggleActive(product, !product.active),
                          ),
                        ),
                        ...filteredIssues.map(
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

  Future<void> _editProduct([Product? product]) async {
    late final List<String> categories;
    try {
      categories = await widget.inventory.getProductCategories();
    } on FirebaseException catch (error) {
      if (mounted) setState(() => _error = _firebaseMessage(error));
      return;
    }
    if (!mounted) return;
    final input = await showDialog<_ProductInput>(
      context: context,
      builder: (_) =>
          _ProductDialog(product: product, cost: 0, categories: categories),
    );
    if (input == null || !mounted) return;
    try {
      await widget.inventory.saveProduct(
        id: product?.id,
        sku: input.sku,
        name: input.name,
        description: input.description,
        category: input.category,
        cost: input.cost,
        price: input.price,
        minStock: input.minStock,
        maxStock: input.maxStock,
        initialStock: input.initialStock,
        imageUrl: input.removeImage ? null : product?.imageUrl,
        imageBytes: input.imageBytes,
        removeImage: input.removeImage,
      );
      if (mounted) _showMessage('Producto guardado.');
    } on FirebaseException catch (error) {
      if (mounted) setState(() => _error = _firebaseMessage(error));
    } on StateError catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _toggleActive(Product product, bool active) async {
    try {
      await widget.inventory.setProductActive(product, active);
      if (mounted) {
        _showMessage(active ? 'Producto restaurado.' : 'Producto archivado.');
      }
    } on FirebaseException catch (error) {
      if (mounted) setState(() => _error = _firebaseMessage(error));
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({
    required this.product,
    required this.warehouse,
    required this.canEdit,
    required this.canViewLotBreakdown,
    required this.onEdit,
    required this.onArchive,
  });

  final Product product;
  final WarehouseService warehouse;
  final bool canEdit;
  final bool canViewLotBreakdown;
  final VoidCallback onEdit;
  final VoidCallback onArchive;

  @override
  Widget build(BuildContext context) {
    final leading = Container(
      width: 48,
      height: 48,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xFFE5F4ED),
        borderRadius: BorderRadius.circular(12),
      ),
      child: product.imageUrl?.isNotEmpty == true
          ? Image.network(
              product.imageUrl!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => product.imageBase64?.isNotEmpty == true
                  ? Image.memory(
                      base64Decode(product.imageBase64!),
                      fit: BoxFit.cover,
                    )
                  : Icon(
                      product.isLowStock
                          ? Icons.warning_amber_outlined
                          : Icons.inventory_2_outlined,
                      color: product.isLowStock
                          ? const Color(0xFF88620B)
                          : _green,
                    ),
            )
          : product.imageBase64?.isNotEmpty == true
          ? Image.memory(base64Decode(product.imageBase64!), fit: BoxFit.cover)
          : Icon(
              product.isLowStock
                  ? Icons.warning_amber_outlined
                  : Icons.inventory_2_outlined,
              color: product.isLowStock ? const Color(0xFF88620B) : _green,
            ),
    );
    final details = [
      if (product.description.trim().isNotEmpty) product.description.trim(),
      '${product.sku} · ${product.category} · Stock ${product.stock}',
      if (product.hasLegacyLotTracking)
        'Contador de lotes ausente (esquema histórico)',
    ].join('\n');
    final actions = Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          _money(product.price),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        if (canEdit) ...[
          IconButton(
            tooltip: 'Editar producto',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: product.active
                ? 'Archivar producto'
                : 'Restaurar producto',
            onPressed: onArchive,
            icon: Icon(
              product.active
                  ? Icons.archive_outlined
                  : Icons.unarchive_outlined,
            ),
          ),
        ],
      ],
    );
    if (!canViewLotBreakdown) {
      return ListTile(
        leading: leading,
        title: Text(product.name),
        subtitle: Text(details, maxLines: 4, overflow: TextOverflow.ellipsis),
        trailing: actions,
      );
    }

    return Row(
      children: [
        Expanded(
          child: ExpansionTile(
            leading: leading,
            title: Text(product.name),
            subtitle: Text(
              details,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
            children: [
              _ProductLotBreakdownPanel(product: product, warehouse: warehouse),
            ],
          ),
        ),
        actions,
      ],
    );
  }
}

class _ProductDialog extends StatefulWidget {
  const _ProductDialog({
    required this.product,
    required this.cost,
    required this.categories,
  });

  final Product? product;
  final double cost;
  final List<String> categories;

  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  final _formKey = GlobalKey<FormState>();
  final _imagePicker = ImagePicker();
  Uint8List? _selectedImageBytes;
  bool _selectingImage = false;
  bool _removeSelectedImage = false;
  late final _sku = TextEditingController(text: widget.product?.sku ?? '');
  late final _name = TextEditingController(text: widget.product?.name ?? '');
  late final _description = TextEditingController(
    text: widget.product?.description ?? '',
  );
  final _newCategory = TextEditingController();
  late final _cost = TextEditingController(
    text: widget.product == null ? '' : widget.cost.toStringAsFixed(2),
  );
  late final _price = TextEditingController(
    text: widget.product?.price.toStringAsFixed(2) ?? '',
  );
  late final _minStock = TextEditingController(
    text: widget.product?.minStock.toString() ?? '',
  );
  late final _maxStock = TextEditingController(
    text: widget.product?.maxStock?.toString() ?? '',
  );
  late final _initialStock = TextEditingController();
  final _costFocus = FocusNode();
  final _minStockFocus = FocusNode();
  final _initialStockFocus = FocusNode();
  String? _selectedCategory;

  @override
  void initState() {
    super.initState();
    _costFocus.addListener(_onNumericFieldFocusChanged);
    _minStockFocus.addListener(_onNumericFieldFocusChanged);
    _initialStockFocus.addListener(_onNumericFieldFocusChanged);
    final category = widget.product?.category.trim();
    _selectedCategory = category == null || category.isEmpty ? null : category;
  }

  void _onNumericFieldFocusChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _pickImage(ImageSource source) async {
    if (_selectingImage) return;
    setState(() => _selectingImage = true);
    try {
      final file = await _imagePicker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1200,
        maxHeight: 1200,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _selectedImageBytes = bytes;
        _removeSelectedImage = false;
      });
    } finally {
      if (mounted) setState(() => _selectingImage = false);
    }
  }

  @override
  void dispose() {
    _costFocus.removeListener(_onNumericFieldFocusChanged);
    _minStockFocus.removeListener(_onNumericFieldFocusChanged);
    _initialStockFocus.removeListener(_onNumericFieldFocusChanged);
    _costFocus.dispose();
    _minStockFocus.dispose();
    _initialStockFocus.dispose();
    _sku.dispose();
    _name.dispose();
    _description.dispose();
    _newCategory.dispose();
    _cost.dispose();
    _price.dispose();
    _minStock.dispose();
    _maxStock.dispose();
    _initialStock.dispose();
    super.dispose();
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Campo obligatorio.' : null;

  String? _skuValidator(String? value) {
    final requiredError = _required(value);
    if (requiredError != null) return requiredError;
    return RegExp(r'^\d+$').hasMatch(value!.trim())
        ? null
        : 'El código solo puede contener números.';
  }

  String? _number(String? value) {
    final number = double.tryParse(value?.trim() ?? '');
    return number == null || number < 0 ? 'Ingresa un número válido.' : null;
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final category = _selectedCategory == ''
        ? _newCategory.text.trim()
        : _selectedCategory!.trim();
    Navigator.pop(
      context,
      _ProductInput(
        sku: _sku.text.trim(),
        name: _name.text.trim(),
        description: _description.text.trim(),
        category: category,
        cost: widget.product == null
            ? double.tryParse(_cost.text.trim())
            : null,
        price: double.parse(_price.text.trim()),
        minStock: int.tryParse(_minStock.text.trim()) ?? 0,
        maxStock:
            int.tryParse(_maxStock.text.trim()) ??
            (widget.product == null ? 0 : null),
        initialStock: widget.product == null
            ? int.tryParse(_initialStock.text.trim()) ?? 0
            : 0,
        imageBytes: _selectedImageBytes,
        removeImage: _removeSelectedImage,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.product != null;
    final categories = widget.categories.toSet();
    final currentCategory = widget.product?.category.trim();
    if (currentCategory != null && currentCategory.isNotEmpty) {
      categories.add(currentCategory);
    }
    final sortedCategories = categories.toList()..sort();
    return AlertDialog(
      title: Text(existing ? 'Editar producto' : 'Nuevo producto'),
      content: SizedBox(
        width: 480,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Foto del producto',
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(color: _ink, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF7FAF8),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFDCE7E1)),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 112,
                        height: 112,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE5F4ED),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: _selectedImageBytes != null
                            ? Image.memory(
                                _selectedImageBytes!,
                                fit: BoxFit.cover,
                              )
                            : !_removeSelectedImage &&
                                  widget.product?.imageUrl?.isNotEmpty == true
                            ? Image.network(
                                widget.product!.imageUrl!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const Icon(
                                  Icons.inventory_2_outlined,
                                  size: 38,
                                  color: _green,
                                ),
                              )
                            : !_removeSelectedImage &&
                                  widget.product?.imageBase64?.isNotEmpty ==
                                      true
                            ? Image.memory(
                                base64Decode(widget.product!.imageBase64!),
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const Icon(
                                  Icons.inventory_2_outlined,
                                  size: 38,
                                  color: _green,
                                ),
                              )
                            : const Icon(
                                Icons.inventory_2_outlined,
                                size: 38,
                                color: _green,
                              ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          FilledButton.icon(
                            onPressed: _selectingImage
                                ? null
                                : () => _pickImage(ImageSource.camera),
                            icon: const Icon(Icons.photo_camera_outlined),
                            label: const Text('Tomar foto'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _selectingImage
                                ? null
                                : () => _pickImage(ImageSource.gallery),
                            icon: const Icon(Icons.photo_library_outlined),
                            label: const Text('Subir foto'),
                          ),
                          if (_selectedImageBytes != null ||
                              widget.product?.imageUrl?.isNotEmpty == true)
                            IconButton(
                              tooltip: 'Quitar foto',
                              onPressed: () => setState(() {
                                _selectedImageBytes = null;
                                _removeSelectedImage = true;
                              }),
                              icon: const Icon(Icons.delete_outline),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _sku,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(labelText: 'Código / SKU'),
                  validator: _skuValidator,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  validator: _required,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _description,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Descripción',
                    alignLabelWithHint: true,
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _selectedCategory,
                  decoration: const InputDecoration(
                    labelText: 'Categoría',
                    helperText: 'Elige una existente o crea una nueva.',
                  ),
                  items: [
                    ...sortedCategories.map(
                      (category) => DropdownMenuItem(
                        value: category,
                        child: Text(category, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Crear categoría nueva'),
                    ),
                  ],
                  onChanged: (value) =>
                      setState(() => _selectedCategory = value),
                  validator: (value) =>
                      value == null ? 'Selecciona una categoría.' : null,
                ),
                if (_selectedCategory == '') ...[
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _newCategory,
                    decoration: const InputDecoration(
                      labelText: 'Nombre de la nueva categoría',
                    ),
                    validator: _required,
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    if (!existing) ...[
                      Expanded(
                        child: TextFormField(
                          controller: _cost,
                          focusNode: _costFocus,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: InputDecoration(
                            labelText: 'Costo inicial (S/)',
                            hintText: _costFocus.hasFocus ? null : '0.00',
                          ),
                          validator: _number,
                        ),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: TextFormField(
                        controller: _price,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Precio de venta',
                        ),
                        validator: _number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _maxStock,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Stock máximo (0 = sin límite)',
                  ),
                  validator: (value) {
                    final input = value?.trim() ?? '';
                    if (input.isEmpty) return null;
                    final parsed = int.tryParse(input);
                    if (parsed == null || parsed < 0) {
                      return 'Ingresa un entero no negativo.';
                    }
                    final minimum = int.tryParse(_minStock.text.trim()) ?? 0;
                    return parsed > 0 && parsed < minimum
                        ? 'Debe ser mayor o igual al mínimo.'
                        : null;
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _minStock,
                        focusNode: _minStockFocus,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Stock mínimo',
                          hintText: _minStockFocus.hasFocus ? null : '0',
                        ),
                        validator: (value) {
                          final input = value?.trim() ?? '';
                          if (input.isEmpty) return null;
                          final parsed = int.tryParse(input);
                          return parsed == null || parsed < 0
                              ? 'Ingresa un entero válido.'
                              : null;
                        },
                      ),
                    ),
                    if (!existing) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _initialStock,
                          focusNode: _initialStockFocus,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Stock inicial',
                            hintText: _initialStockFocus.hasFocus ? null : '0',
                          ),
                          validator: (value) {
                            final input = value?.trim() ?? '';
                            if (input.isEmpty) return null;
                            final parsed = int.tryParse(input);
                            return parsed == null || parsed < 0
                                ? 'Ingresa un entero válido.'
                                : null;
                          },
                        ),
                      ),
                    ],
                  ],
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
        FilledButton(onPressed: _submit, child: const Text('Guardar')),
      ],
    );
  }
}

class _ProductInput {
  const _ProductInput({
    required this.sku,
    required this.name,
    required this.description,
    required this.category,
    required this.cost,
    required this.price,
    required this.minStock,
    required this.maxStock,
    required this.initialStock,
    this.imageBytes,
    this.removeImage = false,
  });

  final String sku;
  final String name;
  final String description;
  final String category;
  final double? cost;
  final double price;
  final int minStock;
  final int? maxStock;
  final int initialStock;
  final Uint8List? imageBytes;
  final bool removeImage;
}
