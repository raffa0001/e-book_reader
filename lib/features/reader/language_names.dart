// Human-readable names for the BCP-47 tags returned by Android's speech
// engine. Voice lists otherwise show raw tags such as `en-US` or `zh-Hans`,
// which are hard to scan at a glance.
//
// This is deliberately a small lookup table rather than a dependency: it
// covers the languages and regions Android ships TTS voices for, and falls
// back to the original subtag for anything unusual.

const Map<String, String> _languages = <String, String>{
  'af': 'Afrikaans',
  'am': 'Amharic',
  'ar': 'Arabic',
  'as': 'Assamese',
  'az': 'Azerbaijani',
  'be': 'Belarusian',
  'bg': 'Bulgarian',
  'bn': 'Bengali',
  'bs': 'Bosnian',
  'ca': 'Catalan',
  'cmn': 'Mandarin',
  'cs': 'Czech',
  'cy': 'Welsh',
  'da': 'Danish',
  'de': 'German',
  'el': 'Greek',
  'en': 'English',
  'eo': 'Esperanto',
  'es': 'Spanish',
  'et': 'Estonian',
  'eu': 'Basque',
  'fa': 'Persian',
  'fi': 'Finnish',
  'fil': 'Filipino',
  'fr': 'French',
  'ga': 'Irish',
  'gd': 'Scottish Gaelic',
  'gl': 'Galician',
  'gu': 'Gujarati',
  'haw': 'Hawaiian',
  'he': 'Hebrew',
  'hi': 'Hindi',
  'hr': 'Croatian',
  'hu': 'Hungarian',
  'hy': 'Armenian',
  'id': 'Indonesian',
  'is': 'Icelandic',
  'it': 'Italian',
  'iu': 'Inuktitut',
  'ja': 'Japanese',
  'jv': 'Javanese',
  'ka': 'Georgian',
  'kk': 'Kazakh',
  'km': 'Khmer',
  'kn': 'Kannada',
  'ko': 'Korean',
  'ky': 'Kyrgyz',
  'la': 'Latin',
  'lo': 'Lao',
  'lt': 'Lithuanian',
  'lv': 'Latvian',
  'mg': 'Malagasy',
  'mk': 'Macedonian',
  'ml': 'Malayalam',
  'mn': 'Mongolian',
  'mr': 'Marathi',
  'ms': 'Malay',
  'mt': 'Maltese',
  'my': 'Burmese',
  'nb': 'Norwegian Bokmål',
  'ne': 'Nepali',
  'nl': 'Dutch',
  'nn': 'Norwegian Nynorsk',
  'no': 'Norwegian',
  'or': 'Odia',
  'pa': 'Punjabi',
  'pl': 'Polish',
  'pt': 'Portuguese',
  'ro': 'Romanian',
  'ru': 'Russian',
  'si': 'Sinhala',
  'sk': 'Slovak',
  'sl': 'Slovenian',
  'sq': 'Albanian',
  'sr': 'Serbian',
  'su': 'Sundanese',
  'sv': 'Swedish',
  'sw': 'Swahili',
  'ta': 'Tamil',
  'te': 'Telugu',
  'th': 'Thai',
  'tr': 'Turkish',
  'uk': 'Ukrainian',
  'ur': 'Urdu',
  'uz': 'Uzbek',
  'vi': 'Vietnamese',
  'yue': 'Cantonese',
  'zh': 'Chinese',
  'zu': 'Zulu',
};

const Map<String, String> _scripts = <String, String>{
  'arab': 'Arabic script',
  'armn': 'Armenian script',
  'beng': 'Bengali script',
  'cyrl': 'Cyrillic',
  'deva': 'Devanagari',
  'grek': 'Greek script',
  'hang': 'Hangul',
  'hans': 'Simplified',
  'hant': 'Traditional',
  'hebr': 'Hebrew script',
  'jpan': 'Japanese',
  'kore': 'Korean',
  'latn': 'Latin script',
  'mymr': 'Burmese script',
  'thai': 'Thai script',
};

const Map<String, String> _regions = <String, String>{
  '001': 'Worldwide',
  '419': 'Latin America',
  'ae': 'United Arab Emirates',
  'ar': 'Argentina',
  'at': 'Austria',
  'au': 'Australia',
  'bd': 'Bangladesh',
  'be': 'Belgium',
  'bg': 'Bulgaria',
  'br': 'Brazil',
  'ca': 'Canada',
  'ch': 'Switzerland',
  'cl': 'Chile',
  'cn': 'China',
  'co': 'Colombia',
  'cz': 'Czechia',
  'de': 'Germany',
  'dk': 'Denmark',
  'eg': 'Egypt',
  'es': 'Spain',
  'fi': 'Finland',
  'fr': 'France',
  'gb': 'United Kingdom',
  'gr': 'Greece',
  'hk': 'Hong Kong',
  'hu': 'Hungary',
  'id': 'Indonesia',
  'ie': 'Ireland',
  'il': 'Israel',
  'in': 'India',
  'it': 'Italy',
  'jp': 'Japan',
  'ke': 'Kenya',
  'kr': 'South Korea',
  'kp': 'North Korea',
  'ma': 'Morocco',
  'mx': 'Mexico',
  'my': 'Malaysia',
  'ng': 'Nigeria',
  'ni': 'Nicaragua',
  'nl': 'Netherlands',
  'no': 'Norway',
  'nz': 'New Zealand',
  'pe': 'Peru',
  'ph': 'Philippines',
  'pk': 'Pakistan',
  'pl': 'Poland',
  'pt': 'Portugal',
  'ro': 'Romania',
  'ru': 'Russia',
  'sa': 'Saudi Arabia',
  'se': 'Sweden',
  'sg': 'Singapore',
  'sk': 'Slovakia',
  'th': 'Thailand',
  'tr': 'Turkey',
  'tw': 'Taiwan',
  'ua': 'Ukraine',
  'us': 'United States',
  've': 'Venezuela',
  'vn': 'Vietnam',
  'za': 'South Africa',
};

/// Turns a tag like `zh-Hant-TW` into `Chinese (Traditional, Taiwan)`.
String languageDisplayName(String tag) {
  final String normalized = tag.trim().replaceAll('_', '-');
  if (normalized.isEmpty) {
    return 'Unknown language';
  }
  final List<String> subtags = normalized.toLowerCase().split('-');
  final String language =
      _languages[subtags.first] ?? subtags.first.toUpperCase();

  final List<String> details = <String>[];
  for (final String subtag in subtags.skip(1)) {
    final String? script = _scripts[subtag];
    if (script != null) {
      details.add(script);
    }
  }
  for (final String subtag in subtags.skip(1)) {
    final String? region = _regions[subtag];
    if (region != null && !details.contains(region)) {
      details.add(region);
    }
  }
  if (details.isEmpty) {
    return language;
  }
  return '$language (${details.join(', ')})';
}
