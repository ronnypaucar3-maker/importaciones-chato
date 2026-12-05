import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/controllers/auth_controller.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_theme_controller.dart';
import '../../../core/widgets/theme_mode_selector.dart';
import '../../../core/models/product.dart';
import '../../../core/models/user_roles.dart';
import '../../admin/controllers/admin_controller.dart';
import '../../admin/services/user_management_service.dart';
import '../../admin/views/admin_page.dart';
import '../../inventory/services/inventory_service.dart';
import '../../inventory/models/product_lot_breakdown.dart';
import '../../inventory/models/purchase_ledger_entry.dart';
import '../../inventory/services/stock_adjustment_service.dart';
import '../../inventory/services/lot_reconciliation_service.dart';
import '../../inventory/views/lot_reconciliation_page.dart';
import '../../notifications/services/notification_service.dart';
import '../../notifications/views/notifications_page.dart';
import '../../profile/views/user_profile_page.dart';
import '../../purchases/services/purchase_workflow_service.dart';
import '../../warehouse/models/warehouse_models.dart';
import '../../warehouse/services/warehouse_service.dart';
import '../../warehouse/views/warehouse_page.dart';
import '../controllers/operations_controller.dart';
part '../../manager/views/manager_dashboard.dart';
part '../../products/views/products_section.dart';
part '../../inventory/views/inventory_section.dart';
part '../../purchases/views/purchases_section.dart';
part '../../purchases/views/purchase_workflow_sections.dart';
part '../../reports/views/reports_section.dart';
part '../../history/views/history_section.dart';
part 'operations_shared_widgets.dart';

const _forest = Color(0xFF07382D);
const _green = Color(0xFF07835F);
const _ink = Color(0xFF17362D);
const _muted = Color(0xFF61756C);
const _gold = Color(0xFFF7CB4A);

class OperationsPage extends StatefulWidget {
  const OperationsPage({
    required this.user,
    required this.displayName,
    required this.role,
    this.authController,
    super.key,
  });

  final User user;
  final String displayName;
  final String role;
  final AuthController? authController;

  @override
  State<OperationsPage> createState() => _OperationsPageState();
}

