import 'package:dio/dio.dart';

import 'translation_settings.dart';

/// A translation backend failure the user can act on (missing key, quota,
/// bad response). Anything else surfaces as a plain [Object] error.
class TranslationException implements Exception {
  const TranslationException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Unescape the HTML entities translation APIs like to return.
///
/// `&amp;` must be replaced last, otherwise `&amp;quot;` would double-unescape.
String unescapeEntities(String input) {
  String result = input
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&amp;', '&');
  result = result.replaceAllMapped(
    RegExp(r'&#x([0-9a-fA-F]+);'),
    (Match m) => String.fromCharCode(int.parse(m.group(1)!, radix: 16)),
  );
  result = result.replaceAllMapped(
    RegExp(r'&#(\d+);'),
    (Match m) => String.fromCharCode(int.parse(m.group(1)!)),
  );
  return result;
}

/// Split [text] into paragraph-aligned chunks no longer than [maxChars].
///
/// Paragraphs that are longer than the limit are wrapped on word boundaries;
/// no chunk ever exceeds [maxChars] unless a single word does.
List<String> chunkText(String text, {required int maxChars}) {
  final List<String> chunks = <String>[];
  final List<String> buffer = <String>[];
  int length = 0;

  void flush() {
    if (buffer.isNotEmpty) {
      chunks.add(buffer.join('\n\n'));
      buffer.clear();
      length = 0;
    }
  }

  for (final String paragraph in text.split(RegExp(r'\n\s*\n'))) {
    final String unit = paragraph.trim();
    if (unit.isEmpty) {
      continue;
    }
    if (unit.length > maxChars) {
      // Wrap the oversized paragraph on word boundaries.
      final List<String> words = unit.split(RegExp(r'\s+'));
      String line = '';
      for (final String word in words) {
        if (line.isEmpty) {
          line = word;
        } else if (line.length + 1 + word.length <= maxChars) {
          line = '$line $word';
        } else {
          if (buffer.isNotEmpty && length + 2 + line.length > maxChars) {
            flush();
          }
          buffer.add(line);
          length = line.length;
          line = word;
        }
      }
      if (line.isNotEmpty) {
        if (buffer.isNotEmpty && length + 2 + line.length > maxChars) {
          flush();
        }
        buffer.add(line);
        length = line.length;
      }
      continue;
    }
    if (buffer.isNotEmpty && length + 2 + unit.length > maxChars) {
      flush();
    }
    buffer.add(unit);
    length += (buffer.length > 1 ? 2 : 0) + unit.length;
  }
  flush();
  return chunks;
}

/// Contract shared by every translation backend.
abstract interface class TranslationEngine {
  /// Stable identifier stored with cached translations.
  String get id;

  Future<String> translate({
    required String text,
    required String targetLanguage,
    String? sourceLanguage,
  });
}

/// MyMemory's free anonymous tier. No key, but a small daily quota and no
/// auto-detection: the source language must be supplied.
class MyMemoryEngine implements TranslationEngine {
  MyMemoryEngine({Dio? dio}) : _dio = dio ?? Dio();

  final Dio _dio;

  static const String baseUrl = 'https://api.mymemory.translated.net/get';

  @override
  String get id => 'mymemory';

  /// Extract the translated text, or throw with the API's own complaint.
  static String parse(Map<String, dynamic> json) {
    if (json['quotaFinished'] == true) {
      throw const TranslationException(
        'MyMemory free quota reached for today. Try again tomorrow, or '
        'switch to Google Cloud in translation settings.',
      );
    }
    final int status = (json['responseStatus'] as num?)?.toInt() ?? 0;
    final Map<String, dynamic>? data =
        (json['responseData'] as Map?)?.cast<String, dynamic>();
    final String? text = data?['translatedText'] as String?;
    if (status != 200 || text == null || text.isEmpty) {
      final String detail = json['responseDetails'] as String? ?? 'unknown error';
      throw TranslationException('MyMemory: $detail');
    }
    return unescapeEntities(text);
  }

  @override
  Future<String> translate({
    required String text,
    required String targetLanguage,
    String? sourceLanguage,
  }) async {
    if (sourceLanguage == null || sourceLanguage.isEmpty) {
      throw const TranslationException(
        'The free engine cannot auto-detect the source language. Pick one '
        'in the language picker, or add a Google Cloud key in settings.',
      );
    }
    final List<String> chunks = chunkText(text, maxChars: 400);
    final List<String> parts = <String>[];
    for (final String chunk in chunks) {
      parts.add(parse(await _get(chunk, sourceLanguage, targetLanguage)));
    }
    return parts.join('\n\n');
  }

