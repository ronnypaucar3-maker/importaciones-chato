# Importaciones Chato

Sistema de inventario multiplataforma para Importaciones Chato, Chincha.
El proyecto está enfocado en Android y navegador web.

## Arquitectura

El punto de composición está en `lib/main.dart`. La configuración de Firebase,
la sesión, los modelos compartidos y los widgets transversales viven en
`lib/core/`. Las capacidades se organizan en `lib/features/`, separando
controladores, modelos, servicios y vistas según corresponda:

```text
lib/
  core/
    config/       Firebase
    controllers/ autenticación, recuperación y sesión
    models/      productos y perfil activo
    services/    lectura del perfil de usuario
    widgets/     componentes compartidos de acceso y carga
  features/
    admin/       gestión de cuentas, permisos y auditoría (MVC)
    auth/        inicio de sesión y recuperación
    history/     historial de operaciones
    inventory/   existencias y servicio compartido de inventario
    manager/     resumen específico de Gerencia
    notifications/
    operations/  navegación por rol y permisos
    products/
    profile/
    purchases/
    reports/
    warehouse/   preparación y recepción (compartido por Gerencia y Pasillo)
```

Los servicios de inventario, almacén y notificaciones se reutilizan entre los
roles autorizados. Caja conserva el catálogo, su historial y el perfil; no se
crean funciones específicas que no existen en ese rol.

## Alcance implementado

- Inicio de sesión y recuperación de contraseña con Firebase Authentication.
- El perfil activo en `users/{uid}` determina las vistas de Administrador,
  Gerente General, Caja y Pasillo. El valor histórico `Gerente` se reconoce
  como Gerente General; no se reescriben los perfiles existentes.
- Catálogo en tiempo real con búsqueda, categorías, precios y stock mínimo.
  Los costos se guardan aparte en `productCosts/{productId}` y solo Gerencia
  puede consultarlos. Las fotos nuevas se comprimen y guardan como Base64 en
  Firestore (máximo 500 KB antes de codificar); no se suben a Firebase Storage.
  Las URLs y fotos Base64 existentes se conservan y siguen siendo compatibles.
- Entradas, salidas y ajustes de existencias con historial inmutable en
  `stockMovements`.
- Recepción de compras con proveedor, comprobante, unidades y movimiento de
  inventario en `purchases`. Los costos se guardan por separado en
  `purchaseOrderCosts`.
- Órdenes solicitadas por Administrador, cotizadas y marcadas como entregadas
  por Gerencia General, y recibidas por
  Pasillo. Cada recepción registra documento de entrega, lote, vencimiento,
  ubicación, responsable y movimiento de stock en `warehouseReceipts`,
  `warehouseLotBalances`, `warehouseLocations`, `purchaseOrders` y
  `stockMovements`. Los saldos de `warehouseLotBalances` representan unidades
  restantes por lote y ubicación; la cantidad original de recepción no se
  reutiliza como saldo disponible.
- Resumen con productos activos, alertas de stock bajo y valor de inventario al
  costo. No hay cuentas ni indicadores de demostración.
- Campana e historial para Administrador y Gerente General. Mientras la app está
  abierta, muestra notificaciones locales de productos registrados, entradas
  de stock y cruces a stock bajo.
- El Administrador puede crear cuentas de Caja y Pasillo y activar o desactivar
  esas cuentas desde la aplicación.
- Los proveedores son registros comerciales de Firestore, no roles ni cuentas
  operativas de Firebase Authentication.
- Las cuentas se crean en una instancia secundaria de Firebase Authentication
  para no cerrar la sesión del Administrador. El perfil y su evento de auditoría
  se escriben en un mismo lote de Firestore.
- `firestore.rules` aplica permisos por rol y protege los costos y cambios de
  inventario. `firebase.json` no incluye un objetivo de Firebase Storage. Los
  cambios locales requieren revisión y publicación manual en Firebase; no se
  despliegan desde esta tarea. Los registros históricos no se eliminan.

## Permisos por rol

| Rol | Acceso |
| --- | --- |
| Administrador | Resumen, catálogo, existencias, compras y órdenes de almacén, reportes y usuarios operativos |
| Gerente General | Resumen, catálogo, existencias, costos, compras y reportes; sin gestión de cuentas |
| Caja | Consulta de productos e historial propio |
| Pasillo | Resumen operativo, movimientos de stock, recepción de órdenes en Almacén e historial propio |

Solo Administrador y Gerente General pueden consultar el historial consolidado de todas
las cuentas. Los demás roles solo pueden leer sus propios registros.
Los movimientos de stock y las recepciones de almacén se guardan en
transacciones de Firestore. Los documentos de entrega duplicados y las
recepciones por encima de la cantidad pendiente se rechazan. El stock del
catálogo y el stock por ubicación mantienen contadores separados para unidades
conciliadas por lote y unidades sin lote asignado. Los traslados mueven el
mismo lote entre ubicaciones y una operación no puede combinar varios lotes.
Las existencias históricas sin trazabilidad se conservan como no conciliadas:
no se asignan automáticamente a recepciones antiguas, no generan alertas de
vencimiento por lote y no se pueden trasladar hasta una conciliación física.
El reporte muestra las cantidades no conciliadas por producto y ubicación,
incluidos productos inactivos. Las entradas y ajustes positivos permanecen sin
lote; las salidas y ajustes negativos globales consumen únicamente stock no
asignado y no ubicado. Si las cantidades agregadas, por lote y por ubicación
no coinciden, las operaciones se bloquean y requieren conciliación física.
Caja, Pasillo y Administrador no tienen acceso de lectura a los costos de
compra; los perfiles Proveedor históricos no tienen acceso operativo.

