import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// One cached translation, keyed by the hash of its source text.
class CachedTranslation {
  const CachedTranslation({
    required this.text,
    required this.engine,
    required this.createdAt,
  });

  final String text;
  final String engine;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'text': text,
    'engine': engine,
    'createdAt': createdAt.toIso8601String(),
  };

  factory CachedTranslation.fromJson(Map<String, dynamic> json) {
    return CachedTranslation(
      text: json['text'] as String? ?? '',
      engine: json['engine'] as String? ?? 'unknown',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}

/// Per-book cache of translations, stored as one JSON file next to the
/// library. Writes go through a temporary file + rename so a crash mid-write
/// cannot corrupt previous results (same discipline as the library index).
class TranslationCache {
  TranslationCache._(this._file, this._entries);

  final File _file;
  final Map<String, CachedTranslation> _entries;

  /// Open the cache for [bookId] under `<documents>/translations/`.
  static Future<TranslationCache> open(String bookId) async {
    final Directory documents = await getApplicationDocumentsDirectory();
    return load(Directory(p.join(documents.path, 'translations')), bookId);
  }

  /// Open (or create) the cache stored directly in [directory].
  static Future<TranslationCache> load(Directory directory, String bookId) async {
    await directory.create(recursive: true);
    final File file = File(p.join(directory.path, '$bookId.json'));
    final Map<String, CachedTranslation> entries =
        <String, CachedTranslation>{};
    if (await file.exists()) {
      try {
        final Map<String, dynamic> raw =
            jsonDecode(await file.readAsString()) as Map<String, dynamic>;
        for (final MapEntry<String, dynamic> entry in raw.entries) {
          if (entry.value is Map) {
            entries[entry.key] = CachedTranslation.fromJson(
              (entry.value as Map).cast<String, dynamic>(),
            );
          }
        }
      } on Object {
        // A corrupt cache only means re-translating; never block on it.
      }
    }
    return TranslationCache._(file, entries);
  }

  /// Cache key: the SHA-256 of the exact source text, so any engine can hit
  /// entries written by another.
  static String keyFor(String source) =>
      sha256.convert(utf8.encode(source)).toString();

  /// The cached translation for [source], if present.
  CachedTranslation? lookup(String source) => _entries[keyFor(source)];

  Future<void> store(String source, String translation, String engine) async {
    _entries[keyFor(source)] = CachedTranslation(
      text: translation,
      engine: engine,
      createdAt: DateTime.now(),
    );
    await _save();
  }

  Future<void> _save() async {
    final Map<String, dynamic> raw = <String, dynamic>{
      for (final MapEntry<String, CachedTranslation> entry in _entries.entries)
        entry.key: entry.value.toJson(),
    };
    final File temporary = File('${_file.path}.tmp');
    await temporary.writeAsString(jsonEncode(raw), flush: true);
    try {
      await temporary.rename(_file.path);
    } on Object {
      // rename() cannot replace an existing file on some platforms.
      await _file.delete();
      await temporary.rename(_file.path);
    }
  }
}
