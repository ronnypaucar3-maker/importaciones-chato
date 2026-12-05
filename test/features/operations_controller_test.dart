import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_application_1/features/operations/controllers/operations_controller.dart';

void main() {
  test('Administrator can manage catalog and requests purchases', () {
    final controller = OperationsController('Administrador');

    expect(
      controller.sections,
      containsAll([
        OperationsSection.overview,
        OperationsSection.products,
        OperationsSection.inventory,
        OperationsSection.purchases,
        OperationsSection.reports,
        OperationsSection.history,
        OperationsSection.profile,
      ]),
    );
    expect(controller.canEditProducts, isTrue);
    expect(controller.canManageInventory, isTrue);
    expect(controller.canRequestAdjustments, isTrue);
    expect(controller.canViewCosts, isFalse);
    expect(controller.canViewLotBreakdown, isTrue);
    expect(controller.canApproveOperations, isFalse);
  });

  test('General Manager reviews approvals and can see costs', () {
    final controller = OperationsController('Gerente General');

    expect(
      controller.sections,
      containsAll([
        OperationsSection.purchases,
        OperationsSection.approvals,
        OperationsSection.reports,
        OperationsSection.history,
      ]),
    );
    expect(controller.canEditProducts, isFalse);
    expect(controller.canManageInventory, isFalse);
    expect(controller.canRequestAdjustments, isFalse);
    expect(controller.canViewCosts, isTrue);
    expect(controller.canViewLotBreakdown, isTrue);
    expect(controller.canApproveOperations, isTrue);
  });

  test('legacy Gerente role resolves to General Manager permissions', () {
    final controller = OperationsController('Gerente');

    expect(controller.isGeneralManager, isTrue);
    expect(controller.canViewCosts, isTrue);
    expect(controller.canViewLotBreakdown, isTrue);
    expect(controller.sections, contains(OperationsSection.approvals));
  });

  test('Caja retains only its authorized catalog and personal sections', () {
    final controller = OperationsController('Caja');

    expect(controller.sections, [
      OperationsSection.overview,
      OperationsSection.products,
      OperationsSection.history,
      OperationsSection.profile,
    ]);
    expect(controller.canEditProducts, isFalse);
    expect(controller.canManageInventory, isFalse);
    expect(controller.canRequestAdjustments, isFalse);
    expect(controller.canViewCosts, isFalse);
    expect(controller.canViewLotBreakdown, isFalse);
    expect(controller.canApproveOperations, isFalse);
  });

  test('Pasillo retains stock and warehouse access without manager rights', () {
    final controller = OperationsController('Pasillo');

    expect(controller.sections, [
      OperationsSection.overview,
      OperationsSection.inventory,
      OperationsSection.warehouse,
      OperationsSection.history,
      OperationsSection.profile,
    ]);
    expect(controller.canEditProducts, isFalse);
    expect(controller.canManageInventory, isFalse);
    expect(controller.canRequestAdjustments, isFalse);
    expect(controller.canViewCosts, isFalse);
    expect(controller.canViewLotBreakdown, isTrue);
    expect(controller.canApproveOperations, isFalse);
  });

  test('retired supplier role receives no operational sections', () {
    final controller = OperationsController('Proveedor');

    expect(controller.sections, isEmpty);
    expect(controller.canManageInventory, isFalse);
    expect(controller.canEditProducts, isFalse);
    expect(controller.canViewLotBreakdown, isFalse);
  });

  test(
    'unknown roles receive no operation sections or elevated permissions',
    () {
      final controller = OperationsController('Desconocido');

      expect(controller.sections, isEmpty);
      expect(controller.canEditProducts, isFalse);
      expect(controller.canManageInventory, isFalse);
      expect(controller.canViewLotBreakdown, isFalse);
    },
  );
}
