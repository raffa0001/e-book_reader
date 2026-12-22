import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App-wide brightness preference.
///
/// Independent from the reader's content themes (light/sepia/dark colour the
/// book itself); this controls the app chrome: library, dictionary, sheets.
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
