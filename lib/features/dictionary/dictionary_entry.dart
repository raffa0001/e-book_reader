/// A dictionary lookup result. Kept deliberately small so it can be stored in
/// SharedPreferences as just the headword (definitions are re-fetched/cached).
class DictionaryEntry {
  const DictionaryEntry({
    required this.word,
    this.phonetic,
    this.meanings = const <DictionaryMeaning>[],
  });

  final String word;
  final String? phonetic;
  final List<DictionaryMeaning> meanings;

  factory DictionaryEntry.fromJson(Map<String, dynamic> json) {
    final List<DictionaryMeaning> meanings = <DictionaryMeaning>[];
    for (final dynamic raw in json['meanings'] ?? const <dynamic>[]) {
      final Map<String, dynamic> meaning = raw as Map<String, dynamic>;
      final List<String> definitions = <String>[];
      final List<String> examples = <String>[];
      for (final dynamic d in meaning['definitions'] ?? const <dynamic>[]) {
        final Map<String, dynamic> def = d as Map<String, dynamic>;
        final Object? text = def['definition'];
        if (text is String && text.isNotEmpty) definitions.add(text);
        final Object? example = def['example'];
        if (example is String && example.isNotEmpty) examples.add(example);
      }
      if (definitions.isNotEmpty) {
        meanings.add(DictionaryMeaning(
          partOfSpeech: meaning['partOfSpeech'] as String? ?? '',
          definitions: definitions,
          examples: examples,
        ));
      }
    }
    return DictionaryEntry(
      word: json['word'] as String? ?? '',
      phonetic: json['phonetic'] as String? ??
          (json['phonetics'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map((m) => m['text'])
              .whereType<String>()
              .firstWhere((s) => s.isNotEmpty, orElse: () => ''),
      meanings: meanings,
    );
  }
}

class DictionaryMeaning {
  const DictionaryMeaning({
    required this.partOfSpeech,
    required this.definitions,
    required this.examples,
  });

  final String partOfSpeech;
  final List<String> definitions;
  final List<String> examples;
}
