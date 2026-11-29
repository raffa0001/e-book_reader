import 'package:dio/dio.dart';

import 'dictionary_entry.dart';

/// Free, keyless dictionary. A small in-memory cache avoids repeat requests
/// when the same word is looked up again in one session.
class DictionaryService {
  DictionaryService({Dio? dio, this.baseUrl = 'https://api.dictionaryapi.dev/api/v2/entries/en'})
      : _dio = dio ?? Dio();

  final Dio _dio;
  final String baseUrl;
  final Map<String, DictionaryEntry> _cache = <String, DictionaryEntry>{};

  Future<DictionaryEntry?> lookup(String word) async {
    final String key = word.trim().toLowerCase();
    if (key.isEmpty) return null;
    final DictionaryEntry? cached = _cache[key];
    if (cached != null) return cached;
    final Response<dynamic> response =
        await _dio.get<dynamic>('$baseUrl/$key');
    final List<dynamic> body = response.data as List<dynamic>;
    if (body.isEmpty) return null;
    final DictionaryEntry entry =
        DictionaryEntry.fromJson(body.first as Map<String, dynamic>);
    _cache[key] = entry;
    return entry;
  }
}
