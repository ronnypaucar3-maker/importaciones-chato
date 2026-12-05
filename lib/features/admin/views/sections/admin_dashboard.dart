part of '../admin_page.dart';

class AdminDashboard extends StatelessWidget {
  const AdminDashboard({
    required this.controller,
    required this.displayName,
    required this.onOpenUsers,
    super.key,
  });

  final AdminController controller;
  final String displayName;
  final VoidCallback onOpenUsers;

  @override
  Widget build(BuildContext context) {
    return _AdminOverview(
      controller: controller,
      displayName: displayName,
      onOpenUsers: onOpenUsers,
    );
  }
}

class _AdminOverview extends StatelessWidget {
  const _AdminOverview({
    required this.controller,
    required this.displayName,
    required this.onOpenUsers,
  });

  final AdminController controller;
  final String displayName;
  final VoidCallback onOpenUsers;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_forest, Color(0xFF0D5A45)],
            ),
            borderRadius: BorderRadius.circular(18),
            boxShadow: const [
              BoxShadow(
                color: Color(0x1A07382D),
                blurRadius: 16,
                offset: Offset(0, 7),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFF145545),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.admin_panel_settings_outlined,
                      color: Color(0xFFF7CB4A),
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'PANEL DE ADMINISTRACIÓN',
                      style: TextStyle(
                        color: Color(0xFFD0E4DC),
                        letterSpacing: 1,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    _adminDate(DateTime.now()),
                    style: const TextStyle(
                      color: Color(0xFFD0E4DC),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 17),
              const Text(
                'Todo bajo control',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                displayName,
                style: const TextStyle(
                  color: Color(0xFFE5F4ED),
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Usuarios, permisos y actividad de tu sede.',
                style: TextStyle(
                  color: Color(0xFFB8D3C9),
                  fontSize: 13,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _ManagedAccountsStreamBuilder(
          controller: controller,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _StreamError(
                message: 'No se pudieron cargar las cuentas: ${snapshot.error}',
              );
            }
            if (!snapshot.hasData) return const _LoadingCard();

            final users = snapshot.data!;
            final activeCount = users.where((account) => account.active).length;

            final sortedUsers =
                users.where((account) => account.active).toList()..sort(
                  (a, b) =>
                      (a.displayName ?? '').compareTo(b.displayName ?? ''),
                );
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _MetricCard(
                        label: 'Usuarios activos',
                        value: '$activeCount',
                        detail: '${users.length - activeCount} inactivos',
                        icon: Icons.people_outline,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: StreamBuilder<List<AccountAuditEvent>>(
                        stream: controller.todayAuditLogs,
                        builder: (context, auditSnapshot) {
                          if (auditSnapshot.hasError) {
                            return _MetricError(
                              label: 'Eventos de hoy',
                              error: auditSnapshot.error!,
                            );
                          }
                          return _MetricCard(
                            label: 'Eventos de hoy',
                            value: auditSnapshot.hasData
                                ? '${auditSnapshot.data!.length}'
                                : '…',
                            detail: 'Accesos y cambios registrados',
                            icon: Icons.history,
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Equipo de la sede',
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE5F4ED),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.check_circle_outline,
                                    size: 14,
                                    color: _green,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    '$activeCount activos',
                                    style: const TextStyle(
                                      color: Color(0xFF28644F),
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        if (sortedUsers.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 16),
                            child: Text(
                              'Aún no hay perfiles registrados en Firestore.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Color(0xFF71847B)),
                            ),
                          )
                        else
                          ...sortedUsers
                              .take(3)
                              .map((account) => _AccountTile(account: account)),
                        if (sortedUsers.length > 3) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Mostrando 3 de $activeCount usuarios activos',
                            style: const TextStyle(
                              color: Color(0xFF71847B),
                              fontSize: 11,
                            ),
                          ),
                        ],
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: onOpenUsers,
                          icon: const Icon(Icons.manage_accounts_outlined),
                          label: const Text('Administrar usuarios'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        const _RolePermissionsCard(),
        const SizedBox(height: 16),
        _AuditList(controller: controller),
        const SizedBox(height: 12),
        const _AdminLimitsNotice(),
      ],
    );
  }
}
