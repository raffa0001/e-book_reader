import 'dart:convert';
import 'dart:io';

import 'package:ebooks/features/translation/translation_cache.dart';
import 'package:ebooks/features/translation/translation_engines.dart';
import 'package:ebooks/features/translation/translation_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('unescapeEntities', () {
    test('named and numeric entities', () {
      expect(
        unescapeEntities('&quot;Hi&amp; bye&quot; &#65;&#x42;&apos;'),
        '"Hi& bye" AB\'',
      );
    });

    test('amp is unescaped last so &amp;quot; stays literal', () {
      expect(unescapeEntities('&amp;quot;'), '&quot;');
    });
  });

  group('chunkText', () {
    test('keeps paragraphs intact and never exceeds the limit', () {
      final String text = List.generate(
        30,
        (int i) => 'Paragraph number $i with some extra words.',
      ).join('\n\n');
      final List<String> chunks = chunkText(text, maxChars: 120);
      expect(chunks, isNotEmpty);
      for (final String chunk in chunks) {
        expect(chunk.length, lessThanOrEqualTo(120));
      }
      // Content survives: every paragraph appears in some chunk.
      final String joined = chunks.join('\n');
      for (int i = 0; i < 30; i++) {
        expect(joined, contains('Paragraph number $i'));
      }
    });

    test('wraps oversized paragraphs on word boundaries', () {
      final String word = 'supercalifragilistic';
      final String text = List.filled(50, word).join(' ');
      final List<String> chunks = chunkText(text, maxChars: 100);
      for (final String chunk in chunks) {
        expect(chunk.length, lessThanOrEqualTo(100));
      }
      expect(chunks.join(' ').split(' '), hasLength(50));
    });

    test('empty input yields no chunks', () {
      expect(chunkText('   \n\n  ', maxChars: 10), isEmpty);
    });
  });

  group('engine response parsing', () {
    test('MyMemory returns the translated text', () {
      expect(
        MyMemoryEngine.parse(<String, dynamic>{
          'responseStatus': 200,
          'responseData': <String, dynamic>{'translatedText': 'Hello&nbsp;world'},
          'quotaFinished': false,
        }),
        'Hello world',
      );
    });

    test('MyMemory quota exhaustion is actionable', () {
      expect(
        () => MyMemoryEngine.parse(<String, dynamic>{
          'responseStatus': 200,
          'quotaFinished': true,
        }),
        throwsA(isA<TranslationException>()),
      );
    });

    test('Google returns the translated text', () {
      expect(
        GoogleCloudEngine.parse(<String, dynamic>{
          'data': <String, dynamic>{
            'translations': <Map<String, dynamic>>[
              <String, dynamic>{'translatedText': 'Hola &amp; adios'},
            ],
          },
        }),
        'Hola & adios',
      );
    });

    test('Google empty payload throws', () {
      expect(
        () => GoogleCloudEngine.parse(<String, dynamic>{
          'data': <String, dynamic>{'translations': <Map<String, dynamic>>[]},
        }),
        throwsA(isA<TranslationException>()),
      );
    });
  });

  group('engine selection', () {
    test('auto falls back to the free engine without a key', () {
      expect(
        engineFor(const TranslationSettings()).runtimeType,
        MyMemoryEngine,
      );
    });

    test('auto picks Google Cloud when a key exists', () {
      expect(
        engineFor(
          const TranslationSettings(googleApiKey: 'k'),
        ).runtimeType,
        GoogleCloudEngine,
      );
    });

    test('an explicit choice wins over the key', () {
      expect(
        engineFor(
          const TranslationSettings(
            engine: TranslationEngineChoice.mymemory,
            googleApiKey: 'k',
          ),
        ).runtimeType,
        MyMemoryEngine,
      );
    });
  });

  group('settings store', () {
    test('persists and reloads', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final TranslationSettingsStore store =
          await TranslationSettingsStore.open();
      await store.update(
        const TranslationSettings(
          engine: TranslationEngineChoice.google,
          googleApiKey: 'secret',
        ),
      );
      expect(store.value.effectiveEngine(), TranslationEngineChoice.google);

      SharedPreferences.setMockInitialValues(<String, Object>{
        'translation_settings_v1': jsonEncode(
          const TranslationSettings(
            engine: TranslationEngineChoice.google,
            googleApiKey: 'secret',
          ).toJson(),
        ),
      });
      final TranslationSettingsStore reloaded =
          await TranslationSettingsStore.open();
      expect(reloaded.value.googleApiKey, 'secret');
      expect(reloaded.value.engine, TranslationEngineChoice.google);
    });
  });

  group('translation cache', () {
    test('round-trips through a reload', () async {
      final Directory dir = await Directory.systemTemp.createTemp(
        'translation_cache_test',
      );
      addTearDown(() => dir.delete(recursive: true));

      TranslationCache cache = await TranslationCache.load(dir, 'book-1');
      expect(cache.lookup('hello'), isNull);
      await cache.store('hello', 'hola', 'mymemory');

      cache = await TranslationCache.load(dir, 'book-1');
      final CachedTranslation? hit = cache.lookup('hello');
      expect(hit, isNotNull);
      expect(hit!.text, 'hola');
      expect(hit.engine, 'mymemory');
      // Other books stay separate.
      final TranslationCache other = await TranslationCache.load(dir, 'book-2');
      expect(other.lookup('hello'), isNull);
    });

    test('corrupt cache file degrades to empty, not a crash', () async {
      final Directory dir = await Directory.systemTemp.createTemp(
        'translation_cache_corrupt',
      );
      addTearDown(() => dir.delete(recursive: true));
      await File('${dir.path}/book-1.json').writeAsString('{not json');
      final TranslationCache cache = await TranslationCache.load(dir, 'book-1');
      expect(cache.lookup('hello'), isNull);
    });
  });
}