class _OperationsPageState extends State<OperationsPage> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  late final AuthController _authController =
      widget.authController ?? AuthController();
  late final NotificationService _notificationService = NotificationService(
    userId: widget.user.uid,
    includeTeamMovements: _isManager,
  );
  late final InventoryService _inventory = InventoryService(
    user: widget.user,
    displayName: widget.displayName,
    actorRole: widget.role,
  );
  late final WarehouseService _warehouse = WarehouseService(
    user: widget.user,
    displayName: widget.displayName,
    actorRole: widget.role,
  );
  late final PurchaseWorkflowService _purchaseWorkflow =
      PurchaseWorkflowService(
        user: widget.user,
        displayName: widget.displayName,
        actorRole: widget.role,
      );
  late final StockAdjustmentService _adjustmentWorkflow =
      StockAdjustmentService(
        user: widget.user,
        displayName: widget.displayName,
        actorRole: widget.role,
      );
  late final LotReconciliationService _lotReconciliationWorkflow =
      LotReconciliationService(
        user: widget.user,
        displayName: widget.displayName,
        actorRole: widget.role,
      );
  late final AdminController _adminController = AdminController(
    userManagement: UserManagementService(),
    actorUid: widget.user.uid,
    actorEmail: widget.user.email,
    actorRole: widget.role,
  );
  late final OperationsController _operations = OperationsController(
    widget.role,
  );
  late final List<OperationsSection> _sections = _operations.sections;
  final List<OperationsSection> _sectionHistory = [];
  late final StreamSubscription<void> _notificationOpenSubscription;
  late final StreamSubscription<String> _notificationErrorSubscription;
  OperationsSection? _selected;
  String? _notificationSetupError;
  String? _notificationInfoMessage;

  bool get _isManager => _operations.isManager;

  @override
  void initState() {
    super.initState();
    _notificationOpenSubscription = _notificationService.opened.listen((_) {
      if (mounted) _openNotifications();
    });
    _notificationErrorSubscription = _notificationService.errors.listen((
      message,
    ) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    });
    if (_isManager || widget.role == 'Caja') {
      unawaited(_initializeNotifications());
    }
  }

  @override
  void dispose() {
    unawaited(_notificationOpenSubscription.cancel());
    unawaited(_notificationErrorSubscription.cancel());
    unawaited(_notificationService.dispose());
    super.dispose();
  }

  Future<void> _initializeNotifications() async {
    try {
      await _notificationService.initialize();
      if (mounted) {
        setState(
          () =>
              _notificationInfoMessage = _notificationService.permissionMessage,
        );
      }
    } catch (error, stackTrace) {
      debugPrint('No se pudieron configurar las notificaciones: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) {
        setState(
          () => _notificationSetupError =
              'No se pudieron configurar los avisos locales: $error',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_sections.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Importaciones Chato')),
        body: const Center(
          child: Text('Tu perfil no tiene un rol operativo asignado.'),
        ),
      );
    }
    final selected = _selected ?? _sections.first;
    return PopScope<Object?>(
      canPop: _sectionHistory.isEmpty,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
          _scaffoldKey.currentState?.closeDrawer();
        } else {
          _goBackToPreviousSection();
        }
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1000;
          final compact = constraints.maxWidth < 600;
          final gerenciaMobile = _operations.isGeneralManager && compact;
          final adminMobile = widget.role == 'Administrador' && compact;
          return Scaffold(
            key: _scaffoldKey,
            appBar: AppBar(
              automaticallyImplyLeading: !(gerenciaMobile || adminMobile),
              leading: wide || gerenciaMobile || adminMobile
                  ? null
                  : IconButton(
                      tooltip: 'Abrir menú',
                      onPressed: () => _scaffoldKey.currentState?.openDrawer(),
                      icon: const Icon(Icons.menu),
                    ),
              title: _Brand(compact: compact),
              actions: [
                ThemeModeSelector(
                  controller: appThemeController,
                  iconColor: const Color(0xFFD0E4DC),
                ),
                if (_isManager || widget.role == 'Caja')
                  StreamBuilder<int>(
                    stream: _notificationService.watchUnreadCount(),
                    builder: (context, snapshot) {
                      final count = snapshot.data ?? 0;
                      return IconButton(
                        tooltip: 'Notificaciones',
                        onPressed: _openNotifications,
                        icon: Badge(
                          isLabelVisible: count > 0,
                          label: Text(count > 99 ? '99+' : '$count'),
                          child: const Icon(
                            Icons.notifications_outlined,
                            color: _gold,
                          ),
                        ),
                      );
                    },
                  ),
                if (!compact) ...[
                  const Icon(
                    Icons.location_on_outlined,
                    size: 17,
                    color: Color(0xFF9ADBC7),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'Chincha · Sede principal',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(width: 10),
                ],
              ],
            ),
            drawer: wide
                ? null
                : _OperationsDrawer(
                    sections: _sections,
                    selected: selected,
                    role: widget.role,
                    showAllAccounts: _isManager,
                    displayName: widget.displayName,
                    showNotifications: widget.role == 'Pasillo',
                    onSelected: _select,
                    onOpenNotifications: _openNotifications,
                    onSignOut: _signOut,
                    onManageUsers: widget.role == 'Administrador'
                        ? () => _openUsers(openUsersInitially: true)
                        : null,
                  ),
            body: Row(
              children: [
                if (wide)
                  _OperationsSideNav(
                    sections: _sections,
                    selected: selected,
                    role: widget.role,
                    showAllAccounts: _isManager,
                    displayName: widget.displayName,
                    onSelected: _select,
                    onSignOut: _signOut,
                  ),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.all(compact ? 16 : 24),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1400),
                              child: _buildSection(selected),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            bottomNavigationBar: adminMobile
                ? NavigationBar(
                    selectedIndex: switch (selected) {
                      OperationsSection.overview => 0,
                      OperationsSection.products => 1,
                      _ => 3,
                    },
                    onDestinationSelected: (index) {
                      switch (index) {
                        case 0:
                          _select(OperationsSection.overview);
                          break;
                        case 1:
                          _select(OperationsSection.products);
                          break;
                        case 2:
                          unawaited(_openUsers(openUsersInitially: true));
                          break;
                        case 3:
                          _scaffoldKey.currentState?.openDrawer();
                          break;
                      }
                    },
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.grid_view_outlined),
                        selectedIcon: Icon(Icons.grid_view_rounded),
                        label: 'Inicio',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.inventory_2_outlined),
                        selectedIcon: Icon(Icons.inventory_2),
                        label: 'Productos',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.people_outline),
                        selectedIcon: Icon(Icons.people),
                        label: 'Usuarios',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.menu),
                        selectedIcon: Icon(Icons.menu_open),
                        label: 'Más',
                      ),
                    ],
                  )
                : gerenciaMobile
                ? NavigationBar(
                    selectedIndex: switch (selected) {
                      OperationsSection.overview => 0,
                      OperationsSection.products => 1,
                      OperationsSection.inventory => 2,
                      _ => 3,
                    },
                    onDestinationSelected: (index) {
                      switch (index) {
                        case 0:
                          _select(OperationsSection.overview);
                          break;
                        case 1:
                          _select(OperationsSection.products);
                          break;
                        case 2:
                          _select(OperationsSection.inventory);
                          break;
                        case 3:
                          _scaffoldKey.currentState?.openDrawer();
                          break;
                      }
                    },
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.grid_view_rounded),
                        selectedIcon: Icon(Icons.grid_view_rounded),
                        label: 'Resumen',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.inventory_2_outlined),
                        selectedIcon: Icon(Icons.inventory_2),
                        label: 'Productos',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.swap_horiz_rounded),
                        selectedIcon: Icon(Icons.swap_horiz_rounded),
                        label: 'Existencias',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.menu),
                        selectedIcon: Icon(Icons.menu_open),
                        label: 'Más',
                      ),
                    ],
                  )
                : widget.role == 'Pasillo' && compact
                ? NavigationBar(
                    selectedIndex: switch (selected) {
                      OperationsSection.overview => 0,
                      OperationsSection.inventory => 1,
                      OperationsSection.warehouse => 2,
                      OperationsSection.profile => 3,
                      _ => 0,
                    },
                    onDestinationSelected: (index) {
                      switch (index) {
                        case 0:
                          _select(OperationsSection.overview);
                          break;
                        case 1:
                          _select(OperationsSection.inventory);
                          break;
                        case 2:
                          _select(OperationsSection.warehouse);
                          break;
                        case 3:
                          _select(OperationsSection.profile);
                          break;
                      }
                    },
                    destinations: const [
                      NavigationDestination(
                        icon: Icon(Icons.grid_view_outlined),
                        selectedIcon: Icon(Icons.grid_view_rounded),
                        label: 'Inicio',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.swap_horiz_outlined),
                        selectedIcon: Icon(Icons.swap_horiz_rounded),
                        label: 'Stock',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.warehouse_outlined),
                        selectedIcon: Icon(Icons.warehouse),
                        label: 'Almacén',
                      ),
                      NavigationDestination(
                        icon: Icon(Icons.person_outline),
                        selectedIcon: Icon(Icons.person),
                        label: 'Perfil',
                      ),
                    ],
                  )
                : !wide && compact && _sections.length <= 4
                ? NavigationBar(
                    selectedIndex: _sections.indexOf(selected),
                    onDestinationSelected: (index) => _select(_sections[index]),
                    destinations: _sections
                        .map(
                          (section) => _destination(
                            section,
                            showAllAccounts: _isManager,
                          ),
                        )
                        .toList(),
                  )
                : null,
          );
        },
      ),
    );
  }

  Future<void> _signOut() async {
    await _authController.signOut();
  }

  void _openNotifications() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationsPage(
          notificationService: _notificationService,
          notificationInfoMessage:
              _notificationSetupError ?? _notificationInfoMessage,
        ),
      ),
    );
  }

  Widget _buildSection(OperationsSection section) {
    return switch (section) {
      OperationsSection.overview when widget.role == 'Administrador' =>
        AdminDashboard(
          controller: _adminController,
          displayName: widget.displayName,
          onOpenUsers: () => unawaited(_openUsers(openUsersInitially: true)),
        ),
      OperationsSection.overview => _OverviewPage(
        inventory: _inventory,
        displayName: widget.displayName,
        role: widget.role,
        onSelect: _select,
      ),
      OperationsSection.products => _ProductsPage(
        inventory: _inventory,
        warehouse: _warehouse,
        canEdit: _operations.canEditProducts,
        canViewLotBreakdown: _operations.canViewLotBreakdown,
      ),
      OperationsSection.inventory => _InventoryPage(
        user: widget.user,
        displayName: widget.displayName,
        actorRole: widget.role,
        inventory: _inventory,
        warehouse: _warehouse,
        canManage: _operations.canManageInventory,
        canRequestAdjustment: _operations.canRequestAdjustments,
        canViewLotBreakdown: _operations.canViewLotBreakdown,
        adjustments: _adjustmentWorkflow,
        reconciliations: _lotReconciliationWorkflow,
      ),
      OperationsSection.warehouse => WarehousePage(
        warehouse: _warehouse,
        inventory: _inventory,
      ),
      OperationsSection.purchases => _PurchasesPage(
        inventory: _inventory,
        warehouse: _warehouse,
        workflow: _purchaseWorkflow,
        canViewCosts: _operations.canViewCosts,
        canCreateOrders: widget.role == 'Administrador',
      ),
      OperationsSection.approvals => _PurchaseApprovalsPage(
        workflow: _purchaseWorkflow,
        adjustments: _adjustmentWorkflow,
      ),
      OperationsSection.reports => _ReportsPage(
        inventory: _inventory,
        warehouse: _warehouse,
        canViewCosts: _operations.canViewCosts,
      ),
      OperationsSection.history => _HistoryPage(
        inventory: _inventory,
        showAllAccounts: _isManager,
        canViewCosts: _operations.canViewCosts,
      ),
      OperationsSection.profile => UserProfilePage(
        displayName: widget.displayName,
        email: widget.user.email ?? '',
        role: widget.role,
        lastSignIn: widget.user.metadata.lastSignInTime,
        onSignOut: _signOut,
      ),
    };
  }

  void _select(OperationsSection section) {
    final current = _selected ?? _sections.first;
    if (current != section) {
      setState(() {
        _sectionHistory.add(current);
        _selected = section;
      });
    }
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      _scaffoldKey.currentState?.closeDrawer();
    }
  }

  void _goBackToPreviousSection() {
    if (_sectionHistory.isEmpty) return;
    setState(() => _selected = _sectionHistory.removeLast());
  }

  Future<void> _openUsers({bool openUsersInitially = false}) async {
    _scaffoldKey.currentState?.closeDrawer();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdminPage(
          controller: _adminController,
          displayName: widget.displayName,
          onSignOut: _signOut,
          unreadCountStream: _notificationService.watchUnreadCount(),
          onOpenNotifications: _openNotifications,
          openUsersInitially: openUsersInitially,
          onOpenHome: () => _select(OperationsSection.overview),
          onOpenProducts: () => _select(OperationsSection.products),
          onOpenMore: _openDrawerAfterRoute,
        ),
      ),
    );
  }

  void _openDrawerAfterRoute() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scaffoldKey.currentState?.openDrawer();
    });
  }
}

