import 'package:flutter/material.dart';
import 'package:scanner_champ/screens/scanner_screen.dart';
import 'package:scanner_champ/screens/inventory_screen.dart';
import 'package:scanner_champ/screens/analytics_screen.dart';
import 'package:scanner_champ/screens/settings_screen.dart';
import 'package:scanner_champ/widgets/status_indicator.dart';
import 'package:scanner_champ/services/supabase_service.dart';
import 'package:scanner_champ/services/openai_service.dart';
import 'package:scanner_champ/theme/app_theme.dart';

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> with WidgetsBindingObserver {
  int _currentIndex = 0;
  final SupabaseService _supabaseService = SupabaseService();
  final OpenAIService _openAIService = OpenAIService();

  final List<Widget> _screens = [
    const ScannerScreen(),
    const InventoryScreen(),
    const AnalyticsScreen(),
    const SettingsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initializeServices();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _supabaseService.handleAppLifecycle(state);
  }

  Future<void> _initializeServices() async {
    try {
      await _supabaseService.initialize();
    } catch (_) {}
    try {
      await _openAIService.initialize();
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final extras = Theme.of(context).extension<AppThemeExtras>();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Scanner Champ'),
        flexibleSpace: extras == null
            ? null
            : Container(
                decoration: BoxDecoration(gradient: extras.headerGradient),
              ),
        surfaceTintColor: Colors.transparent,
        actions: const [StatusIndicator(), SizedBox(width: 16)],
      ),
      body: IndexedStack(index: _currentIndex, children: _screens),
      bottomNavigationBar: NavigationBar(
        height: 70,
        selectedIndex: _currentIndex,
        onDestinationSelected: (int index) {
          setState(() {
            _currentIndex = index;
          });
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.qr_code_scanner),
            selectedIcon: Icon(Icons.qr_code_scanner_rounded),
            label: 'Scan',
          ),
          NavigationDestination(
            icon: Icon(Icons.inventory_2_outlined),
            selectedIcon: Icon(Icons.inventory_2_rounded),
            label: 'Inventory',
          ),
          NavigationDestination(
            icon: Icon(Icons.analytics_outlined),
            selectedIcon: Icon(Icons.analytics_rounded),
            label: 'Analytics',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
