import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'app.dart';
import 'package:scanner_champ/theme/app_theme.dart';
import 'package:scanner_champ/theme/theme_controller.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: "assets/.env");

  await Supabase.initialize(
    url: dotenv.get('SUPABASE_URL'),
    anonKey: dotenv.get('SUPABASE_ANON_KEY'),
  );

  runApp(const ScannerChampApp());
}

class ScannerChampApp extends StatefulWidget {
  const ScannerChampApp({super.key});

  @override
  State<ScannerChampApp> createState() => _ScannerChampAppState();
}

class _ScannerChampAppState extends State<ScannerChampApp> {
  final ThemeController _themeController = ThemeController();

  @override
  Widget build(BuildContext context) {
    return ThemeScope(
      controller: _themeController,
      child: Builder(
        builder: (context) {
          final controller = ThemeScope.of(context);
          return MaterialApp(
            title: 'Scanner Champ',
            theme: AppTheme.buildTheme(controller.style, Brightness.light),
            darkTheme: AppTheme.buildTheme(controller.style, Brightness.dark),
            themeMode: controller.mode,
            home: const MainApp(),
            debugShowCheckedModeBanner: false,
          );
        },
      ),
    );
  }
}
