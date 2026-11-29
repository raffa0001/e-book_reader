import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persisted headwords, so saved words survive a restart without caching any
/// definition text that might go stale.
class SavedWordsStore extends ChangeNotifier {
  SavedWordsStore(this._prefs)
      : _words = _read(_prefs.getString(_key));

  static const String _key = 'dictionary.saved.v1';

  final SharedPreferences _prefs;
  List<String> _words;

  static Future<SavedWordsStore> create() async =>
      SavedWordsStore(await SharedPreferences.getInstance());

  static SavedWordsStore memory() => SavedWordsStore(_MemoryPrefs());

  List<String> get words => List<String>.unmodifiable(_words);

  bool contains(String word) =>
      _words.any((w) => w.toLowerCase() == word.toLowerCase());

  Future<void> toggle(String word) async {
    final String key = word.trim().toLowerCase();
    if (key.isEmpty) return;
    if (contains(key)) {
      _words = _words.where((w) => w.toLowerCase() != key).toList();
    } else {
      _words = <String>[..._words, key]..sort();
    }
    await _prefs.setString(_key, jsonEncode(_words));
    notifyListeners();
  }

  static List<String> _read(String? raw) {
    if (raw == null) return <String>[];
    final Object? decoded = jsonDecode(raw);
    if (decoded is! List) return <String>[];
    return decoded.whereType<String>().toList();
  }
}

class _MemoryPrefs implements SharedPreferences {
  final Map<String, Object> _values = <String, Object>{};

  @override
  Object? get(String key) => _values[key];

  @override
  Future<bool> setString(String key, String value) async {
    _values[key] = value;
    return true;
  }

  @override
  Set<String> getKeys() => _values.keys.toSet();

  @override
  bool containsKey(String key) => _values.containsKey(key);

  @override
  Future<bool> remove(String key) async => _values.remove(key) != null;

  @override
  Future<bool> clear() async {
    _values.clear();
    return true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
