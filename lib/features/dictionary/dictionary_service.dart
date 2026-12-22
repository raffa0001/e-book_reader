import 'package:dio/dio.dart';

import 'dictionary_entry.dart';

/// Free, keyless dictionary. A small in-memory cache avoids repeat requests
/// when the same word is looked up again in one session.
class DictionaryService {
  DictionaryService({
    Dio? dio,
    this.baseUrl = 'https://api.dictionaryapi.dev/api/v2/entries/en',
  }) : _dio = dio ?? Dio();

  final Dio _dio;
  final String baseUrl;
  final Map<String, DictionaryEntry> _cache = <String, DictionaryEntry>{};

  /// Strips what a text selection drags along with a word: surrounding
  /// punctuation and quotes, a possessive ending, stray whitespace.
  static String clean(String selection) => selection
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$', unicode: true), '')
      .replaceAll(RegExp(r"['\u2019]s$"), '')
      .replaceAll(RegExp(r'\s+'), ' ');

  /// The entry for [word], or null when the dictionary does not list it.
  /// Throws [DioException] when the service cannot be reached.
  Future<DictionaryEntry?> lookup(String word) async {
    final String key = clean(word);
    if (key.isEmpty) return null;
    final DictionaryEntry? cached = _cache[key];
    if (cached != null) return cached;
    final Response<dynamic> response;
    try {
      response = await _dio.get<dynamic>(
        '$baseUrl/${Uri.encodeComponent(key)}',
      );
    } on DioException catch (error) {
      // An unlisted word is answered with 404: an answer, not a failure.
      if (error.response?.statusCode == 404) return null;
      rethrow;
    }
    final List<dynamic> body = response.data as List<dynamic>;
    if (body.isEmpty) return null;
    final DictionaryEntry entry = DictionaryEntry.fromJson(
      body.first as Map<String, dynamic>,
    );
    _cache[key] = entry;
    return entry;
  }
}
