import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide brightness preference.
///
/// Controls the app chrome, and picks which of the reader's two page color
/// sets (light or dark) the book is drawn with.
enum AppearanceMode {
  /// Follow the device's brightness setting.
  system,
  light,
  dark,
}

class AppearanceSettings {
  const AppearanceSettings({this.mode = AppearanceMode.system});

  static const AppearanceSettings defaults = AppearanceSettings();

  final AppearanceMode mode;

  AppearanceSettings copyWith({AppearanceMode? mode}) {
    return AppearanceSettings(mode: mode ?? this.mode);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{'mode': mode.name};

  factory AppearanceSettings.fromJson(Map<String, dynamic> json) {
    return AppearanceSettings(
      mode: AppearanceMode.values.firstWhere(
        (AppearanceMode value) => value.name == json['mode'],
        orElse: () => AppearanceMode.system,
      ),
    );
  }
}

/// SharedPreferences-backed store, same shape as the other stores.
class AppearanceStore extends ChangeNotifier {
  AppearanceStore._(this._preferences, AppearanceSettings value)
    : _value = value;

  /// In-memory store for tests and previews; nothing is persisted.
  AppearanceStore.memory()
    : _preferences = null,
      _value = AppearanceSettings.defaults;

  static const String _key = 'appearance_v1';

  static Future<AppearanceStore> open() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    AppearanceSettings value = AppearanceSettings.defaults;
    final String? raw = preferences.getString(_key);
    if (raw != null) {
      try {
        value = AppearanceSettings.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      } on Object {
        // A bad settings blob must never keep the app from starting.
      }
    }
    return AppearanceStore._(preferences, value);
  }

  final SharedPreferences? _preferences;
  AppearanceSettings _value;

  AppearanceSettings get value => _value;

  Future<void> update(AppearanceSettings value) async {
    _value = value;
    await _preferences?.setString(_key, jsonEncode(value.toJson()));
    notifyListeners();
  }
}

/// Makes the appearance store reachable from any screen.
class AppearanceScope extends InheritedWidget {
  const AppearanceScope({
    super.key,
    required this.store,
    required super.child,
  });

  final AppearanceStore store;

  static AppearanceStore? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppearanceScope>()?.store;

  @override
  bool updateShouldNotify(AppearanceScope old) => old.store != store;
}

/// One-tap switch between light and dark, for the reading screens.
class BrightnessToggle extends StatelessWidget {
  const BrightnessToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final AppearanceStore? store = AppearanceScope.of(context);
    if (store == null) {
      return const SizedBox.shrink();
    }
    final bool dark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: dark ? 'Switch to light mode' : 'Switch to dark mode',
      icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
      onPressed: () => store.update(
        AppearanceSettings(
          mode: dark ? AppearanceMode.light : AppearanceMode.dark,
        ),
      ),
    );
  }
}