class _OperationsDrawer extends StatelessWidget {
  const _OperationsDrawer({
    required this.sections,
    required this.selected,
    required this.role,
    required this.showAllAccounts,
    required this.displayName,
    required this.showNotifications,
    required this.onSelected,
    required this.onManageUsers,
    required this.onOpenNotifications,
    this.onSignOut,
  });

  final List<OperationsSection> sections;
  final OperationsSection selected;
  final String role;
  final bool showAllAccounts;
  final String displayName;
  final bool showNotifications;
  final ValueChanged<OperationsSection> onSelected;
  final VoidCallback? onManageUsers;
  final VoidCallback onOpenNotifications;
  final Future<void> Function()? onSignOut;

  @override
  Widget build(BuildContext context) {
    final signOut = onSignOut;
    return NavigationDrawer(
      selectedIndex: sections.indexOf(selected),
      onDestinationSelected: (index) => onSelected(sections[index]),
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(24, 18, 16, 8),
          child: _Brand(compact: true),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 8, 16, 10),
          child: Text('SEDE PRINCIPAL · $displayName'),
        ),
        for (final section in sections)
          _drawerDestination(section, showAllAccounts: showAllAccounts),
        if (showNotifications)
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Divider(),
          ),
        if (showNotifications)
          ListTile(
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Notificaciones'),
            onTap: onOpenNotifications,
          ),
        if (onManageUsers != null)
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Divider(),
          ),
        if (onManageUsers != null)
          ListTile(
            leading: const Icon(Icons.people_outline),
            title: const Text('Usuarios y permisos'),
            onTap: onManageUsers,
          ),
        if (signOut != null)
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Divider(),
          ),
        if (signOut != null)
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Cerrar sesión'),
            onTap: () => unawaited(signOut()),
          ),
      ],
    );
  }
}