  Future<Map<String, dynamic>> _get(
    String chunk,
    String source,
    String target,
  ) async {
    try {
      final Response<dynamic> response = await _dio.get<dynamic>(
        baseUrl,
        queryParameters: <String, dynamic>{
          'q': chunk,
          'langpair': '$source|$target',
        },
      );
      return (response.data as Map).cast<String, dynamic>();
    } on DioException catch (error) {
      throw TranslationException('MyMemory request failed: ${error.message}');
    }
  }
}

/// Google Cloud Translation API, bring-your-own key.
///
/// Free tier covers 500k characters a month, which is generous for a
/// personal library; auto-detection of the source language is supported.
class GoogleCloudEngine implements TranslationEngine {
  GoogleCloudEngine(this._apiKey, {Dio? dio}) : _dio = dio ?? Dio();

  final String _apiKey;
  final Dio _dio;

  static const String baseUrl =
      'https://translation.googleapis.com/language/translate/v2';

  @override
  String get id => 'google';

  /// Extract the translated text, mapping API errors to actionable messages.
  static String parse(Map<String, dynamic> json) {
    final Map<String, dynamic>? data =
        (json['data'] as Map?)?.cast<String, dynamic>();
    final List<dynamic>? translations = data?['translations'] as List<dynamic>?;
    final Map<String, dynamic>? first = translations == null ||
            translations.isEmpty
        ? null
        : (translations.first as Map).cast<String, dynamic>();
    final String? text = first?['translatedText'] as String?;
    if (text == null || text.isEmpty) {
      throw const TranslationException(
        'Google Cloud returned an empty translation.',
      );
    }
    return unescapeEntities(text);
  }

  /// Map an HTTP failure to something the user can fix.
  static TranslationException describe(DioException error) {
    final int? status = error.response?.statusCode;
    final Object? body = error.response?.data;
    String detail = '';
    if (body is Map) {
      final List<dynamic>? errors =
          ((body['error'] as Map?)?['errors']) as List<dynamic>?;
      if (errors != null && errors.isNotEmpty) {
        detail = (errors.first as Map<String, dynamic>)['message'] as String? ??
            '';
      }
    }
    return switch (status) {
      400 => TranslationException(
        'Google Cloud rejected the request${detail.isEmpty ? '' : ': $detail'}',
      ),
      403 => const TranslationException(
        'Google Cloud key rejected (403). Check the key and that the '
        'Translation API is enabled.',
      ),
      429 => const TranslationException(
        'Google Cloud monthly free quota exceeded (429).',
      ),
      _ => TranslationException(
        'Google Cloud request failed (${status ?? error.type.name})'
        '${detail.isEmpty ? '' : ': $detail'}',
      ),
    };
  }

  @override
  Future<String> translate({
    required String text,
    required String targetLanguage,
    String? sourceLanguage,
  }) async {
    final List<String> chunks = chunkText(text, maxChars: 4500);
    final List<String> parts = <String>[];
    for (final String chunk in chunks) {
      parts.add(parse(await _post(chunk, sourceLanguage, targetLanguage)));
    }
    return parts.join('\n\n');
  }

  Future<Map<String, dynamic>> _post(
    String chunk,
    String? source,
    String target,
  ) async {
    try {
      final Response<dynamic> response = await _dio.post<dynamic>(
        baseUrl,
        queryParameters: <String, dynamic>{'key': _apiKey},
        data: <String, dynamic>{
          'q': chunk,
          'target': target,
          'format': 'text',
          if (source != null && source != 'auto') 'source': source,
        },
      );
      return (response.data as Map).cast<String, dynamic>();
    } on DioException catch (error) {
      throw describe(error);
    }
  }
}

/// Build the engine the settings ask for.
TranslationEngine engineFor(TranslationSettings settings) {
  return switch (settings.effectiveEngine()) {
    TranslationEngineChoice.google => GoogleCloudEngine(
      settings.googleApiKey ?? '',
    ),
    TranslationEngineChoice.mymemory => MyMemoryEngine(),
    TranslationEngineChoice.auto => throw StateError(
      'effectiveEngine never returns auto',
    ),
  };
}
