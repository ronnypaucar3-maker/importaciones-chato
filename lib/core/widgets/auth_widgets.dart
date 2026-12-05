import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../constants/app_assets.dart';
import '../theme/app_theme_controller.dart';
import 'theme_mode_selector.dart';

String firebaseConfigurationPendingMessage({bool isWeb = kIsWeb}) {
  return isWeb
      ? 'Configuración pendiente · falta configurar Firebase para el sitio web; la app móvil conserva su configuración.'
      : 'Configuración pendiente · falta configurar Firebase para esta plataforma.';
}

class AuthPageHeader extends StatelessWidget {
  const AuthPageHeader({
    required this.compact,
    this.showSecurityIcon = false,
    super.key,
  });

  final bool compact;
  final bool showSecurityIcon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: const Color(0xFF07382D),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 18 : 32,
        vertical: 14,
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(9)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Image.asset(AppAssets.companyLogo, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'IMPORTACIONES CHATO',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: 14,
                letterSpacing: .6,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          ThemeModeSelector(
            controller: appThemeController,
            iconColor: const Color(0xFFD0E4DC),
          ),
          if (showSecurityIcon) const SizedBox(width: 8),
          if (showSecurityIcon)
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                color: Color(0xFF104638),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.shield_outlined,
                color: Color(0xFFF7CB4A),
                size: 20,
              ),
            )
          else if (!compact)
            const SizedBox(width: 12),
          if (!showSecurityIcon && !compact)
            const Text(
              'Chincha, Perú',
              style: TextStyle(color: Color(0xFFB8D3C9), fontSize: 13),
            ),
        ],
      ),
    );
  }
}
