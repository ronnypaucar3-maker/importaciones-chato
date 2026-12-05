class InventoryControlState {
  const InventoryControlState({
    required this.productId,
    required this.revision,
    required this.activeReconciliationId,
  });

  final String productId;
  final int revision;
  final String? activeReconciliationId;

  factory InventoryControlState.fromData({
    required String productId,
    required Map<String, dynamic>? data,
  }) {
    if (data == null) {
      return InventoryControlState(
        productId: productId,
        revision: 0,
        activeReconciliationId: null,
      );
    }
    final storedProductId = data['productId'];
    final revision = data['revision'];
    final pendingId = data['activeReconciliationId'];
    if (storedProductId != productId ||
        revision is! int ||
        revision < 0 ||
        (pendingId != null && pendingId is! String)) {
      throw StateError(
        'El documento de control del producto $productId es inválido.',
      );
    }
    return InventoryControlState(
      productId: productId,
      revision: revision,
      activeReconciliationId: pendingId as String?,
    );
  }

  Map<String, Object?> toFirestore({
    required int revision,
    required String? activeReconciliationId,
    required String updatedBy,
    required Object updatedAt,
    String? lastMovementId,
    String? lastTransferId,
    String? lastReconciliationId,
    Object? createdAt,
  }) {
    return {
      'productId': productId,
      'revision': revision,
      'activeReconciliationId': activeReconciliationId,
      'updatedBy': updatedBy,
      'updatedAt': updatedAt,
      'lastMovementId': ?lastMovementId,
      'lastTransferId': ?lastTransferId,
      'lastReconciliationId': ?lastReconciliationId,
      'createdAt': ?createdAt,
    };
  }
}
