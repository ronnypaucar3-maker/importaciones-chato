import 'package:flutter/material.dart';

import '../theme/app_theme_controller.dart';

class ThemeModeSelector extends StatelessWidget {
  const ThemeModeSelector({
    required this.controller,
    this.iconColor,
    super.key,
  });

  final AppThemeController controller;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final mode = controller.themeMode;
        final icon = switch (mode) {
          ThemeMode.light => Icons.light_mode_outlined,
          ThemeMode.dark => Icons.dark_mode_outlined,
          ThemeMode.system => Icons.brightness_auto_outlined,
        };
        final tooltip = switch (mode) {
          ThemeMode.light => 'Tema claro',
          ThemeMode.dark => 'Tema oscuro',
          ThemeMode.system => 'Tema predeterminado del sistema',
        };

        return PopupMenuButton<ThemeMode>(
          tooltip: tooltip,
          icon: Icon(icon, color: iconColor),
          onSelected: controller.setThemeMode,
          itemBuilder: (context) => const [
            PopupMenuItem(
              value: ThemeMode.system,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.brightness_auto_outlined),
                title: Text('Predeterminado'),
              ),
            ),
            PopupMenuItem(
              value: ThemeMode.light,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.light_mode_outlined),
                title: Text('Claro'),
              ),
            ),
            PopupMenuItem(
              value: ThemeMode.dark,
              child: ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.dark_mode_outlined),
                title: Text('Oscuro'),
              ),
            ),
          ],
        );
      },
    );
  }
}
