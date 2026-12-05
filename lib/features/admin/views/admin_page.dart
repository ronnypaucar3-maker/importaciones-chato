import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_theme_controller.dart';
import '../../../core/widgets/theme_mode_selector.dart';
import '../controllers/admin_controller.dart';
import '../models/account_audit_event.dart';
import '../models/managed_account.dart';

part 'sections/admin_dashboard.dart';
part 'sections/admin_users.dart';
part 'sections/admin_audit.dart';
part 'sections/admin_widgets.dart';

const _forest = Color(0xFF07382D);
const _green = Color(0xFF07835F);

enum _AdminSection { overview, users }

bool _shouldShowAdminSummary(_AdminSection selected) =>
    !kIsWeb || selected != _AdminSection.users;

class AdminPage extends StatefulWidget {
  const AdminPage({
    required this.controller,
    required this.displayName,
    required this.onSignOut,
    required this.unreadCountStream,
    required this.onOpenNotifications,
    this.openUsersInitially = false,
    this.onOpenHome,
    this.onOpenProducts,
    this.onOpenMore,
    super.key,
  });

  final AdminController controller;
  final String displayName;
  final Future<void> Function() onSignOut;
  final Stream<int> unreadCountStream;
  final VoidCallback onOpenNotifications;
  final bool openUsersInitially;
  final VoidCallback? onOpenHome;
  final VoidCallback? onOpenProducts;
  final VoidCallback? onOpenMore;

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  late _AdminSection _section;

  @override
  void initState() {
    super.initState();
    _section = widget.openUsersInitially
        ? _AdminSection.users
        : _AdminSection.overview;
  }

  Future<void> _signOut() => widget.onSignOut();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 1000;
        final compact = constraints.maxWidth < 600;
        final body = _section == _AdminSection.overview
            ? _AdminOverview(
                controller: widget.controller,
                displayName: widget.displayName,
                onOpenUsers: () => _select(_AdminSection.users),
              )
            : _AdminUsersPage(controller: widget.controller);

        return Scaffold(
          key: _scaffoldKey,
          appBar: AppBar(
            automaticallyImplyLeading: !compact,
            leading: wide || compact
                ? null
                : Builder(
                    builder: (context) => IconButton(
                      tooltip: 'Abrir menú',
                      onPressed: () => Scaffold.of(context).openDrawer(),
                      icon: const Icon(Icons.menu),
                    ),
                  ),
            title: _Brand(compact: compact),
            actions: [
              ThemeModeSelector(
                controller: appThemeController,
                iconColor: const Color(0xFFD0E4DC),
              ),
              StreamBuilder<int>(
                stream: widget.unreadCountStream,
                builder: (context, snapshot) {
                  final count = snapshot.data ?? 0;
                  return IconButton(
                    tooltip: 'Notificaciones',
                    onPressed: widget.onOpenNotifications,
                    icon: Badge(
                      isLabelVisible: count > 0,
                      label: Text(count > 99 ? '99+' : '$count'),
                      child: const Icon(
                        Icons.notifications_outlined,
                        color: Color(0xFFF7CB4A),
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
                const Text('Chincha, Perú', style: TextStyle(fontSize: 12)),
              ],
            ],
          ),
          drawer: wide
              ? null
              : _AdminDrawer(
                  selected: _section,
                  onSelected: _select,
                  displayName: widget.displayName,
                  onSignOut: _signOut,
                ),
          body: Row(
            children: [
              if (wide)
                _AdminSideNav(
                  selected: _section,
                  onSelected: _select,
                  displayName: widget.displayName,
                  onSignOut: _signOut,
                ),
              Expanded(
                child: Column(
                  children: [
                    if (!wide && !compact)
                      _AdminTabs(selected: _section, onSelected: _select),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.all(compact ? 16 : 24),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1400),
                            child: body,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: compact
              ? NavigationBar(
                  selectedIndex: _section == _AdminSection.overview ? 0 : 2,
                  onDestinationSelected: _selectMobileDestination,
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
              : null,
        );
      },
    );
  }

  void _select(_AdminSection section) {
    setState(() => _section = section);
    if (_scaffoldKey.currentState?.isDrawerOpen ?? false) {
      _scaffoldKey.currentState?.closeDrawer();
    }
  }

  void _selectMobileDestination(int index) {
    switch (index) {
      case 0:
        _leaveFor(widget.onOpenHome, _AdminSection.overview);
        break;
      case 1:
        _leaveFor(widget.onOpenProducts, _AdminSection.overview);
        break;
      case 2:
        _select(_AdminSection.users);
        break;
      case 3:
        if (widget.onOpenMore != null) {
          _leaveFor(widget.onOpenMore, _AdminSection.overview);
        } else {
          _scaffoldKey.currentState?.openDrawer();
        }
        break;
    }
  }

  void _leaveFor(VoidCallback? callback, _AdminSection fallback) {
    if (callback == null) {
      _select(fallback);
      return;
    }
    Navigator.of(context).pop();
    callback();
  }
}
