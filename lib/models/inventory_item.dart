class InventoryItem {
  final String id;
  final String code;
  final String productName;
  final String? description;
  final String? category;
  final int quantity;
  final String? location;
  final String status;
  final DateTime scannedAt;
  final DateTime? lastScannedAt;
  final int scanCount;
  final DateTime? updatedAt;
  final String? imageUrl;
  final double? price;
  final int? minStockLevel;
  final int? maxStockLevel;
  final String? supplier;
  final String? organizationId;
  final String? departmentId;
  final bool isGuest;
  final String? lastAction;
  final DateTime? lastActionAt;
  final String? lastActorId;
  final String? lastActorName;
  final String? lastActorRole;
  final String? lastDeviceId;

  InventoryItem({
    required this.id,
    required this.code,
    required this.productName,
    this.description,
    this.category,
    required this.quantity,
    this.location,
    required this.status,
    required this.scannedAt,
    this.lastScannedAt,
    this.scanCount = 0,
    this.updatedAt,
    this.imageUrl,
    this.price,
    this.minStockLevel,
    this.maxStockLevel,
    this.supplier,
    this.organizationId,
    this.departmentId,
    this.isGuest = false,
    this.lastAction,
    this.lastActionAt,
    this.lastActorId,
    this.lastActorName,
    this.lastActorRole,
    this.lastDeviceId,
  });

  factory InventoryItem.fromMap(Map<String, dynamic> map) {
    return InventoryItem(
      id: map['id'] as String,
      code: map['code'] as String,
      productName: map['product_name'] as String? ?? 'Unknown Product',
      description: map['description'] as String?,
      category: map['category'] as String?,
      quantity: (map['quantity'] as num?)?.toInt() ?? 1,
      location: map['location'] as String?,
      status: map['status'] as String? ?? 'pending',
      scannedAt: DateTime.parse(map['scanned_at'] as String),
      lastScannedAt: map['last_scanned_at'] != null
          ? DateTime.parse(map['last_scanned_at'] as String)
          : null,
      scanCount: (map['scan_count'] as num?)?.toInt() ?? 0,
      updatedAt: map['updated_at'] != null
          ? DateTime.parse(map['updated_at'] as String)
          : null,
      imageUrl: map['image_url'] as String?,
      price: (map['price'] as num?)?.toDouble(),
      minStockLevel: (map['min_stock_level'] as num?)?.toInt(),
      maxStockLevel: (map['max_stock_level'] as num?)?.toInt(),
      supplier: map['supplier'] as String?,
      organizationId: map['organization_id'] as String?,
      departmentId: map['department_id'] as String?,
      isGuest: map['is_guest'] as bool? ?? false,
      lastAction: map['last_action'] as String?,
      lastActionAt: map['last_action_at'] != null
          ? DateTime.parse(map['last_action_at'] as String)
          : null,
      lastActorId: map['last_actor_id'] as String?,
      lastActorName: map['last_actor_name'] as String?,
      lastActorRole: map['last_actor_role'] as String?,
      lastDeviceId: map['last_device_id'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'code': code,
      'product_name': productName,
      'description': description,
      'category': category,
      'quantity': quantity,
      'location': location,
      'status': status,
      'scanned_at': scannedAt.toIso8601String(),
      'last_scanned_at': lastScannedAt?.toIso8601String(),
      'scan_count': scanCount,
      'updated_at': updatedAt?.toIso8601String(),
      'image_url': imageUrl,
      'price': price,
      'min_stock_level': minStockLevel,
      'max_stock_level': maxStockLevel,
      'supplier': supplier,
      'organization_id': organizationId,
      'department_id': departmentId,
      'is_guest': isGuest,
      'last_action': lastAction,
      'last_action_at': lastActionAt?.toIso8601String(),
      'last_actor_id': lastActorId,
      'last_actor_name': lastActorName,
      'last_actor_role': lastActorRole,
      'last_device_id': lastDeviceId,
    };
  }

  InventoryItem copyWith({
    String? id,
    String? code,
    String? productName,
    String? description,
    String? category,
    int? quantity,
    String? location,
    String? status,
    DateTime? scannedAt,
    DateTime? lastScannedAt,
    int? scanCount,
    DateTime? updatedAt,
    String? imageUrl,
    double? price,
    int? minStockLevel,
    int? maxStockLevel,
    String? supplier,
    String? organizationId,
    String? departmentId,
    bool? isGuest,
    String? lastAction,
    DateTime? lastActionAt,
    String? lastActorId,
    String? lastActorName,
    String? lastActorRole,
    String? lastDeviceId,
  }) {
    return InventoryItem(
      id: id ?? this.id,
      code: code ?? this.code,
      productName: productName ?? this.productName,
      description: description ?? this.description,
      category: category ?? this.category,
      quantity: quantity ?? this.quantity,
      location: location ?? this.location,
      status: status ?? this.status,
      scannedAt: scannedAt ?? this.scannedAt,
      lastScannedAt: lastScannedAt ?? this.lastScannedAt,
      scanCount: scanCount ?? this.scanCount,
      updatedAt: updatedAt ?? this.updatedAt,
      imageUrl: imageUrl ?? this.imageUrl,
      price: price ?? this.price,
      minStockLevel: minStockLevel ?? this.minStockLevel,
      maxStockLevel: maxStockLevel ?? this.maxStockLevel,
      supplier: supplier ?? this.supplier,
      organizationId: organizationId ?? this.organizationId,
      departmentId: departmentId ?? this.departmentId,
      isGuest: isGuest ?? this.isGuest,
      lastAction: lastAction ?? this.lastAction,
      lastActionAt: lastActionAt ?? this.lastActionAt,
      lastActorId: lastActorId ?? this.lastActorId,
      lastActorName: lastActorName ?? this.lastActorName,
      lastActorRole: lastActorRole ?? this.lastActorRole,
      lastDeviceId: lastDeviceId ?? this.lastDeviceId,
    );
  }
}
