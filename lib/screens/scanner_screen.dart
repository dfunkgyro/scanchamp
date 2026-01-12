import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:scanner_champ/services/supabase_service.dart';
import 'package:scanner_champ/services/openai_service.dart';
import 'package:scanner_champ/models/inventory_item.dart';
import 'package:scanner_champ/services/local_identity_service.dart';
import 'package:scanner_champ/services/windows_barcode_decoder.dart';
import 'package:scanner_champ/widgets/scan_overlay.dart';
import 'package:scanner_champ/theme/app_theme.dart';
import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart';
import 'package:image_picker/image_picker.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:intl/intl.dart';

enum ScanMode {
  idle,
  checkIn,
  checkOut,
  inspection,
}

class InspectionLog {
  final String code;
  final String name;
  final bool inInventory;
  final DateTime timestamp;

  InspectionLog({
    required this.code,
    required this.name,
    required this.inInventory,
    required this.timestamp,
  });
}

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen>
    with WidgetsBindingObserver {
  final MobileScannerController _cameraController = MobileScannerController();
  final SupabaseService _supabaseService = SupabaseService();
  final OpenAIService _openAIService = OpenAIService();
  final WindowsBarcodeDecoder _windowsDecoder = createWindowsBarcodeDecoder();
  final LocalIdentityService _identityService = LocalIdentityService();
  final AudioPlayer _audioPlayer = AudioPlayer();
  final ImagePicker _imagePicker = ImagePicker();

  bool _isLoading = false;
  bool _hasPermission = false;
  bool _cameraStarted = false;
  bool _cameraStarting = false;
  bool _windowsCameraAvailable = false;
  CameraController? _windowsController;
  Future<void>? _windowsInitializeFuture;
  String? _lastCapturedPath;
  Timer? _windowsScanTimer;
  bool _windowsScanning = false;
  bool _windowsDecoding = false;
  final TextEditingController _windowsInputController = TextEditingController();
  final FocusNode _windowsInputFocus = FocusNode();
  String _lastScannedCode = '';
  String _statusMessage = 'Ready to scan';
  DateTime _lastScanTime = DateTime.now();
  bool _torchEnabled = false;
  bool _permissionPermanentlyDenied = false;
  ScanMode _scanMode = ScanMode.idle;
  bool _scanInProgress = false;
  bool _scanSuccess = false;
  ScanOverlayStyle _overlayStyle = ScanOverlayStyle.frame;
  final Duration _scanCooldown = const Duration(seconds: 3);
  DateTime _now = DateTime.now();
  Timer? _clockTimer;
  final List<InspectionLog> _inspectionLogs = [];
  String? _scannerId;
  Timer? _cameraRetryTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadOverlayStyle();
    _startClock();
    if (_isWindowsDesktop()) {
      _initializeWindowsCamera();
    } else {
      _initializeCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraController.dispose();
    _windowsController?.dispose();
    _windowsScanTimer?.cancel();
    _clockTimer?.cancel();
    _cameraRetryTimer?.cancel();
    _windowsInputController.dispose();
    _windowsInputFocus.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadOverlayStyle();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_isWindowsDesktop()) return;
    if (state == AppLifecycleState.resumed) {
      _loadOverlayStyle();
      _ensureCameraRunning();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _cameraController.stop();
      setState(() {
        _cameraStarted = false;
      });
    }
  }

  void _startClock() {
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        _now = DateTime.now();
      });
    });
  }

  Future<void> _loadOverlayStyle() async {
    final identity = await _identityService.loadIdentity();
    if (!mounted) return;
    setState(() {
      _overlayStyle = _parseOverlayStyle(identity.scanOverlayStyle);
      _scannerId = identity.scannerId?.trim().isEmpty == true
          ? null
          : identity.scannerId;
    });
  }

  ScanOverlayStyle _parseOverlayStyle(String raw) {
    switch (raw) {
      case 'crosshair':
        return ScanOverlayStyle.crosshair;
      case 'corners':
        return ScanOverlayStyle.corners;
      case 'dot':
        return ScanOverlayStyle.dot;
      case 'figma_pulse':
        return ScanOverlayStyle.figmaPulse;
      case 'figma_orbit':
        return ScanOverlayStyle.figmaOrbit;
      case 'figma_grid':
        return ScanOverlayStyle.figmaGrid;
      case 'none':
        return ScanOverlayStyle.none;
      case 'frame':
      default:
        return ScanOverlayStyle.frame;
    }
  }

  bool _isWindowsDesktop() {
    return !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;
  }

  Future<void> _initializeWindowsCamera() async {
    try {
      final cameras = await availableCameras();
      if (!mounted) return;
      if (cameras.isEmpty) {
        setState(() {
          _windowsCameraAvailable = false;
          _statusMessage = 'No camera detected';
        });
        return;
      }

      _windowsController = CameraController(
        cameras.first,
        ResolutionPreset.medium,
        enableAudio: false,
      );
      _windowsInitializeFuture = _windowsController!.initialize();
      setState(() {
        _windowsCameraAvailable = true;
        _statusMessage = 'Camera ready (Windows preview)';
      });
      _startWindowsScanner();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _windowsCameraAvailable = false;
        _statusMessage = 'Windows camera error: $e';
      });
    }
  }

  Future<void> _initializeCamera() async {
    try {
      final status = await Permission.camera.request();
      if (!mounted) return;
      setState(() {
        _hasPermission = status.isGranted;
        _permissionPermanentlyDenied =
            status.isPermanentlyDenied || status.isRestricted;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hasPermission = false;
        _permissionPermanentlyDenied = true;
        _statusMessage = 'Camera permission error: $e';
      });
    }

    if (_hasPermission) {
      await _ensureCameraRunning();
    }
  }

  Future<void> _ensureCameraRunning() async {
    if (_cameraStarted || _cameraStarting) return;
    await _startCamera();
  }

  Future<void> _startCamera() async {
    if (_cameraStarting) return;
    _cameraStarting = true;
    try {
      try {
        await _cameraController.stop();
      } catch (_) {}
      await Future.delayed(const Duration(milliseconds: 250));
      await _cameraController.start();
      if (!mounted) return;
      setState(() {
        _cameraStarted = true;
        _statusMessage = 'Ready to scan';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Camera error: $e';
        _cameraStarted = false;
      });
      _scheduleCameraRetry();
    } finally {
      _cameraStarting = false;
    }
  }

  void _scheduleCameraRetry() {
    _cameraRetryTimer?.cancel();
    _cameraRetryTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      if (_hasPermission) {
        _ensureCameraRunning();
      }
    });
  }

  void _onBarcodeDetect(BarcodeCapture capture) async {
    if (_scanMode == ScanMode.idle) return;
    if (_scanInProgress) return;

    final now = DateTime.now();
    if (now.difference(_lastScanTime) < _scanCooldown) return;

    final barcodes = capture.barcodes;
    if (barcodes.isEmpty) return;

    final String code = barcodes.first.rawValue ?? 'N/A';
    if (code == _lastScannedCode) return;

    setState(() {
      _lastScannedCode = code;
      _lastScanTime = now;
      _isLoading = true;
      _statusMessage = 'Processing: $code';
      _scanInProgress = true;
    });

    await _processScannedCode(code);

    setState(() {
      _isLoading = false;
      _scanInProgress = false;
    });
  }

  Future<void> _processScannedCode(String code) async {
    try {
      final existingItem = await _supabaseService.getInventoryItemByCode(code);

      if (_scanMode == ScanMode.inspection) {
        await _openInspectionSheet(existingItem, code);
        _setIdleMode('Inspection complete');
        return;
      }

      if (_scanMode == ScanMode.checkOut && existingItem == null) {
        setState(() {
          _statusMessage = 'Not found: $code';
        });
        _setIdleMode('Check out requires existing item');
        return;
      }

      if (existingItem != null) {
        final updatedItem = await _supabaseService.scanInventoryItem(
          code: existingItem.code,
          productName: existingItem.productName,
          category: existingItem.category,
          status: null,
          quantityDelta: _scanMode == ScanMode.checkOut ? -1 : 1,
          action: _scanMode == ScanMode.checkOut ? 'check_out' : 'check_in',
          mode: _scanMode == ScanMode.checkOut ? 'check_out' : 'check_in',
        );
        setState(() {
          final modeLabel =
              _scanMode == ScanMode.checkOut ? 'Checked out' : 'Checked in';
          _statusMessage =
              '$modeLabel: ${updatedItem.productName} (x${updatedItem.quantity})';
        });
        await _handleScanSuccess();
        _setIdleMode('Scan complete');
        return;
      }

      if (_scanMode == ScanMode.checkIn) {
        await _confirmNewItem(code);
        _setIdleMode('Check in complete');
      }
    } catch (e) {
      setState(() {
        _statusMessage = 'Error: ${e.toString()}';
      });
    }
  }

  Widget _buildScanner() {
    if (_isWindowsDesktop()) {
      return _buildWindowsCamera();
    }

    if (!_hasPermission) {
      return _buildPermissionRequest();
    }

    return Stack(
      children: [
        MobileScanner(
          controller: _cameraController,
          onDetect: _onBarcodeDetect,
          errorBuilder: (context, error) {
            return Container(
              color: Colors.black,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error, color: Colors.red, size: 64),
                    const SizedBox(height: 16),
                    Text(
                      'Camera Error: ${error?.errorDetails?.message ?? 'Unknown'}',
                      style: const TextStyle(color: Colors.white),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _startCamera,
                      child: const Text('Retry Camera'),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        ScanOverlay(
          frameColor: _overlayFrameColor(context),
          lineColor: _overlayLineColor(context),
          style: _overlayStyle,
          isActive: _scanMode != ScanMode.idle,
        ),
        if (!_cameraStarted) _buildCameraStartingOverlay(),
        _buildStatusOverlay(),
        if (_scanSuccess) _buildSuccessOverlay(),
        if (_isLoading) _buildLoadingOverlay(),
        _buildInspectionLogPanel(),
        _buildModeBar(),
      ],
    );
  }

  Color _overlayFrameColor(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    if (brightness == Brightness.dark) {
      return Colors.white;
    }
    return scheme.onSurface;
  }

  Color _overlayLineColor(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    if (brightness == Brightness.dark) {
      return Colors.cyanAccent.shade100;
    }
    return Theme.of(context).colorScheme.secondary;
  }

  Widget _buildWindowsCamera() {
    final scheme = Theme.of(context).colorScheme;
    if (!_windowsCameraAvailable) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.videocam_off, size: 64, color: scheme.error),
              const SizedBox(height: 16),
              const Text(
                'Camera not available on Windows',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Check Windows privacy settings or close other apps using the camera.',
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _initializeWindowsCamera,
                child: const Text('Retry Camera'),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: Container(
            color: Colors.black,
            child: Center(
              child: FutureBuilder<void>(
                future: _windowsInitializeFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.done &&
                      _windowsController != null) {
                    return CameraPreview(_windowsController!);
                  }
                  return const Center(child: CircularProgressIndicator());
                },
              ),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: scheme.surface,
            border: Border(
              top: BorderSide(color: scheme.outlineVariant),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: scheme.surfaceVariant,
                ),
                child: Icon(
                  _lastCapturedPath == null ? Icons.photo : Icons.check,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  _windowsScanning
                      ? 'Scanning... ${_lastCapturedPath ?? ''}'
                      : 'Scanner paused. Tap Start to resume.',
                  style: Theme.of(context).textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 12),
              ElevatedButton.icon(
                onPressed:
                    _windowsScanning ? _stopWindowsScanner : _startWindowsScanner,
                icon: Icon(
                  _windowsScanning ? Icons.pause_circle : Icons.play_circle,
                ),
                label: Text(_windowsScanning ? 'Pause' : 'Start'),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          color: scheme.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 8),
              Text(
                'USB/Keyboard Scanner Input',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _windowsInputController,
                focusNode: _windowsInputFocus,
                decoration: const InputDecoration(
                  hintText: 'Scan barcode/QR with a hardware scanner',
                  prefixIcon: Icon(Icons.keyboard),
                ),
                onSubmitted: (value) {
                  final code = value.trim();
                  if (code.isEmpty) return;
                  _windowsInputController.clear();
                  if (_scanMode == ScanMode.idle) {
                    setState(() {
                      _statusMessage = 'Select a mode to scan';
                    });
                    return;
                  }
                  final now = DateTime.now();
                  if (now.difference(_lastScanTime) < _scanCooldown) {
                    return;
                  }
                  if (code == _lastScannedCode) {
                    return;
                  }
                  setState(() {
                    _lastScanTime = now;
                    _lastScannedCode = code;
                  });
                  _processScannedCode(code);
                },
              ),
            ],
          ),
        ),
        Container(
          color: scheme.surface,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            children: [
              _buildInspectionLogPanel(),
              const SizedBox(height: 8),
              _buildModeBar(),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _captureWindowsImage() async {
    final controller = _windowsController;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }
    try {
      await _windowsInitializeFuture;
      final image = await controller.takePicture();
      if (!mounted) return;
      setState(() {
        _lastCapturedPath = image.path;
        _statusMessage = 'Captured image for review';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _statusMessage = 'Capture error: $e';
      });
    }
  }

  void _startWindowsScanner() {
    _windowsScanTimer?.cancel();
    _windowsScanning = true;
    _windowsScanTimer = Timer.periodic(const Duration(milliseconds: 900), (_) {
      _captureAndDecodeWindowsFrame();
    });
    setState(() {});
  }

  void _stopWindowsScanner() {
    _windowsScanTimer?.cancel();
    _windowsScanning = false;
    setState(() {});
  }

  Future<void> _captureAndDecodeWindowsFrame() async {
    if (_windowsDecoding || !_windowsScanning) return;
    if (_scanMode == ScanMode.idle) return;
    final controller = _windowsController;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }
    _windowsDecoding = true;
    try {
      await _windowsInitializeFuture;
      final image = await controller.takePicture();
      _lastCapturedPath = image.path;
      final decoded = await _decodeWindowsImage(image.path);
      if (decoded != null && decoded.isNotEmpty) {
        final now = DateTime.now();
        if (now.difference(_lastScanTime) < _scanCooldown) {
          return;
        }
        if (decoded == _lastScannedCode) {
          return;
        }
        setState(() {
          _lastScanTime = now;
          _lastScannedCode = decoded;
          _scanInProgress = true;
        });
        await _processScannedCode(decoded);
        if (!mounted) return;
        setState(() {
          _scanInProgress = false;
        });
      }
    } catch (_) {
      // Swallow decode errors to keep scanning loop alive.
    } finally {
      _windowsDecoding = false;
      if (_lastCapturedPath != null) {
        try {
          await File(_lastCapturedPath!).delete();
        } catch (_) {}
      }
    }
  }

  Future<String?> _decodeWindowsImage(String path) async {
    final bytes = await File(path).readAsBytes();
    final image = img.decodeImage(bytes);
    if (image == null) return null;

    final rgbaImage = image.convert(numChannels: 4);
    final bgraBytes =
        rgbaImage.getBytes(order: img.ChannelOrder.bgra);
    final decoded = _windowsDecoder.decode(
      bgraBytes,
      rgbaImage.width,
      rgbaImage.height,
      rgbaImage.width * 4,
    );
    if (decoded != null && decoded.isNotEmpty) {
      return decoded;
    }

    final source = RGBLuminanceSource(
      rgbaImage.width,
      rgbaImage.height,
      rgbaImage.getBytes(order: img.ChannelOrder.abgr).buffer.asInt32List(),
    );
    final bitmap = BinaryBitmap(GlobalHistogramBinarizer(source));
    try {
      final reader = QRCodeReader();
      final result = reader.decode(bitmap);
      return result.text;
    } catch (_) {
      return null;
    }
  }

  String _modeLabel(ScanMode mode) {
    switch (mode) {
      case ScanMode.idle:
        return 'Idle';
      case ScanMode.checkIn:
        return 'Check In';
      case ScanMode.checkOut:
        return 'Check Out';
      case ScanMode.inspection:
        return 'Inspection';
    }
  }

  Color _modeColor(BuildContext context, ScanMode mode) {
    final scheme = Theme.of(context).colorScheme;
    switch (mode) {
      case ScanMode.checkIn:
        return Colors.green;
      case ScanMode.checkOut:
        return Colors.red;
      case ScanMode.inspection:
        return scheme.primary;
      case ScanMode.idle:
      default:
        return scheme.outline;
    }
  }

  void _setIdleMode(String message) {
    setState(() {
      _scanMode = ScanMode.idle;
      _statusMessage = message;
    });
  }

  Future<void> _handleScanSuccess() async {
    try {
      await _audioPlayer.play(AssetSource('sound/scan.mp3'));
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _scanSuccess = true;
    });
    Future.delayed(const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() {
        _scanSuccess = false;
      });
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Scan successful')),
    );
  }

  void _addInspectionLog(InventoryItem? item, String code, bool inInventory) {
    final name = item?.productName ?? 'Unlisted item';
    final log = InspectionLog(
      code: code,
      name: name,
      inInventory: inInventory,
      timestamp: DateTime.now(),
    );
    setState(() {
      _inspectionLogs.insert(0, log);
      if (_inspectionLogs.length > 25) {
        _inspectionLogs.removeRange(25, _inspectionLogs.length);
      }
    });
  }

  void _showModeSelector() {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildModeTile(
              title: 'Check In',
              subtitle: 'Add item quantity',
              icon: Icons.add_circle,
              mode: ScanMode.checkIn,
            ),
            _buildModeTile(
              title: 'Check Out',
              subtitle: 'Remove item quantity',
              icon: Icons.remove_circle,
              mode: ScanMode.checkOut,
            ),
            _buildModeTile(
              title: 'Inspection',
              subtitle: 'Verify and edit item details',
              icon: Icons.fact_check,
              mode: ScanMode.inspection,
            ),
            _buildModeTile(
              title: 'Idle',
              subtitle: 'Pause scanning',
              icon: Icons.pause_circle,
              mode: ScanMode.idle,
            ),
          ],
        ),
      ),
    );
  }

  void _activateMode(ScanMode mode) {
    setState(() {
      _scanMode = mode;
      _statusMessage = mode == ScanMode.idle
          ? 'Idle mode'
          : 'Mode: ${_modeLabel(mode)}';
      _scanInProgress = false;
      _lastScannedCode = '';
      _lastScanTime = DateTime.now().subtract(const Duration(seconds: 10));
    });
  }

  Widget _buildModeBar() {
    final scheme = Theme.of(context).colorScheme;
    final modeColor = _modeColor(context, _scanMode);
    return Align(
      alignment: Alignment.bottomCenter,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: modeColor.withOpacity(0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: modeColor.withOpacity(0.35)),
        ),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: [
            _buildModeButton(
              label: 'Check In',
              icon: Icons.add_circle,
              mode: ScanMode.checkIn,
              color: Colors.green,
            ),
            _buildModeButton(
              label: 'Check Out',
              icon: Icons.remove_circle,
              mode: ScanMode.checkOut,
              color: Colors.red,
            ),
            _buildModeButton(
              label: 'Inspect',
              icon: Icons.fact_check,
              mode: ScanMode.inspection,
              color: scheme.primary,
            ),
            _buildModeButton(
              label: 'Idle',
              icon: Icons.pause_circle,
              mode: ScanMode.idle,
              color: scheme.outline,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInspectionLogPanel() {
    if (_inspectionLogs.isEmpty) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    final previewLogs =
        _inspectionLogs.take(3).toList(growable: false);
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        margin: const EdgeInsets.only(bottom: 120),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: scheme.surface.withOpacity(0.9),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  'Inspection Logs',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const Spacer(),
                TextButton(
                  onPressed: _showInspectionLogsSheet,
                  child: const Text('View all'),
                ),
              ],
            ),
            ...previewLogs.map(
              (log) => Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    Icon(
                      log.inInventory ? Icons.check_circle : Icons.warning,
                      size: 16,
                      color: log.inInventory
                          ? Colors.green
                          : scheme.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${log.name} • ${log.code}',
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      DateFormat('HH:mm').format(log.timestamp),
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showInspectionLogsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Inspection Logs',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              if (_inspectionLogs.isEmpty)
                const Text('No inspections yet.')
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemBuilder: (context, index) {
                      final log = _inspectionLogs[index];
                      return ListTile(
                        leading: Icon(
                          log.inInventory
                              ? Icons.check_circle
                              : Icons.warning,
                          color: log.inInventory
                              ? Colors.green
                              : Theme.of(context).colorScheme.error,
                        ),
                        title: Text(log.name),
                        subtitle: Text(
                          '${log.code} • ${DateFormat('yMMMd HH:mm').format(log.timestamp)}',
                        ),
                        trailing: Text(
                          log.inInventory ? 'In inventory' : 'Not found',
                          style: TextStyle(
                            color: log.inInventory
                                ? Colors.green
                                : Theme.of(context).colorScheme.error,
                          ),
                        ),
                      );
                    },
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemCount: _inspectionLogs.length,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeButton({
    required String label,
    required IconData icon,
    required ScanMode mode,
    required Color color,
  }) {
    final isSelected = _scanMode == mode;
    return FilledButton.tonalIcon(
      onPressed: () => _activateMode(mode),
      icon: Icon(icon, size: 18),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: isSelected ? color.withOpacity(0.2) : null,
        foregroundColor: isSelected ? color : null,
      ),
    );
  }

  Widget _buildModeTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required ScanMode mode,
  }) {
    final isSelected = _scanMode == mode;
    return ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: isSelected ? const Icon(Icons.check_circle) : null,
      onTap: () {
        _activateMode(mode);
        Navigator.pop(context);
      },
    );
  }

  Future<void> _openInspectionSheet(
    InventoryItem? item,
    String code,
  ) async {
    final nameController = TextEditingController(
      text: item?.productName ?? 'Product $code',
    );
    final categoryController = TextEditingController(
      text: item?.category ?? '',
    );
    final descriptionController = TextEditingController(
      text: item?.description ?? '',
    );
    final locationController = TextEditingController(
      text: item?.location ?? '',
    );
    final quantityController = TextEditingController(
      text: (item?.quantity ?? 1).toString(),
    );
    bool isInInventory = item != null;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item == null
                      ? 'Inspection - New Item'
                      : 'Inspection - Edit Item',
                  style:
                      const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Item exists in inventory'),
                  subtitle: Text(
                    isInInventory
                        ? 'Confirmed against current stock'
                        : 'Marked as not in inventory',
                  ),
                  value: isInInventory,
                  onChanged: (value) {
                    setModalState(() {
                      isInInventory = value;
                    });
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Product Name',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: categoryController,
                  decoration: const InputDecoration(
                    labelText: 'Category',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: locationController,
                  decoration: const InputDecoration(
                    labelText: 'Location',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: quantityController,
                  decoration: const InputDecoration(
                    labelText: 'Quantity',
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      if (!_openAIService.isInitialized) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('AI is not configured'),
                          ),
                        );
                        return;
                      }
                      final picked = await _imagePicker.pickImage(
                        source: ImageSource.gallery,
                      );
                      if (picked == null) return;
                      final bytes = await picked.readAsBytes();
                      final extracted =
                          await _openAIService.extractProductInfoFromImage(bytes);
                      if (extracted == null) return;
                      if (!mounted) return;
                      nameController.text =
                          extracted['product_name']?.trim().isNotEmpty == true
                              ? extracted['product_name']!
                              : nameController.text;
                      categoryController.text =
                          extracted['category']?.trim().isNotEmpty == true
                              ? extracted['category']!
                              : categoryController.text;
                      descriptionController.text =
                          extracted['description']?.trim().isNotEmpty == true
                              ? extracted['description']!
                              : descriptionController.text;
                    },
                    icon: const Icon(Icons.auto_awesome),
                    label: const Text('OCR Assist'),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton(
                      onPressed: () async {
                        final name = nameController.text.trim().isEmpty
                            ? 'Product $code'
                            : nameController.text.trim();
                        final qty = int.tryParse(quantityController.text) ?? 0;
                        if (isInInventory && qty <= 0) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Enter a valid quantity'),
                            ),
                          );
                          return;
                        }

                        try {
                          final delta = item == null ? qty : qty - item.quantity;
                          final updatedItem =
                              await _supabaseService.scanInventoryItem(
                            code: code,
                            productName: name,
                            category: categoryController.text.trim().isEmpty
                                ? null
                                : categoryController.text.trim(),
                            description: descriptionController.text.trim().isEmpty
                                ? null
                                : descriptionController.text.trim(),
                            location: locationController.text.trim().isEmpty
                                ? null
                                : locationController.text.trim(),
                            quantityDelta: delta,
                            status: null,
                            action:
                                isInInventory ? 'inspection_passed' : 'inspection_missing',
                            mode: 'inspection',
                          );
                          if (!mounted) return;
                          setState(() {
                            _statusMessage =
                                'Inspection saved: ${updatedItem.productName}';
                          });
                          _addInspectionLog(updatedItem, code, isInInventory);
                          await _handleScanSuccess();
                          Navigator.pop(context);
                        } catch (e) {
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Save failed: $e')),
                          );
                        }
                      },
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmNewItem(String code) async {
    final info = await _openAIService.suggestProductInfoFromCode(code);
    final nameController = TextEditingController(
      text: info?['product_name'] ?? 'Product $code',
    );
    final categoryController =
        TextEditingController(text: info?['category'] ?? '');
    final descriptionController =
        TextEditingController(text: info?['description'] ?? '');
    final quantityController = TextEditingController(text: '1');

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Confirm New Item',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Product Name'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: categoryController,
                decoration: const InputDecoration(labelText: 'Category'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descriptionController,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: quantityController,
                decoration: const InputDecoration(labelText: 'Quantity'),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () async {
                    if (!_openAIService.isInitialized) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('AI is not configured'),
                        ),
                      );
                      return;
                    }
                    final picked = await _imagePicker.pickImage(
                      source: ImageSource.gallery,
                    );
                    if (picked == null) return;
                    final bytes = await picked.readAsBytes();
                    final extracted =
                        await _openAIService.extractProductInfoFromImage(bytes);
                    if (extracted == null) return;
                    if (!mounted) return;
                    nameController.text =
                        extracted['product_name']?.trim().isNotEmpty == true
                            ? extracted['product_name']!
                            : nameController.text;
                    categoryController.text =
                        extracted['category']?.trim().isNotEmpty == true
                            ? extracted['category']!
                            : categoryController.text;
                    descriptionController.text =
                        extracted['description']?.trim().isNotEmpty == true
                            ? extracted['description']!
                            : descriptionController.text;
                  },
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('OCR Assist'),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: () async {
                      final qty = int.tryParse(quantityController.text) ?? 1;
                      final newItem = await _supabaseService.scanInventoryItem(
                        code: code,
                        productName: nameController.text.trim().isEmpty
                            ? 'Product $code'
                            : nameController.text.trim(),
                        category: categoryController.text.trim().isEmpty
                            ? null
                            : categoryController.text.trim(),
                        description: descriptionController.text.trim().isEmpty
                            ? null
                            : descriptionController.text.trim(),
                        quantityDelta: qty,
                        status: 'in_stock',
                        action: 'check_in',
                        mode: 'check_in',
                      );
                      if (!mounted) return;
                      setState(() {
                        _statusMessage = 'Added: ${newItem.productName}';
                      });
                      await _handleScanSuccess();
                      Navigator.pop(context);
                    },
                    child: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPermissionRequest() {
    final scheme = Theme.of(context).colorScheme;
    final helperText = _permissionHelperText();
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.camera_alt, size: 64, color: scheme.primary),
            const SizedBox(height: 16),
            const Text(
              'Camera permission required',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Scanner Champ needs camera access to scan QR codes and barcodes',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
            if (helperText.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                helperText,
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _initializeCamera,
              child: const Text('Grant Permission'),
            ),
            const SizedBox(height: 16),
            if (_permissionPermanentlyDenied)
              TextButton(
                onPressed: openAppSettings,
                child: const Text('Open Settings'),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCameraError() {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.videocam_off, size: 64, color: scheme.error),
          const SizedBox(height: 16),
          const Text('Camera not available', style: TextStyle(fontSize: 18)),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _startCamera,
            child: const Text('Start Camera'),
          ),
        ],
      ),
    );
  }

  Widget _buildCameraStartingOverlay() {
    final scheme = Theme.of(context).colorScheme;
    return Positioned.fill(
      child: Container(
        color: Colors.black.withOpacity(0.55),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(),
              const SizedBox(height: 12),
              Text(
                'Starting camera...',
                style: TextStyle(color: scheme.onSurface),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _startCamera,
                child: const Text('Retry Camera'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusOverlay() {
    final extras = Theme.of(context).extension<AppThemeExtras>();
    final scheme = Theme.of(context).colorScheme;
    final modeColor = _modeColor(context, _scanMode);
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        margin: const EdgeInsets.only(top: 60),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          gradient: extras?.panelGradient,
          color: extras == null ? Colors.black.withOpacity(0.7) : null,
          borderRadius: BorderRadius.circular(25),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: modeColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  transitionBuilder: (child, animation) {
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, 0.2),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    );
                  },
                  child: Text(
                    _statusMessage,
                    key: ValueKey(_statusMessage),
                    style: TextStyle(
                      color: scheme.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Mode: ${_modeLabel(_scanMode)}',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              DateFormat('EEE, MMM d  HH:mm:ss').format(_now),
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 11,
              ),
            ),
            if (_scannerId != null) ...[
              const SizedBox(height: 2),
              Text(
                'Scanner ID: $_scannerId',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
            ],
            const SizedBox(height: 2),
            Text(
              _scanMode == ScanMode.idle
                  ? 'Idle - tap a mode to scan'
                  : _scanInProgress
                      ? 'Scanning...'
                      : 'Ready for one scan',
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingOverlay() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      color: scheme.surface.withOpacity(0.6),
      child: Center(
        child: CircularProgressIndicator(
          valueColor: AlwaysStoppedAnimation<Color>(scheme.primary),
        ),
      ),
    );
  }

  Widget _buildSuccessOverlay() {
    return Align(
      alignment: Alignment.center,
      child: AnimatedScale(
        duration: const Duration(milliseconds: 240),
        scale: _scanSuccess ? 1 : 0.95,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 240),
          opacity: _scanSuccess ? 1 : 0,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.green.withOpacity(0.9),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_circle, color: Colors.white),
                SizedBox(width: 8),
                Text(
                  'Scan saved',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _buildScanner(),
      floatingActionButton: _buildCameraControls(),
    );
  }

  Widget _buildCameraControls() {
    return SafeArea(
      child: Wrap(
        spacing: 12,
        children: [
          FloatingActionButton(
            heroTag: 'scan_mode',
            onPressed: _showModeSelector,
            child: const Icon(Icons.tune),
          ),
          FloatingActionButton(
            heroTag: 'clear',
            onPressed: () {
              setState(() {
                _lastScannedCode = '';
                _statusMessage = 'Ready to scan';
                _scanMode = ScanMode.idle;
              });
            },
            child: const Icon(Icons.clear),
          ),
          FloatingActionButton(
            heroTag: 'flash',
            onPressed: () {
              setState(() {
                _torchEnabled = !_torchEnabled;
              });
              _cameraController.toggleTorch();
            },
            child: Icon(
              _torchEnabled ? Icons.flash_on : Icons.flash_off,
            ),
          ),
          FloatingActionButton(
            heroTag: 'camera_switch',
            onPressed: () => _cameraController.switchCamera(),
            child: const Icon(Icons.cameraswitch),
          ),
        ],
      ),
    );
  }

  String _permissionHelperText() {
    if (kIsWeb) {
      return 'Web: allow camera access in the browser address bar.';
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'iOS: Settings > Scanner Champ > Camera';
      case TargetPlatform.android:
        return 'Android: App Settings > Permissions > Camera';
      case TargetPlatform.macOS:
        return 'macOS: System Settings > Privacy & Security > Camera';
      case TargetPlatform.windows:
        return 'Windows: Settings > Privacy & security > Camera';
      case TargetPlatform.linux:
        return 'Linux: check camera permissions (Flatpak/Snap portals) or system privacy settings.';
      case TargetPlatform.fuchsia:
        return '';
    }
  }
}
