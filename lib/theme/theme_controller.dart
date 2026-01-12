import 'package:flutter/material.dart';

enum AppThemeStyle {
  forge,
  dune,
  tide,
  aurora,
}

class ThemeController extends ChangeNotifier {
  ThemeMode _mode = ThemeMode.dark;
  AppThemeStyle _style = AppThemeStyle.tide;

  ThemeMode get mode => _mode;
  AppThemeStyle get style => _style;

  void updateMode(ThemeMode mode) {
    if (_mode == mode) return;
    _mode = mode;
    notifyListeners();
  }

  void updateStyle(AppThemeStyle style) {
    if (_style == style) return;
    _style = style;
    notifyListeners();
  }
}

class ThemeScope extends InheritedNotifier<ThemeController> {
  const ThemeScope({
    super.key,
    required ThemeController controller,
    required Widget child,
  }) : super(notifier: controller, child: child);

  static ThemeController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ThemeScope>();
    if (scope == null) {
      throw StateError('ThemeScope not found in widget tree');
    }
    return scope.notifier!;
  }
}