## Configuración de Firebase requerida

El proyecto Firebase confirmado es `importaciones-chato`. En Firebase Console:

1. En **Authentication → Proveedores nativos**, habilita **Correo electrónico /
   contraseña**.
2. Registra una app **Web** y una app **Android**. Para Android, el identificador
   de paquete actual es `com.example.flutter_application_1`.
3. Copia de la configuración de las apps el API key, el ID de aplicación web,
   el ID de aplicación Android y el número de proyecto (sender ID). Son valores
   de configuración del SDK cliente; no compartas contraseñas ni claves
   privadas.
4. Para **Android**, `android/app/google-services.json` ya incluye la
   configuración de la app Android existente; se carga automáticamente al
   ejecutar la aplicación. La app **Web** está registrada en Firebase y sus
   opciones específicas están configuradas en `lib/firebase_config.dart`.

```shell
flutter run -d chrome
```

Para compilar Android, conserva la configuración nativa existente:

```shell
flutter build apk --debug `
  --dart-define=FIREBASE_PROJECT_ID=importaciones-chato `
  --dart-define=FIREBASE_API_KEY=API_KEY `
  --dart-define=FIREBASE_MESSAGING_SENDER_ID=SENDER_ID `
  --dart-define=FIREBASE_WEB_APP_ID=WEB_APP_ID `
  --dart-define=FIREBASE_ANDROID_APP_ID=ANDROID_APP_ID
```

Si aún no se registró la app Web, el inicio de sesión web muestra un aviso de
configuración pendiente y no intenta simular una autenticación. Android usa su
archivo nativo de Firebase y no requiere esos argumentos.

## Reglas, índices y notificaciones

Las reglas de Firestore no se instalan junto con el APK. Los cambios locales de
reglas e índices requieren revisión y publicación manual; esta actualización no
se despliega automáticamente. Deben publicarse en
Firebase Console → proyecto `importaciones-chato` → **Firestore Database →
Rules**. Las reglas limitan el historial remoto de notificaciones a su cuenta.
`firestore.indexes.json` declara los índices usados para movimientos propios
(`stockMovements.actorUid` + `occurredAt`), traslados propios
(`warehouseTransfers.actorUid` + `createdAt`) y órdenes filtradas por costo
separado y estado (`purchaseOrders.costSeparated` + `status`). Antes de
habilitar esas consultas en una base nueva, publica los índices y espera a que
Firebase los construya. Las reglas y los índices no se publican desde esta
tarea.

La app escucha cambios recientes de Firestore mientras está abierta y guarda
las notificaciones localmente en el teléfono. No envía avisos cuando la app está
cerrada o el sistema la detiene; el historial local permanece en el dispositivo.

La acción **Eliminar cuenta** del panel administrativo es lógica y compatible
con Spark: marca el perfil como inactivo/eliminado, registra el evento
`user_deleted` en `auditLogs` dentro de la misma transacción y lo oculta de la
lista de cuentas. Solo permite retirar cuentas de Caja, Pasillo, Gerente
General y perfiles Proveedor históricos;
protege Administradores y bloquea la autoeliminación. El perfil, Firebase
Authentication y los historiales de operaciones se conservan. El inicio de
sesión de la aplicación exige validar el perfil activo desde el servidor; las
reglas de Firestore también bloquean datos a perfiles inactivos o eliminados.

## Primera cuenta Administrador

No hay registro público ni selección de rol. Para crear la primera cuenta:

1. En Authentication, crea el usuario inicial con correo y contraseña.
2. Copia su UID y crea manualmente en Firestore el documento
   `users/{UID}` con los campos:

```text
displayName: nombre real
email: correo de la cuenta
role: Administrador
active: true
```

3. Publica las reglas e índices actualizados desde la sección Rules / Indexes de
   Firestore, o con Firebase CLI después de iniciar sesión en el proyecto:

```shell
firebase deploy --only firestore
```

El Administrador inicial podrá crear usuarios de Caja y Pasillo desde el módulo
**Usuarios y permisos**. El rol Gerente General se provisiona por separado y el
Administrador no puede asignarlo ni elevarse permisos. Los roles deben
escribirse como `Administrador`, `Gerente General`, `Caja` o `Pasillo`.

Al comenzar en una base sin datos, crea al menos un producto desde **Productos**
antes de registrar compras. El stock inicial del producto también se
registra como movimiento de inventario.

## Ejecutar y verificar

```shell
flutter pub get
flutter analyze
flutter test
```

Para publicar la web, compila con los valores Firebase de arriba y despliega
Hosting con Firebase CLI:

```shell
flutter build web
```

Para publicar web, despliega Hosting con Firebase CLI:

```shell
firebase deploy --only hosting
```