class _OperationsSideNav extends StatelessWidget {
  const _OperationsSideNav({
    required this.sections,
    required this.selected,
    required this.role,
    required this.showAllAccounts,
    required this.displayName,
    required this.onSelected,
    required this.onSignOut,
  });

  final List<OperationsSection> sections;
  final OperationsSection selected;
  final String role;
  final bool showAllAccounts;
  final String displayName;
  final ValueChanged<OperationsSection> onSelected;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 238,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_forest, Color(0xFF052B23)],
        ),
      ),
      padding: const EdgeInsets.fromLTRB(12, 18, 12, 12),
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(8, 0, 8, 20),
                      child: Text(
                        'Chincha · Sede principal\nInventario / Operaciones',
                        style: TextStyle(color: Color(0xFFB8D3C9), height: 1.6),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.fromLTRB(8, 0, 8, 10),
                      child: Text(
                        'ESPACIO DE TRABAJO',
                        style: TextStyle(
                          color: Color(0xFFB8D3C9),
                          fontSize: 10,
                          letterSpacing: 1.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    for (final section in sections)
                      _NavButton(
                        section: section,
                        showAllAccounts: showAllAccounts,
                        selected: selected == section,
                        onTap: () => onSelected(section),
                      ),
                  ],
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Divider(color: Color(0x335E8F7D), height: 20),
                    ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 16,
                        backgroundColor: const Color(0xFF145545),
                        child: Text(
                          _initials(displayName),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                          ),
                        ),
                      ),
                      title: Text(
                        displayName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                      ),
                      subtitle: Text(
                        role,
                        style: const TextStyle(
                          color: Color(0xFFB8D3C9),
                          fontSize: 11,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () => unawaited(onSignOut()),
                      icon: const Icon(Icons.logout, size: 18),
                      label: const Text('Cerrar sesión'),
                      style: OutlinedButton.styleFrom(
                        alignment: Alignment.centerLeft,
                        foregroundColor: const Color(0xFFD0E4DC),
                        side: const BorderSide(color: Color(0x665E8F7D)),
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(11),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    required this.section,
    required this.showAllAccounts,
    required this.selected,
    required this.onTap,
  });

  final OperationsSection section;
  final bool showAllAccounts;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final destination = _destination(section, showAllAccounts: showAllAccounts);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected ? const Color(0xFF0D5A45) : Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        child: ListTile(
          selected: selected,
          dense: true,
          minLeadingWidth: 24,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
          leading: Icon(
            (destination.icon as Icon).icon,
            size: 19,
            color: selected ? _gold : const Color(0xFFB8D3C9),
          ),
          title: Text(
            destination.label,
            style: TextStyle(
              color: selected ? Colors.white : const Color(0xFFD0E4DC),
              fontSize: 13,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}

NavigationDestination _destination(
  OperationsSection section, {
  bool showAllAccounts = false,
}) {
  final (icon, label) = switch (section) {
    OperationsSection.overview => (Icons.dashboard_outlined, 'Resumen'),
    OperationsSection.products => (Icons.inventory_2_outlined, 'Productos'),
    OperationsSection.inventory => (Icons.swap_horiz, 'Existencias'),
    OperationsSection.warehouse => (Icons.warehouse_outlined, 'Almacén'),
    OperationsSection.purchases => (Icons.local_shipping_outlined, 'Compras'),
    OperationsSection.approvals => (Icons.fact_check_outlined, 'Aprobaciones'),
    OperationsSection.reports => (Icons.bar_chart_outlined, 'Reportes'),
    OperationsSection.history => (
      Icons.history,
      showAllAccounts ? 'Historial de todas las cuentas' : 'Mi historial',
    ),
    OperationsSection.profile => (Icons.person_outline, 'Perfil'),
  };
  return NavigationDestination(
    icon: Icon(icon),
    selectedIcon: Icon(icon),
    label: label,
  );
}

NavigationDrawerDestination _drawerDestination(
  OperationsSection section, {
  bool showAllAccounts = false,
}) {
  final (icon, label) = switch (section) {
    OperationsSection.overview => (Icons.dashboard_outlined, 'Resumen'),
    OperationsSection.products => (Icons.inventory_2_outlined, 'Productos'),
    OperationsSection.inventory => (Icons.swap_horiz, 'Existencias'),
    OperationsSection.warehouse => (Icons.warehouse_outlined, 'Almacén'),
    OperationsSection.purchases => (Icons.local_shipping_outlined, 'Compras'),
    OperationsSection.approvals => (Icons.fact_check_outlined, 'Aprobaciones'),
    OperationsSection.reports => (Icons.bar_chart_outlined, 'Reportes'),
    OperationsSection.history => (
      Icons.history,
      showAllAccounts ? 'Historial de todas las cuentas' : 'Mi historial',
    ),
    OperationsSection.profile => (Icons.person_outline, 'Perfil'),
  };
  return NavigationDrawerDestination(
    icon: Icon(icon),
    selectedIcon: Icon(icon),
    label: Text(label),
  );
}
