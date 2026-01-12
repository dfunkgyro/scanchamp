import 'dart:async';
import 'dart:math';
import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:scanner_champ/models/inventory_item.dart';
import 'package:scanner_champ/services/local_identity_service.dart';

class SupabaseService {
  SupabaseService._internal();

  static final SupabaseService _instance = SupabaseService._internal();

  factory SupabaseService() => _instance;

  final SupabaseClient _client = Supabase.instance.client;
  final LocalIdentityService _identityService = LocalIdentityService();
  final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();
  bool _isConnected = false;
  bool _isInitialized = false;
  bool _isDisposed = false;
  int _retryAttempt = 0;
  Timer? _retryTimer;
  Timer? _heartbeatTimer;
  bool _realtimeListenersAdded = false;

  bool get isConnected => _isConnected;
  Stream<bool> get connectionStream => _connectionController.stream;

  Future<void> initialize() async {
    if (_isInitialized) return;
    _isInitialized = true;

    await _attemptConnection();
    _startRealtimeStatusListener();
    _startHeartbeat();
  }

  Future<void> refreshConnection() async {
    await _attemptConnection();
  }

  void handleAppLifecycle(AppLifecycleState state) {
    if (_isDisposed) return;
    if (state == AppLifecycleState.resumed) {
      _client.realtime.connect();
      refreshConnection();
    } else if (state == AppLifecycleState.paused) {
      _client.realtime.disconnect();
      _setConnected(false);
    }
  }

  void dispose() {
    _isDisposed = true;
    _retryTimer?.cancel();
    _heartbeatTimer?.cancel();
    _connectionController.close();
  }

  Future<void> _attemptConnection() async {
    try {
      await _client.from('inventory_items').select().limit(1);
      _setConnected(true);
      _retryAttempt = 0;
    } catch (e) {
      _setConnected(false);
      _scheduleReconnect();
    }
  }

