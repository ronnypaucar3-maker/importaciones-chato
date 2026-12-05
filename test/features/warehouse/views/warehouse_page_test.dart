import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/warehouse/models/warehouse_models.dart';
import 'package:flutter_application_1/features/warehouse/views/warehouse_page.dart';

void main() {
  testWidgets(
    'receipt form allows today expiration and rejects excess quantity',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var receiveCalled = false;
      final order = WarehouseOrder(
        id: 'order-1',
        orderNumber: 'OC-2026-001',
        productId: 'product-1',
        productName: 'Producto de prueba',
        sku: 'SKU-01',
        quantity: 10,
        receivedQuantity: 5,
        supplier: 'Proveedor',
        reference: '',
        status: 'partial',
        createdByName: 'Gerencia',
        createdAt: DateTime(2026),
      );
      final location = WarehouseLocation(
        code: 'A-01',
        name: 'Estante 01',
        active: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: WarehouseReceiptDialog(
              order: order,
              locations: [location],
              currentStock: 20,
              onReceive:
                  ({
                    required quantity,
                    required deliveryDocument,
                    required lotCode,
                    required expirationDate,
                    required location,
                  }) async {
                    receiveCalled = true;
                    return WarehouseReceiptResult(
                      deliveryDocument: deliveryDocument,
                      beforeStock: 20,
                      afterStock: 20 + quantity,
                      receivedQuantity: quantity,
                    );
                  },
            ),
          ),
        ),
      );

      await tester.tap(find.byTooltip('Elegir vencimiento'));
      await tester.pumpAndSettle();
      final calendar = tester.widget<CalendarDatePicker>(
        find.byType(CalendarDatePicker),
      );
      expect(calendar.firstDate, DateUtils.dateOnly(DateTime.now()));
      Navigator.of(tester.element(find.byType(CalendarDatePicker))).pop();
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).first, '6');
      await tester.tap(find.text('Confirmar recepción'));
      await tester.pumpAndSettle();

      expect(find.text('Máximo 5 u. pendientes.'), findsOneWidget);
      expect(receiveCalled, isFalse);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('receipt form displays unexpected save errors', (tester) async {
    tester.view.physicalSize = const Size(900, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final order = WarehouseOrder(
      id: 'order-1',
      orderNumber: 'OC-2026-001',
      productId: 'product-1',
      productName: 'Producto de prueba',
      sku: 'SKU-01',
      quantity: 1,
      receivedQuantity: 0,
      supplier: 'Proveedor',
      reference: '',
      status: 'delivered',
      createdByName: 'Gerencia',
      createdAt: DateTime(2026),
    );
    final location = WarehouseLocation(
      code: 'A-01',
      name: 'Estante 01',
      active: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WarehouseReceiptDialog(
            order: order,
            locations: [location],
            currentStock: 20,
            onReceive:
                ({
                  required quantity,
                  required deliveryDocument,
                  required lotCode,
                  required expirationDate,
                  required location,
                }) async {
                  throw Exception('prueba de error no controlado');
                },
          ),
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField).at(1), 'GR-000045');
    await tester.enterText(find.byType(TextFormField).at(2), 'LC-2655');
    await tester.tap(find.byTooltip('Elegir vencimiento'));
    await tester.pumpAndSettle();
    tester
        .widget<CalendarDatePicker>(find.byType(CalendarDatePicker))
        .onDateChanged(DateUtils.dateOnly(DateTime.now()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Confirmar recepción'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('No se pudo guardar la recepción'),
      findsOneWidget,
    );
    expect(
      find.textContaining('prueba de error no controlado'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
