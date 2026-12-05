part of '../admin_page.dart';

class _AdminUsersPage extends StatefulWidget {
  const _AdminUsersPage({required this.controller});

  final AdminController controller;

  @override
  State<_AdminUsersPage> createState() => _AdminUsersPageState();
}

class _AdminUsersPageState extends State<_AdminUsersPage> {
  final _searchController = TextEditingController();
  String _query = '';
  bool _isWorking = false;
  String? _feedback;
  bool _feedbackIsError = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _createAccount(_NewAccount account) async {
    setState(() {
      _isWorking = true;
      _feedback = null;
    });

    try {
      await widget.controller.createOperationalAccount(
        name: account.name,
        email: account.email,
        password: account.password,
        role: account.role,
      );

      if (!mounted) return;
      setState(() {
        _feedback = 'Cuenta creada para ${account.name}.';
        _feedbackIsError = false;
      });
    } on AdminControllerException catch (error) {
      if (mounted) {
        setState(() {
          _feedback = error.message;
          _feedbackIsError = true;
        });
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(() {
          _feedback = AdminController.firebaseErrorMessage(error);
          _feedbackIsError = true;
        });
      }
    } on StateError catch (error) {
      if (mounted) {
        setState(() {
          _feedback = error.message;
          _feedbackIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _isWorking = false);
    }
  }

  Future<void> _setAccountActive({
    required ManagedAccount account,
    required bool active,
  }) async {
    if (!widget.controller.canManageAccount(account)) {
      setState(() {
        _feedback = 'Este perfil no puede desactivar cuentas de Gerencia o Administración.';
        _feedbackIsError = true;
      });
      return;
    }

    setState(() {
      _isWorking = true;
      _feedback = null;
    });
    try {
      await widget.controller.setAccountActive(
        account: account,
        active: active,
      );
      if (mounted) {
        setState(() {
          _feedback = active ? 'Cuenta activada.' : 'Cuenta desactivada.';
          _feedbackIsError = false;
        });
      }
    } on AdminControllerException catch (error) {
      if (mounted) {
        setState(() {
          _feedback = error.message;
          _feedbackIsError = true;
        });
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(() {
          _feedback = AdminController.firebaseErrorMessage(error);
          _feedbackIsError = true;
        });
      }
    } on StateError catch (error) {
      if (mounted) {
        setState(() {
          _feedback = error.message;
          _feedbackIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _isWorking = false);
    }
  }

  Future<void> _confirmDeleteAccount(ManagedAccount account) async {
    if (_isWorking || !widget.controller.canDeleteAccount(account)) return;

    final name = account.displayName ?? 'Cuenta sin nombre';
    final email = account.email ?? 'sin correo';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar cuenta'),
        content: Text(
          '¿Retirar el acceso de $name ($email) al sistema? '
          'El perfil quedará inactivo y se conservará la auditoría. '
          'En el plan gratuito, también debes eliminar la cuenta manualmente '
          'en Firebase Console > Authentication > Users.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Eliminar cuenta'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _isWorking) return;

    setState(() {
      _isWorking = true;
      _feedback = null;
    });
    try {
      await widget.controller.softDeleteAccount(account: account);
      if (mounted) {
        setState(() {
          _feedback =
              'Se retiró el acceso de $name. Para eliminar su cuenta de Firebase Authentication, bórrala en Firebase Console > Authentication > Users.';
          _feedbackIsError = false;
        });
      }
    } on AdminControllerException catch (error) {
      if (mounted) {
        setState(() {
          _feedback = error.message;
          _feedbackIsError = true;
        });
      }
    } on FirebaseException catch (error) {
      if (mounted) {
        setState(() {
          _feedback = AdminController.firebaseErrorMessage(error);
          _feedbackIsError = true;
        });
      }
    } on StateError catch (error) {
      if (mounted) {
        setState(() {
          _feedback = error.message;
          _feedbackIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _isWorking = false);
    }
  }

  Future<void> _showCreateAccountDialog() async {
    final account = await showDialog<_NewAccount>(
      context: context,
      builder: (context) => const _CreateAccountDialog(),
    );
    if (account != null && mounted) await _createAccount(account);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _PageHeading(
          eyebrow: 'ADMINISTRACIÓN / CONTROL DE ACCESO',
          title: 'Usuarios y permisos',
          subtitle: 'Administra cuentas operativas de la sede principal.',
        ),
        const SizedBox(height: 18),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    const Text(
                      'Equipo de la sede',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: _isWorking ? null : _showCreateAccountDialog,
                      icon: const Icon(Icons.person_add_alt_1),
                      label: const Text('Crear cuenta operativa'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  'Puedes crear cuentas de Caja y Pasillo. Los perfiles Proveedor existentes se conservan para su gestión manual; Gerente General y Administrador se provisionan por separado.',
                  style: TextStyle(color: Color(0xFF61756C), fontSize: 13),
                ),
                if (_feedback != null) ...[
                  const SizedBox(height: 12),
                  _FeedbackBanner(
                    message: _feedback!,
                    isError: _feedbackIsError,
                  ),
                ],
                const SizedBox(height: 16),
                TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value.trim()),
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Buscar por nombre, correo o rol',
                  ),
                ),
                const SizedBox(height: 12),
                _ManagedAccountsStreamBuilder(
                  controller: widget.controller,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return _StreamError(
                        message:
                            'No se pudieron consultar las cuentas: ${snapshot.error}',
                      );
                    }
                    if (!snapshot.hasData) return const _LoadingCard();

                    final users =
                        snapshot.data!.where((account) {
                          final searchable = [
                            account.displayName,
                            account.email,
                            account.role,
                          ].whereType<String>().join(' ').toLowerCase();
                          return searchable.contains(_query.toLowerCase());
                        }).toList()..sort(
                          (a, b) => (a.displayName ?? '').compareTo(
                            b.displayName ?? '',
                          ),
                        );

                    if (users.isEmpty) {
                      return const _EmptyCard(
                        message:
                            'No hay cuentas que coincidan con la búsqueda.',
                      );
                    }

                    return Column(
                      children: users
                          .map(
                            (account) => _ManagedAccountTile(
                              account: account,
                              canManage: widget.controller.canManageAccount(
                                account,
                              ),
                              canDelete: widget.controller.canDeleteAccount(
                                account,
                              ),
                              isWorking: _isWorking,
                              onActiveChanged: (active) => _setAccountActive(
                                account: account,
                                active: active,
                              ),
                              onDelete: () => _confirmDeleteAccount(account),
                            ),
                          )
                          .toList(),
                    );
                  },
                ),
                if (_isWorking) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CreateAccountDialog extends StatefulWidget {
  const _CreateAccountDialog();

  @override
  State<_CreateAccountDialog> createState() => _CreateAccountDialogState();
}

class _CreateAccountDialogState extends State<_CreateAccountDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  String _role = AdminController.operationalRoles.first;
  bool _showPassword = false;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      _NewAccount(
        name: _nameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text,
        role: _role,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Crear cuenta operativa'),
      content: SizedBox(
        width: 440,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _nameController,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Nombre completo',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (value) => (value?.trim().isEmpty ?? true)
                      ? 'Ingresa el nombre.'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Correo de trabajo',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                  validator: (value) {
                    final email = value?.trim() ?? '';
                    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
                        ? null
                        : 'Ingresa un correo válido.';
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _role,
                  decoration: const InputDecoration(
                    labelText: 'Rol',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  items: AdminController.operationalRoles
                      .map(
                        (role) =>
                            DropdownMenuItem(value: role, child: Text(role)),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _role = value);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordController,
                  obscureText: !_showPassword,
                  decoration: InputDecoration(
                    labelText: 'Contraseña temporal',
                    helperText:
                        'Mínimo 6 caracteres; el usuario puede cambiarla.',
                    prefixIcon: const Icon(Icons.lock_outline),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _showPassword = !_showPassword),
                      icon: Icon(
                        _showPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ),
                  validator: (value) =>
                      (value?.length ?? 0) < 6 ? 'Mínimo 6 caracteres.' : null,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Crear cuenta')),
      ],
    );
  }
}

class _NewAccount {
  const _NewAccount({
    required this.name,
    required this.email,
    required this.password,
    required this.role,
  });

  final String name;
  final String email;
  final String password;
  final String role;
}

class _ManagedAccountTile extends StatelessWidget {
  const _ManagedAccountTile({
    required this.account,
    required this.canManage,
    required this.canDelete,
    required this.isWorking,
    required this.onActiveChanged,
    required this.onDelete,
  });

  final ManagedAccount account;
  final bool canManage;
  final bool canDelete;
  final bool isWorking;
  final ValueChanged<bool>? onActiveChanged;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final active = account.active;
    final compact = MediaQuery.sizeOf(context).width < 620;
    final title = account.displayName ?? 'Cuenta sin nombre';
    final email = account.email ?? 'Sin correo';
    final role = account.role ?? 'Sin rol';

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFE5ECE8))),
      ),
      child: Row(
        children: [
          CircleAvatar(
            backgroundColor: const Color(0xFFE5F4ED),
            child: Text(
              title.split(' ').map((part) => part[0]).take(2).join(),
              style: const TextStyle(
                color: _green,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  compact ? '$role · $email' : email,
                  style: const TextStyle(
                    color: Color(0xFF71847B),
                    fontSize: 12,
                  ),
                ),
                if (!compact)
                  Text(role, style: const TextStyle(color: Color(0xFF61756C))),
              ],
            ),
          ),
          _StatusBadge(active: active),
          if (canManage)
            Switch(
              value: active,
              onChanged: isWorking ? null : onActiveChanged,
            ),
          if (canDelete)
            IconButton(
              tooltip: 'Retirar cuenta del sistema',
              onPressed: isWorking ? null : onDelete,
              icon: const Icon(Icons.delete_outline),
            ),
        ],
      ),
    );
  }
}
