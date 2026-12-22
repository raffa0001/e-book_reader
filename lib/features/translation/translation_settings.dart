import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Which backend serves translations.
enum TranslationEngineChoice {
  /// Google Cloud when a key is configured, otherwise the free engine.
  auto,

  /// Google Cloud Translation API (bring-your-own key, free tier).
  google,

  /// MyMemory's free anonymous tier (no key, small daily quota).
  mymemory,
}

/// Persisted translation preferences: engine choice and Google key.
class TranslationSettings {
  const TranslationSettings({
    this.engine = TranslationEngineChoice.auto,
    this.googleApiKey,
  });

  static const TranslationSettings defaults = TranslationSettings();

  final TranslationEngineChoice engine;

  /// Google Cloud API key; null/empty until the user supplies one.
  final String? googleApiKey;

  bool get _hasKey =>
      googleApiKey != null && googleApiKey!.isNotEmpty;

  /// The engine actually used given [engine] and the key's presence.
  TranslationEngineChoice effectiveEngine() {
    if (engine != TranslationEngineChoice.auto) {
      return engine;
    }
    return _hasKey
        ? TranslationEngineChoice.google
        : TranslationEngineChoice.mymemory;
  }

  TranslationSettings copyWith({
    TranslationEngineChoice? engine,
    String? googleApiKey,
  }) {
    return TranslationSettings(
      engine: engine ?? this.engine,
      googleApiKey: googleApiKey ?? this.googleApiKey,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'engine': engine.name,
    'googleApiKey': googleApiKey,
  };

  factory TranslationSettings.fromJson(Map<String, dynamic> json) {
    return TranslationSettings(
      engine: TranslationEngineChoice.values.firstWhere(
        (TranslationEngineChoice value) => value.name == json['engine'],
        orElse: () => TranslationEngineChoice.auto,
      ),
      googleApiKey: json['googleApiKey'] as String?,
    );
  }
}

/// SharedPreferences-backed store, same shape as [ReaderSettingsStore].
class TranslationSettingsStore extends ChangeNotifier {
  TranslationSettingsStore._(this._preferences, TranslationSettings value)
    : _value = value;

  /// In-memory store for tests and previews; nothing is persisted.
  TranslationSettingsStore.memory()
    : _preferences = null,
      _value = TranslationSettings.defaults;

  static const String _key = 'translation_settings_v1';

  static Future<TranslationSettingsStore> open() async {
    final SharedPreferences preferences =
        await SharedPreferences.getInstance();
    TranslationSettings value = TranslationSettings.defaults;
    final String? raw = preferences.getString(_key);
    if (raw != null) {
      try {
        value = TranslationSettings.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      } on Object {
        // A bad settings blob must never keep the app from starting.
      }
    }
    return TranslationSettingsStore._(preferences, value);
  }

  final SharedPreferences? _preferences;
  TranslationSettings _value;

  TranslationSettings get value => _value;

  Future<void> update(TranslationSettings value) async {
    if (value == _value) {
      return;
    }
    _value = value;
    await _preferences?.setString(_key, jsonEncode(value.toJson()));
    notifyListeners();
  }
}
