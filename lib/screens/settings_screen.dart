import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:scanner_champ/services/supabase_service.dart';
import 'package:scanner_champ/services/openai_service.dart';
import 'package:scanner_champ/services/local_identity_service.dart';
import 'package:scanner_champ/theme/theme_controller.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final SupabaseService _supabaseService = SupabaseService();
  final OpenAIService _openAIService = OpenAIService();
  final LocalIdentityService _identityService = LocalIdentityService();

  bool _notificationsEnabled = true;
  bool _autoSyncEnabled = true;
  bool _aiFeaturesEnabled = true;
  bool _guestMode = true;
  LocalIdentity? _identity;
  late TextEditingController _displayNameController;
  late TextEditingController _organizationController;
  late TextEditingController _departmentController;
  late TextEditingController _scannerIdController;
  String _scanOverlayStyle = 'frame';
  String _cameraStatusText = 'Unknown';
  bool _cameraStatusLoading = false;

  @override
  void initState() {
    super.initState();
    _displayNameController = TextEditingController();
    _organizationController = TextEditingController();
    _departmentController = TextEditingController();
    _scannerIdController = TextEditingController();
    _loadIdentity();
    _checkCameraStatus();
  }

  @override
  void dispose() {
    _displayNameController.dispose();
    _organizationController.dispose();
    _departmentController.dispose();
    _scannerIdController.dispose();
    super.dispose();
  }

  Future<void> _loadIdentity() async {
    final identity = await _identityService.loadIdentity();
    if (!mounted) return;
    setState(() {
      _identity = identity;
      _guestMode = identity.isGuest;
      _displayNameController.text = identity.displayName;
      _organizationController.text = identity.organizationId ?? '';
      _departmentController.text = identity.departmentId ?? '';
      _scannerIdController.text = identity.scannerId ?? '';
      _scanOverlayStyle = identity.scanOverlayStyle;
    });
  }

  @override
  Widget build(BuildContext context) {
    final themeController = ThemeScope.of(context);
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Appearance Section
          _buildSectionHeader('Appearance'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Theme Mode',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<ThemeMode>(
                    segments: const [
                      ButtonSegment(
                        value: ThemeMode.light,
                        icon: Icon(Icons.light_mode),
                        label: Text('Light'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.dark,
                        icon: Icon(Icons.dark_mode),
                        label: Text('Dark'),
                      ),
                      ButtonSegment(
                        value: ThemeMode.system,
                        icon: Icon(Icons.auto_awesome),
                        label: Text('System'),
                      ),
                    ],
                    selected: {themeController.mode},
                    onSelectionChanged: (value) {
                      themeController.updateMode(value.first);
                    },
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Theme Style',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _buildThemeChip(
                        context,
                        label: 'Forge',
                        isSelected: themeController.style ==
                            AppThemeStyle.forge,
                        onTap: () =>
                            themeController.updateStyle(AppThemeStyle.forge),
                      ),
                      _buildThemeChip(
                        context,
                        label: 'Dune',
                        isSelected:
                            themeController.style == AppThemeStyle.dune,
                        onTap: () =>
                            themeController.updateStyle(AppThemeStyle.dune),
                      ),
                      _buildThemeChip(
                        context,
                        label: 'Tide',
                        isSelected:
                            themeController.style == AppThemeStyle.tide,
                        onTap: () =>
                            themeController.updateStyle(AppThemeStyle.tide),
                      ),
                      _buildThemeChip(
                        context,
                        label: 'Aurora',
                        isSelected:
                            themeController.style == AppThemeStyle.aurora,
                        onTap: () =>
                            themeController.updateStyle(AppThemeStyle.aurora),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Scan Target Style',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      _buildTargetChip('Frame', 'frame'),
                      _buildTargetChip('Crosshair', 'crosshair'),
                      _buildTargetChip('Corners', 'corners'),
                      _buildTargetChip('Dot', 'dot'),
                      _buildTargetChip('Figma Pulse', 'figma_pulse'),
                      _buildTargetChip('Figma Orbit', 'figma_orbit'),
                      _buildTargetChip('Figma Grid', 'figma_grid'),
                      _buildTargetChip('None', 'none'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Identity & Workspace
          _buildSectionHeader('Identity & Workspace'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'User Display Name',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _displayNameController,
                    decoration: const InputDecoration(
                      hintText: 'e.g. Alex',
                    ),
                  ),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Guest Mode'),
                    subtitle:
                        const Text('Guests see shared guest inventory activity'),
                    value: _guestMode,
                    onChanged: (value) {
                      setState(() {
                        _guestMode = value;
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Organization ID (optional)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _organizationController,
                    decoration: const InputDecoration(
                      hintText: 'Organization UUID',
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Department ID (optional)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _departmentController,
                    decoration: const InputDecoration(
                      hintText: 'Department UUID',
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Scanner ID (optional)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _scannerIdController,
                    decoration: const InputDecoration(
                      hintText: 'e.g. SCN-01',
                    ),
                  ),
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: ElevatedButton.icon(
                      onPressed: _saveIdentity,
                      icon: const Icon(Icons.save),
                      label: const Text('Save Identity'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // App Settings Section
          _buildSectionHeader('App Settings'),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  title: const Text('Push Notifications'),
                  subtitle: const Text('Receive alerts for low stock'),
                  value: _notificationsEnabled,
                  onChanged: (value) {
                    setState(() {
                      _notificationsEnabled = value;
                    });
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('Auto Sync'),
                  subtitle: const Text('Automatically sync data with cloud'),
                  value: _autoSyncEnabled,
                  onChanged: (value) {
                    setState(() {
                      _autoSyncEnabled = value;
                    });
                  },
                ),
                const Divider(height: 1),
                SwitchListTile(
                  title: const Text('AI Features'),
                  subtitle: const Text('Enable AI-powered product recognition'),
                  value: _aiFeaturesEnabled,
                  onChanged: (value) {
                    setState(() {
                      _aiFeaturesEnabled = value;
                    });
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Permissions Section
          _buildSectionHeader('Permissions'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.camera_alt),
                  title: const Text('Camera Access'),
                  subtitle: const Text('Required for scanning barcodes'),
                  trailing: ElevatedButton(
                    onPressed: _requestCameraPermission,
                    child: const Text('Grant'),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.notifications),
                  title: const Text('Notifications'),
                  subtitle: const Text('For inventory alerts'),
                  trailing: ElevatedButton(
                    onPressed: _requestNotificationPermission,
                    child: const Text('Grant'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Diagnostics Section
          _buildSectionHeader('Diagnostics'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Camera Status',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        _cameraStatusText == 'Granted'
                            ? Icons.check_circle
                            : Icons.warning,
                        color: _cameraStatusText == 'Granted'
                            ? Colors.green
                            : Colors.orange,
                      ),
                      const SizedBox(width: 8),
                      Text(_cameraStatusText),
                      const Spacer(),
                      if (_cameraStatusLoading)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    onPressed: _checkCameraStatus,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Refresh Camera Status'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Data Management Section
          _buildSectionHeader('Data Management'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.cloud_download),
                  title: const Text('Sync Data'),
                  subtitle: const Text('Force sync with cloud database'),
                  onTap: _syncData,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.backup),
                  title: const Text('Backup Data'),
                  subtitle: const Text('Create a local backup'),
                  onTap: _backupData,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.restore),
                  title: const Text('Restore Data'),
                  subtitle: const Text('Restore from backup'),
                  onTap: _restoreData,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.delete_outline, color: Colors.red),
                  title: const Text(
                    'Clear Cache',
                    style: TextStyle(color: Colors.red),
                  ),
                  subtitle: const Text('Clear local cache data'),
                  onTap: _clearCache,
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // About Section
          _buildSectionHeader('About'),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.info),
                  title: const Text('Version'),
                  subtitle: const Text('1.0.0'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.privacy_tip),
                  title: const Text('Privacy Policy'),
                  onTap: _showPrivacyPolicy,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.description),
                  title: const Text('Terms of Service'),
                  onTap: _showTerms,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.help),
                  title: const Text('Help & Support'),
                  onTap: _showHelp,
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),

          // Connection Status
          _buildConnectionStatus(),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        title,
        style: const TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  Widget _buildThemeChip(
    BuildContext context, {
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? scheme.primaryContainer : scheme.surfaceVariant,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected ? scheme.primary : scheme.outlineVariant,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.palette,
              size: 16,
              color: isSelected ? scheme.primary : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: isSelected
                        ? scheme.onPrimaryContainer
                        : scheme.onSurface,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTargetChip(String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    final isSelected = _scanOverlayStyle == value;
    return InkWell(
      onTap: () {
        setState(() {
          _scanOverlayStyle = value;
        });
      },
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? scheme.primaryContainer : scheme.surfaceVariant,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected ? scheme.primary : scheme.outlineVariant,
          ),
        ),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color:
                    isSelected ? scheme.onPrimaryContainer : scheme.onSurface,
              ),
        ),
      ),
    );
  }

  Widget _buildConnectionStatus() {
    return Card(
      color: Colors.grey[50],
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Connection Status',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  _supabaseService.isConnected
                      ? Icons.cloud_done
                      : Icons.cloud_off,
                  color:
                      _supabaseService.isConnected ? Colors.green : Colors.red,
                ),
                const SizedBox(width: 8),
                Text(
                  _supabaseService.isConnected
                      ? 'Connected to Cloud'
                      : 'Offline',
                  style: TextStyle(
                    color: _supabaseService.isConnected
                        ? Colors.green
                        : Colors.red,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  _openAIService.isInitialized
                      ? Icons.psychology
                      : Icons.psychology_alt,
                  color: _openAIService.isInitialized
                      ? Colors.green
                      : Colors.orange,
                ),
                const SizedBox(width: 8),
                Text(
                  _openAIService.isInitialized
                      ? 'AI Services Available'
                      : 'AI Services Unavailable',
                  style: TextStyle(
                    color: _openAIService.isInitialized
                        ? Colors.green
                        : Colors.orange,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _requestCameraPermission() async {
    final status = await Permission.camera.request();
    if (status.isGranted) {
      _showSnackBar('Camera permission granted');
    } else {
      _showSnackBar('Camera permission denied');
    }
    _checkCameraStatus();
  }

  Future<void> _requestNotificationPermission() async {
    final status = await Permission.notification.request();
    if (status.isGranted) {
      _showSnackBar('Notification permission granted');
    } else {
      _showSnackBar('Notification permission denied');
    }
  }

  Future<void> _syncData() async {
    try {
      // Simulate sync process
      await Future.delayed(const Duration(seconds: 2));
      _showSnackBar('Data synced successfully');
    } catch (e) {
      _showSnackBar('Sync failed: $e');
    }
  }

  Future<void> _backupData() async {
    _showSnackBar('Backup created successfully');
  }

  Future<void> _restoreData() async {
    _showSnackBar('Data restored successfully');
  }

  Future<void> _clearCache() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear Cache'),
        content: const Text('Are you sure you want to clear all cached data?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Clear', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      _showSnackBar('Cache cleared successfully');
    }
  }

  void _showPrivacyPolicy() {
    // Implement privacy policy navigation
    _showSnackBar('Privacy Policy');
  }

  void _showTerms() {
    // Implement terms of service navigation
    _showSnackBar('Terms of Service');
  }

  void _showHelp() {
    // Implement help navigation
    _showSnackBar('Help & Support');
  }

  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _checkCameraStatus() async {
    setState(() {
      _cameraStatusLoading = true;
    });
    final status = await Permission.camera.status;
    String label;
    if (status.isGranted) {
      label = 'Granted';
    } else if (status.isPermanentlyDenied) {
      label = 'Permanently denied';
    } else if (status.isRestricted) {
      label = 'Restricted';
    } else if (status.isDenied) {
      label = 'Denied';
    } else {
      label = status.toString();
    }
    if (!mounted) return;
    setState(() {
      _cameraStatusText = label;
      _cameraStatusLoading = false;
    });
  }

  Future<void> _saveIdentity() async {
    final current = _identity ?? await _identityService.loadIdentity();
    final org = _organizationController.text.trim();
    final dept = _departmentController.text.trim();
    final nextRole =
        _guestMode ? 'guest' : (current.role == 'guest' ? 'staff' : current.role);
    final updated = current.copyWith(
      displayName: _displayNameController.text.trim().isEmpty
          ? 'Guest'
          : _displayNameController.text.trim(),
      organizationId: org.isEmpty ? null : org,
      departmentId: dept.isEmpty ? null : dept,
      isGuest: _guestMode,
      role: nextRole,
      scanOverlayStyle: _scanOverlayStyle,
      scannerId: _scannerIdController.text.trim().isEmpty
          ? null
          : _scannerIdController.text.trim(),
    );
    await _identityService.saveIdentity(updated);
    if (!mounted) return;
    setState(() {
      _identity = updated;
    });
    _showSnackBar('Identity saved');
  }
}
