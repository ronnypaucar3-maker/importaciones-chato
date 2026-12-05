part of '../admin_page.dart';

class _AuditList extends StatelessWidget {
  const _AuditList({required this.controller});

  final AdminController controller;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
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
                  child: const Icon(Icons.history, color: _green, size: 20),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Auditoría reciente',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Cambios de cuentas registrados',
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
            const SizedBox(height: 12),
            _ManagedAccountsStreamBuilder(
              controller: controller,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return _StreamError(
                    message:
                        'No se pudieron consultar las cuentas: ${snapshot.error}',
                  );
                }
                final userEmails = <String, String>{
                  if (snapshot.hasData)
                    for (final user in snapshot.data!)
                      if (user.email case final String email) user.uid: email,
                };
                return StreamBuilder<List<AccountAuditEvent>>(
                  stream: controller.recentAuditLogs,
                  builder: (context, auditSnapshot) {
                    if (auditSnapshot.hasError) {
                      return _StreamError(
                        message:
                            'No se pudo consultar la auditoría: ${auditSnapshot.error}',
                      );
                    }
                    if (!auditSnapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (auditSnapshot.data!.isEmpty) {
                      return const _EmptyCard(
                        message: 'Aún no hay eventos de auditoría.',
                      );
                    }
                    return Column(
                      children: auditSnapshot.data!.map((event) {
                        return _AuditTile(
                          event: event,
                          targetEmail:
                              event.targetEmail ??
                              (event.targetUid == null
                                  ? null
                                  : userEmails[event.targetUid]),
                        );
                      }).toList(),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _AuditTile extends StatelessWidget {
  const _AuditTile({required this.event, required this.targetEmail});

  final AccountAuditEvent event;
  final String? targetEmail;

  @override
  Widget build(BuildContext context) {
    final date = event.occurredAt;
    final action = switch (event.action) {
      'user_created' => 'Cuenta creada',
      'user_activated' => 'Cuenta activada',
      'user_deactivated' => 'Cuenta desactivada',
      'user_deleted' => 'Cuenta retirada del sistema',
      _ => 'Operación registrada',
    };
    final icon = switch (event.action) {
      'user_created' => Icons.person_add_alt_1,
      'user_activated' => Icons.check_circle_outline,
      'user_deactivated' => Icons.person_off_outlined,
      'user_deleted' => Icons.delete_outline,
      _ => Icons.history,
    };
    final iconColor =
        event.action == 'user_deactivated' || event.action == 'user_deleted'
        ? const Color(0xFFAE4545)
        : _green;
    final when = date == null
        ? 'Guardando fecha…'
        : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';

    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        radius: 19,
        backgroundColor: iconColor == _green
            ? const Color(0xFFE5F4ED)
            : const Color(0xFFFDEDEE),
        child: Icon(icon, color: iconColor, size: 18),
      ),
      title: Text(
        action,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
      ),
      isThreeLine: true,
      subtitle: Text(
        '${targetEmail ?? 'Correo de la cuenta afectada no disponible'}'
        ' · ${event.targetRole ?? ''} · $when\n'
        'Realizado por: ${event.actorEmail ?? 'Administrador'}',
      ),
    );
  }
}
