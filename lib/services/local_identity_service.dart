import 'dart:convert';
import 'dart:math';
import 'package:scanner_champ/services/local_identity_store.dart';

class LocalIdentity {
  final String deviceId;
  final String displayName;
  final String role;
  final String? organizationId;
  final String? departmentId;
  final bool isGuest;
  final String scanOverlayStyle;
  final String? scannerId;

  const LocalIdentity({
    required this.deviceId,
    required this.displayName,
    required this.role,
    required this.organizationId,
    required this.departmentId,
    required this.isGuest,
    required this.scanOverlayStyle,
    required this.scannerId,
  });

  LocalIdentity copyWith({
    String? deviceId,
    String? displayName,
    String? role,
    String? organizationId,
    String? departmentId,
    bool? isGuest,
    String? scanOverlayStyle,
    String? scannerId,
  }) {
    return LocalIdentity(
      deviceId: deviceId ?? this.deviceId,
      displayName: displayName ?? this.displayName,
      role: role ?? this.role,
      organizationId: organizationId ?? this.organizationId,
      departmentId: departmentId ?? this.departmentId,
      isGuest: isGuest ?? this.isGuest,
      scanOverlayStyle: scanOverlayStyle ?? this.scanOverlayStyle,
      scannerId: scannerId ?? this.scannerId,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'device_id': deviceId,
      'display_name': displayName,
      'role': role,
      'organization_id': organizationId,
      'department_id': departmentId,
      'is_guest': isGuest,
      'scan_overlay_style': scanOverlayStyle,
      'scanner_id': scannerId,
    };
  }

  factory LocalIdentity.fromMap(Map<String, dynamic> map) {
    return LocalIdentity(
      deviceId: map['device_id'] as String? ?? '',
      displayName: map['display_name'] as String? ?? 'Guest',
      role: map['role'] as String? ?? 'guest',
      organizationId: map['organization_id'] as String?,
      departmentId: map['department_id'] as String?,
      isGuest: map['is_guest'] as bool? ?? true,
      scanOverlayStyle: map['scan_overlay_style'] as String? ?? 'figma_pulse',
      scannerId: map['scanner_id'] as String?,
    );
  }
}

class LocalIdentityService {
  final LocalIdentityStore _store = createLocalIdentityStore();
  LocalIdentity? _cachedIdentity;

  Future<LocalIdentity> loadIdentity() async {
    if (_cachedIdentity != null) return _cachedIdentity!;

    final contents = await _store.read();
    if (contents != null && contents.isNotEmpty) {
      final map = jsonDecode(contents) as Map<String, dynamic>;
      _cachedIdentity = LocalIdentity.fromMap(map);
      if (_cachedIdentity!.deviceId.isNotEmpty) {
        return _cachedIdentity!;
      }
    }

    final identity = LocalIdentity(
      deviceId: _generateDeviceId(),
      displayName: 'Guest',
      role: 'guest',
      organizationId: null,
      departmentId: null,
      isGuest: true,
      scanOverlayStyle: 'figma_pulse',
      scannerId: null,
    );
    await saveIdentity(identity);
    return identity;
  }

  Future<void> saveIdentity(LocalIdentity identity) async {
    await _store.write(jsonEncode(identity.toMap()));
    _cachedIdentity = identity;
  }

  String _generateDeviceId() {
    final rand = Random.secure();
    final buffer = StringBuffer('dev_');
    buffer.write(DateTime.now().microsecondsSinceEpoch);
    for (var i = 0; i < 6; i++) {
      buffer.write(rand.nextInt(16).toRadixString(16));
    }
    return buffer.toString();
  }
}
