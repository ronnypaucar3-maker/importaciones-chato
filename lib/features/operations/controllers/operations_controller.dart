import '../../../core/models/user_roles.dart';

enum OperationsSection {
  overview,
  products,
  inventory,
  warehouse,
  purchases,
  approvals,
  reports,
  history,
  profile,
}

class OperationsController {
  const OperationsController(this.role);

  final String role;

  String get canonicalRole => UserRoles.canonicalize(role) ?? '';

  bool get isGeneralManager => canonicalRole == UserRoles.generalManager;

  bool get isManager =>
      canonicalRole == UserRoles.administrator || isGeneralManager;

  bool get canEditProducts => canonicalRole == UserRoles.administrator;

  bool get canManageInventory => canonicalRole == UserRoles.administrator;

  bool get canRequestAdjustments => canonicalRole == UserRoles.administrator;

  bool get canViewCosts => isGeneralManager;

  bool get canViewLotBreakdown => const {
    UserRoles.administrator,
    UserRoles.generalManager,
    UserRoles.aisle,
  }.contains(canonicalRole);

  bool get canApproveOperations => isGeneralManager;

  List<OperationsSection> get sections {
    return switch (canonicalRole) {
      'Administrador' => const [
        OperationsSection.overview,
        OperationsSection.products,
        OperationsSection.inventory,
        OperationsSection.purchases,
        OperationsSection.reports,
        OperationsSection.history,
        OperationsSection.profile,
      ],
      UserRoles.generalManager => const [
        OperationsSection.overview,
        OperationsSection.products,
        OperationsSection.inventory,
        OperationsSection.purchases,
        OperationsSection.approvals,
        OperationsSection.reports,
        OperationsSection.history,
        OperationsSection.profile,
      ],
      'Caja' => const [
        OperationsSection.overview,
        OperationsSection.products,
        OperationsSection.history,
        OperationsSection.profile,
      ],
      'Pasillo' => const [
        OperationsSection.overview,
        OperationsSection.inventory,
        OperationsSection.warehouse,
        OperationsSection.history,
        OperationsSection.profile,
      ],
      _ => const [],
    };
  }
}