  void _startRealtimeStatusListener() {
    if (_realtimeListenersAdded) return;
    _realtimeListenersAdded = true;

    _client.realtime.onOpen(() {
      if (_isDisposed) return;
      _setConnected(true);
      _retryAttempt = 0;
    });

    _client.realtime.onClose((_) {
      if (_isDisposed) return;
      _setConnected(false);
      _scheduleReconnect();
    });

    _client.realtime.onError((_) {
      if (_isDisposed) return;
      _setConnected(false);
      _scheduleReconnect();
    });
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (_isDisposed) return;
      _attemptConnection();
    });
  }

  void _scheduleReconnect() {
    if (_retryTimer?.isActive ?? false) return;
    final delaySeconds = min(30, pow(2, _retryAttempt).toInt());
    _retryAttempt = min(_retryAttempt + 1, 5);
    _retryTimer = Timer(Duration(seconds: delaySeconds), () {
      _retryTimer = null;
      _attemptConnection();
    });
  }

  void _setConnected(bool connected) {
    if (_isConnected == connected) return;
    _isConnected = connected;
    if (!_connectionController.isClosed) {
      _connectionController.add(connected);
    }
  }

  // Inventory Operations
  Future<List<InventoryItem>> getInventoryItems({String? filter}) async {
    final identity = await _identityService.loadIdentity();
    dynamic query;

    if (filter != null && filter != 'all') {
      query = _client.from('inventory_items').select().eq('status', filter);
    } else {
      query = _client.from('inventory_items').select();
    }

    if (!identity.isGuest && identity.organizationId != null) {
      query = query.eq('organization_id', identity.organizationId!);
      if (identity.departmentId != null) {
        query = query.eq('department_id', identity.departmentId!);
      }
    }

    // Apply ordering to both query types
    final response = await query
        .order('last_scanned_at', ascending: false)
        .order('scanned_at', ascending: false);
    return (response as List)
        .map((item) => InventoryItem.fromMap(item))
        .toList();
  }

  Future<InventoryItem?> getInventoryItemByCode(String code) async {
    final identity = await _identityService.loadIdentity();
    var query = _client.from('inventory_items').select().eq('code', code);
    if (!identity.isGuest && identity.organizationId != null) {
      query = query.eq('organization_id', identity.organizationId!);
      if (identity.departmentId != null) {
        query = query.eq('department_id', identity.departmentId!);
      }
    }
    final response = await query.maybeSingle();
    if (response == null) return null;
    return InventoryItem.fromMap(response);
  }

  Future<InventoryItem> addInventoryItem({
    required String code,
    required String productName,
    String? description,
    String? category,
    int quantity = 1,
    String? location,
    String status = 'pending',
    String? imageUrl,
    double? price,
    int? minStockLevel,
    int? maxStockLevel,
    String? supplier,
  }) async {
    final identity = await _identityService.loadIdentity();
    final deviceId = identity.scannerId ?? identity.deviceId;
    final response = await _client
        .from('inventory_items')
        .insert({
          'organization_id': identity.organizationId,
          'department_id': identity.departmentId,
          'is_guest': identity.isGuest,
          'code': code,
          'product_name': productName,
          'description': description,
          'category': category,
          'quantity': quantity,
          'location': location,
          'status': status,
          'scanned_at': DateTime.now().toIso8601String(),
          'last_scanned_at': DateTime.now().toIso8601String(),
          'scan_count': 1,
          'image_url': imageUrl,
          'price': price,
          'min_stock_level': minStockLevel,
          'max_stock_level': maxStockLevel,
          'supplier': supplier,
          'last_action': 'manual_add',
          'last_action_at': DateTime.now().toIso8601String(),
          'last_actor_name': identity.displayName,
          'last_actor_role': identity.role,
          'last_device_id': deviceId,
        })
        .select()
        .single();

    return InventoryItem.fromMap(response);
  }

  Future<InventoryItem> scanInventoryItem({
    required String code,
    required String productName,
    String? description,
    String? category,
    int quantityDelta = 1,
    String? location,
    String? status,
    double? price,
    int? minStockLevel,
    int? maxStockLevel,
    String? supplier,
    String action = 'scan',
    String mode = 'check_in',
  }) async {
    final identity = await _identityService.loadIdentity();
    final deviceId = identity.scannerId ?? identity.deviceId;
    final userId = _client.auth.currentUser?.id;
    final response = await _client.rpc('scan_inventory_item', params: {
      'p_code': code,
      'p_product_name': productName,
      'p_description': description,
      'p_category': category,
      'p_quantity_delta': quantityDelta,
      'p_location': location,
      'p_status': status,
      'p_price': price,
      'p_min_stock_level': minStockLevel,
      'p_max_stock_level': maxStockLevel,
      'p_supplier': supplier,
      'p_action': action,
      'p_mode': mode,
      'p_source': 'scanner',
      'p_actor_id': userId,
      'p_actor_name': identity.displayName,
      'p_actor_role': identity.role,
      'p_device_id': deviceId,
      'p_organization_id': identity.organizationId,
      'p_department_id': identity.departmentId,
      'p_is_guest': identity.isGuest,
    });

    if (response is Map<String, dynamic>) {
      return InventoryItem.fromMap(response);
    }
    if (response is List && response.isNotEmpty) {
      return InventoryItem.fromMap(response.first as Map<String, dynamic>);
    }
    throw StateError('Unexpected response from scan_inventory_item');
  }

  Future<void> updateInventoryItem(
    String id,
    Map<String, dynamic> updates,
  ) async {
    final identity = await _identityService.loadIdentity();
    final deviceId = identity.scannerId ?? identity.deviceId;
    updates['updated_at'] = DateTime.now().toIso8601String();
    updates['last_action'] = 'edit';
    updates['last_action_at'] = DateTime.now().toIso8601String();
    updates['last_actor_name'] = identity.displayName;
    updates['last_actor_role'] = identity.role;
    updates['last_device_id'] = deviceId;
    await _client.from('inventory_items').update(updates).eq('id', id);
  }

  Future<void> deleteInventoryItem(String id) async {
    await _client.from('inventory_items').delete().eq('id', id);
  }

  // Real-time subscriptions
  Stream<List<InventoryItem>> getInventoryStream({
    required bool isGuest,
    String? organizationId,
    String? departmentId,
  }) {
    dynamic stream = _client.from('inventory_items').stream(primaryKey: ['id']);
    if (!isGuest && organizationId != null) {
      stream = stream.eq('organization_id', organizationId);
      if (departmentId != null) {
        stream = stream.eq('department_id', departmentId);
      }
    }
    return stream.map(
      (data) => _sortInventoryItems(
        data.map((item) => InventoryItem.fromMap(item)).toList(),
      ),
    );
  }

  List<InventoryItem> _sortInventoryItems(List<InventoryItem> items) {
    items.sort((a, b) {
      final aTime = a.lastScannedAt ?? a.scannedAt;
      final bTime = b.lastScannedAt ?? b.scannedAt;
      return bTime.compareTo(aTime);
    });
    return items;
  }

  // Analytics
  Future<Map<String, dynamic>> getAnalytics() async {
    try {
      final response = await _client.rpc('inventory_analytics');
      if (response is Map<String, dynamic>) {
        return response;
      }
    } catch (e) {
      // Fallback to client-side analytics if RPC is unavailable.
    }

    final allItems = await _client.from('inventory_items').select();

    final statusCounts = <String, int>{};
    for (final item in allItems) {
      final status = item['status'] as String;
      statusCounts[status] = (statusCounts[status] ?? 0) + 1;
    }

    return {
      'totalItems': allItems.length,
      'statusCounts': statusCounts,
      'recentScans': allItems.take(50).toList(),
    };
  }

  // Batch operations
  Future<void> batchUpdateItems(List<Map<String, dynamic>> updates) async {
    await _client.from('inventory_items').upsert(updates);
  }

  Future<InventoryItem> allocateInventoryItem({
    required String code,
    required String allocationType,
    required int quantity,
    String? notes,
  }) async {
    final identity = await _identityService.loadIdentity();
    final deviceId = identity.scannerId ?? identity.deviceId;
    final userId = _client.auth.currentUser?.id;
    final response = await _client.rpc('allocate_inventory_item', params: {
      'p_code': code,
      'p_allocation_type': allocationType,
      'p_quantity': quantity,
      'p_notes': notes,
      'p_actor_id': userId,
      'p_actor_name': identity.displayName,
      'p_actor_role': identity.role,
      'p_device_id': deviceId,
      'p_organization_id': identity.organizationId,
      'p_department_id': identity.departmentId,
      'p_is_guest': identity.isGuest,
    });
    if (response is Map<String, dynamic>) {
      return InventoryItem.fromMap(response);
    }
    if (response is List && response.isNotEmpty) {
      return InventoryItem.fromMap(response.first as Map<String, dynamic>);
    }
    throw StateError('Unexpected response from allocate_inventory_item');
  }
}
