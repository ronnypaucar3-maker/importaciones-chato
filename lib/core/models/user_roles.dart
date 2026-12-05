class UserRoles {
  const UserRoles._();

  static const administrator = 'Administrador';
  static const generalManager = 'Gerente General';
  static const cashier = 'Caja';
  static const aisle = 'Pasillo';
  static const legacyManager = 'Gerente';
  static const legacySupplier = 'Proveedor';

  static String? canonicalize(String? role) =>
      role == legacyManager ? generalManager : role;

  static bool isAuthorized(String? role) => const {
    administrator,
    generalManager,
    cashier,
    aisle,
  }.contains(canonicalize(role));
}
