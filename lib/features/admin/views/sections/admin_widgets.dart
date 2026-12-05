part of '../admin_page.dart';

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
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5F4ED),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: _green),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF61756C),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              value,
              style: const TextStyle(
                color: Color(0xFF17362D),
                fontSize: 30,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              detail,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFF71847B), fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricError extends StatelessWidget {
  const _MetricError({required this.label, required this.error});

  final String label;
  final Object error;

  @override
  Widget build(BuildContext context) =>
      _StreamError(message: 'No se pudieron cargar "$label": $error');
}

class _RolePermissionsCard extends StatelessWidget {
  const _RolePermissionsCard();

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5F4ED),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.verified_user_outlined,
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
                        'Permisos por perfil',
                        style: TextStyle(
                          color: Color(0xFF17362D),
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Accesos definidos para cada función.',
                        style: TextStyle(
                          color: Color(0xFF71847B),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const _RolePermissionTile(
              icon: Icons.lock_outline,
              title: 'Gerencia y administración',
              detail: 'Acceso a los módulos de operación y gestión.',
            ),
            const Divider(height: 1, indent: 42),
            const _RolePermissionTile(
              icon: Icons.inventory_2_outlined,
              title: 'Caja',
              detail: 'Productos e historial propio.',
            ),
            const Divider(height: 1, indent: 42),
            const _RolePermissionTile(
              icon: Icons.inventory_2_outlined,
              title: 'Pasillo',
              detail: 'Existencias, productos e historial propio.',
            ),
            const SizedBox(height: 8),
            Text(
              'Los accesos dependen del rol asignado a cada cuenta.',
              style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

class _RolePermissionTile extends StatelessWidget {
  const _RolePermissionTile({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: CircleAvatar(
        radius: 16,
        backgroundColor: const Color(0xFFE5F4ED),
        child: Icon(icon, size: 17, color: _green),
      ),
      title: Text(
        title,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        detail,
        style: const TextStyle(fontSize: 10, color: Color(0xFF71847B)),
      ),
    );
  }
}

String _adminDate(DateTime date) {
  String twoDigits(int value) => value.toString().padLeft(2, '0');
  return '${twoDigits(date.day)}/${twoDigits(date.month)}/${date.year}';
}

class _AdminLimitsNotice extends StatelessWidget {
  const _AdminLimitsNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF3EF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFDCE7E1)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: _green, size: 19),
          SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Alcance de administración',
                  style: TextStyle(
                    color: Color(0xFF17362D),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                SizedBox(height: 3),
                Text(
                  'Puedes crear y activar cuentas de Caja y Pasillo. Gerente General y Administrador se provisionan por separado.',
                  style: TextStyle(
                    color: Color(0xFF61756C),
                    fontSize: 11,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PageHeading extends StatelessWidget {
  const _PageHeading({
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
            color: _green,
            letterSpacing: 1.1,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          title,
          style: const TextStyle(
            color: Color(0xFF17362D),
            fontSize: 26,
            height: 1.15,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: const TextStyle(color: Color(0xFF61756C), fontSize: 14),
        ),
      ],
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({required this.account});

  final ManagedAccount account;

  @override
  Widget build(BuildContext context) {
    final name = account.displayName ?? 'Cuenta';
    final role = account.role ?? 'Sin rol';
    final compact = MediaQuery.sizeOf(context).width < 620;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: const Color(0xFFE5F4ED),
        child: Text(
          name.split(' ').map((part) => part[0]).take(2).join(),
          style: const TextStyle(
            color: _green,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
      ),
      title: Text(name),
      subtitle: Text(compact ? '$role · ${account.email ?? ''}' : role),
      trailing: _StatusBadge(active: account.active),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: active ? const Color(0xFFE5F4ED) : const Color(0xFFFDEDEE),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          active ? 'Activo' : 'Inactivo',
          style: TextStyle(
            color: active ? const Color(0xFF28644F) : const Color(0xFFAE4545),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

typedef _ManagedAccountsBuilder = Widget Function(
  BuildContext context,
  AsyncSnapshot<List<ManagedAccount>> snapshot,
);

class _ManagedAccountsStreamBuilder extends StatefulWidget {
  const _ManagedAccountsStreamBuilder({
    required this.controller,
    required this.builder,
  });

  final AdminController controller;
  final _ManagedAccountsBuilder builder;

  @override
  State<_ManagedAccountsStreamBuilder> createState() =>
      _ManagedAccountsStreamBuilderState();
}

class _ManagedAccountsStreamBuilderState
    extends State<_ManagedAccountsStreamBuilder> {
  late Stream<List<ManagedAccount>> _usersStream;

  @override
  void initState() {
    super.initState();
    _usersStream = widget.controller.users;
  }

  @override
  void didUpdateWidget(covariant _ManagedAccountsStreamBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _usersStream = widget.controller.users;
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ManagedAccount>>(
      stream: _usersStream,
      builder: widget.builder,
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
      padding: const EdgeInsets.all(24),
      child: Center(child: Text(message, textAlign: TextAlign.center)),
    ),
  );
}

class _StreamError extends StatelessWidget {
  const _StreamError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Text(message, style: const TextStyle(color: Color(0xFFAE4545))),
    ),
  );
}

class _Brand extends StatelessWidget {
  const _Brand({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFFF7CB4A),
            borderRadius: BorderRadius.circular(9),
          ),
          child: const Text(
            'CH',
            style: TextStyle(
              color: _forest,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          compact ? 'CHATO' : 'IMPORTACIONES CHATO',
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            letterSpacing: .5,
          ),
        ),
      ],
    );
  }
}

class _AdminSideNav extends StatelessWidget {
  const _AdminSideNav({
    required this.selected,
    required this.onSelected,
    required this.displayName,
    required this.onSignOut,
  });

  final _AdminSection selected;
  final ValueChanged<_AdminSection> onSelected;
  final String displayName;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    final showSummary = _shouldShowAdminSummary(selected);
    return Container(
      width: 220,
      color: _forest,
      padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(8, 0, 8, 20),
            child: Text(
              'ADMINISTRACIÓN\nSede principal',
              style: TextStyle(
                color: Color(0xFFB8D3C9),
                height: 1.6,
                fontSize: 12,
              ),
            ),
          ),
          if (showSummary)
            _NavButton(
              icon: Icons.dashboard_outlined,
              label: 'Resumen',
              selected: selected == _AdminSection.overview,
              onTap: () => onSelected(_AdminSection.overview),
            ),
          _NavButton(
            icon: Icons.people_outline,
            label: 'Usuarios y permisos',
            selected: selected == _AdminSection.users,
            onTap: () => onSelected(_AdminSection.users),
          ),
          const Spacer(),
          ListTile(
            dense: true,
            leading: CircleAvatar(
              radius: 16,
              backgroundColor: const Color(0xFF145545),
              child: Text(
                displayName.split(' ').map((part) => part[0]).take(2).join(),
                style: const TextStyle(color: Colors.white, fontSize: 11),
              ),
            ),
            title: Text(
              displayName,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
            subtitle: const Text(
              'Administrador',
              style: TextStyle(color: Color(0xFFB8D3C9), fontSize: 11),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: selected ? _green : _forest,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        child: ListTile(
          selected: selected,
          leading: Icon(icon, size: 20, color: const Color(0xFFD0E4DC)),
          title: Text(
            label,
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}

class _AdminDrawer extends StatelessWidget {
  const _AdminDrawer({
    required this.selected,
    required this.onSelected,
    required this.displayName,
    required this.onSignOut,
  });

  final _AdminSection selected;
  final ValueChanged<_AdminSection> onSelected;
  final String displayName;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    final showSummary = _shouldShowAdminSummary(selected);
    return NavigationDrawer(
      selectedIndex: showSummary ? selected.index : 0,
      onDestinationSelected: (index) => onSelected(
        showSummary ? _AdminSection.values[index] : _AdminSection.users,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 16, 16),
          child: _Brand(compact: true),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 8, 16, 8),
          child: Text('ADMINISTRACIÓN · $displayName'),
        ),
        if (showSummary)
          const NavigationDrawerDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: Text('Resumen'),
          ),
        const NavigationDrawerDestination(
          icon: Icon(Icons.people_outline),
          selectedIcon: Icon(Icons.people),
          label: Text('Usuarios y permisos'),
        ),
      ],
    );
  }
}

class _AdminTabs extends StatelessWidget {
  const _AdminTabs({required this.selected, required this.onSelected});

  final _AdminSection selected;
  final ValueChanged<_AdminSection> onSelected;

  @override
  Widget build(BuildContext context) {
    final showSummary = _shouldShowAdminSummary(selected);
    return Material(
      color: Colors.white,
      child: Row(
        children: [
          if (showSummary)
            _AdminTab(
              label: 'Resumen',
              selected: selected == _AdminSection.overview,
              onTap: () => onSelected(_AdminSection.overview),
            ),
          _AdminTab(
            label: 'Usuarios y permisos',
            selected: selected == _AdminSection.users,
            onTap: () => onSelected(_AdminSection.users),
          ),
        ],
      ),
    );
  }
}

class _AdminTab extends StatelessWidget {
  const _AdminTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: selected ? _green : const Color(0xFF61756C),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    ),
    child: Text(label),
  );
}

class _FeedbackBanner extends StatelessWidget {
  const _FeedbackBanner({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: isError ? const Color(0xFFFDEDEE) : const Color(0xFFE5F4ED),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Text(
      message,
      style: TextStyle(
        color: isError ? const Color(0xFFAE4545) : const Color(0xFF28644F),
        fontSize: 13,
      ),
    ),
  );
}
