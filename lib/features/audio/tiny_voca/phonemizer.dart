import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';

import 'g2p_model.dart';
import 'synthesis.dart';

/// One phone with its lexical stress level (0 none, 1 primary, 2 secondary).
class Phone {
  const Phone(this.symbol, this.stress);

  final String symbol;
  final int stress;

  Phone withStress(int level) => Phone(symbol, level);

  @override
  String toString() =>
      '${stress == 1
          ? 'ˈ'
          : stress == 2
          ? 'ˌ'
          : ''}$symbol';
}

/// The vocabulary in config.json (append-only; the acoustic model depends on
/// the ids). Kept here so the phonemizer never needs the model file parsed.
const List<String> kVocab = <String>[
  '<pad>',
  '<bos>',
  '<eos>',
  '<sp>',
  '<unk>',
  ',',
  '.',
  '?',
  '!',
  ';',
  ':',
  '"',
  "'",
  '(',
  ')',
  '—',
  '…',
  'p',
  'b',
  't',
  'd',
  'k',
  'ɡ',
  'f',
  'v',
  'θ',
  'ð',
  's',
  'z',
  'ʃ',
  'ʒ',
  'h',
  'm',
  'n',
  'ŋ',
  'l',
  'ɹ',
  'j',
  'w',
  'tʃ',
  'dʒ',
  'ɾ',
  'ʔ',
  'ə',
  'ɐ',
  'ɚ',
  'ᵻ',
  'ɪ',
  'i',
  'iː',
  'ɛ',
  'æ',
  'ʌ',
  'ɑː',
  'ɔ',
  'ɔː',
  'ʊ',
  'uː',
  'ɜː',
  'eɪ',
  'aɪ',
  'ɔɪ',
  'oʊ',
  'aʊ',
  'iə',
  'oː',
  'ɑːɹ',
  'ɔːɹ',
  'oːɹ',
  'ɪɹ',
  'ɛɹ',
  'ʊɹ',
  'aɪɚ',
  'aɪə',
  'əl',
  'n̩',
];

/// dizione's sentence-level phonemizer, ported to Dart. The reference GRU and
/// the full lexicon come from the pinned phonemizer assets; the normalization
/// covers the cases a book reader actually meets (contractions, numbers,
/// money, dates, times, common abbreviations, punctuation).
class Phonemizer {
  Phonemizer._();

  ///
  /// Parsing the lexicon takes long enough to freeze the screen, so the
  /// assets are read here and everything is built on a background isolate.
  static Future<Phonemizer> load() async {
    final Map<String, String> texts = <String, String>{
      for (final String name in _tables)
        name: await rootBundle.loadString('assets/tiny_voca/$name'),
    };
    return _buildInBackground(texts, await G2pModel.loadBytes());
  }

  static const List<String> _tables = <String>[
    'lexicon.tsv',
    'letters.txt',
    'exceptions.txt',
    'function_words.txt',
    'abbreviations.txt',
  ];

  // A separate function so the isolate's closure captures only the raw data.
  static Future<Phonemizer> _buildInBackground(
    Map<String, String> texts,
    G2pBytes g2p,
  ) => Isolate.run(() async {
    final Phonemizer p = Phonemizer._();
    await p._init(G2pModel.fromBytes(g2p), (String name) async => texts[name]!);
    return p;
  });

  /// Dev/host constructor: load the loose files instead of the asset bundle.
  static Future<Phonemizer> fromDirectory(Directory assets) async {
    final Phonemizer p = Phonemizer._();
    await p._init(
      G2pModel.fromFiles(
        configFile: File('${assets.path}/g2p.json'),
        manifestFile: File('${assets.path}/g2p_manifest.json'),
        binFile: File('${assets.path}/g2p.bin'),
      ),
      (String name) => File('${assets.path}/$name').readAsString(),
    );
    return p;
  }

  late final G2pModel _g2p;
  final Map<String, List<Phone>> _lexicon = <String, List<Phone>>{};
  final Map<String, List<Phone>> _exceptions = <String, List<Phone>>{};
  final Map<String, List<Phone>> _letters = <String, List<Phone>>{};
  final Map<String, _FunctionWord> _functions = <String, _FunctionWord>{};
  final Map<String, List<String>> _abbreviationWords = <String, List<String>>{};
  final Map<String, List<Phone>> _cache = <String, List<Phone>>{};

  Future<void> _init(
    G2pModel g2p,
    Future<String> Function(String name) text,
  ) async {
    _g2p = g2p;

    final String lexicon = await text('lexicon.tsv');
    for (final String line in lexicon.split('\n')) {
      if (line.isEmpty) continue;
      final int tab = line.indexOf('\t');
      if (tab <= 0) continue;
      final List<Phone> phones = fromText(line.substring(tab + 1));
      if (phones.isNotEmpty) {
        _lexicon[line.substring(0, tab)] = phones;
      }
    }

    _parseTable(await text('letters.txt'), (cols) {
      if (cols.length >= 2) _letters[cols[0]] = fromText(cols[1]);
    });
    _parseTable(await text('exceptions.txt'), (cols) {
      if (cols.length >= 2) {
        _exceptions[cols[0].toLowerCase()] = _pronunciation(cols[1]);
      }
    });
    _parseTable(await text('function_words.txt'), (cols) {
      if (cols.length >= 3) {
        _functions[cols[0]] = _FunctionWord(
          cols[1],
          fromText(cols[2]),
          cols.length > 3 ? fromText(cols[3]) : null,
        );
      }
    });
    _parseTable(await text('abbreviations.txt'), (cols) {
      if (cols.length >= 3) {
        _abbreviationWords[cols[0]] = cols[2].split(' ');
      }
    });
  }

  static void _parseTable(String text, void Function(List<String>) visit) {
    for (final String raw in text.split('\n')) {
      final String line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      visit(
        line
            .split(RegExp(r'\t+| {2,}'))
            .map((s) => s.trim())
            .where((s) => s.isNotEmpty)
            .toList(),
      );
    }
  }

  static List<Phone> _pronunciation(String value) {
    final List<String> parts = value.split(' ');
    if (parts.isNotEmpty && parts.every(_isArpabet)) {
      return _fromArpabet(parts);
    }
    return fromText(value);
  }

  static bool _isArpabet(String s) => RegExp(r'^[A-Z]+[012]?$').hasMatch(s);

  /// Parse the lexicon's `"h ə l ˈoʊ"` notation (dizione convert.from_text).
  static List<Phone> fromText(String text) {
    final List<Phone> out = <Phone>[];
    for (final String unit in text.split(RegExp(r'\s+'))) {
      if (unit.isEmpty) continue;
      int stress = 0;
      String symbol = unit;
      if (unit.startsWith('ˈ')) {
        stress = 1;
        symbol = unit.substring(1);
      } else if (unit.startsWith('ˌ')) {
        stress = 2;
        symbol = unit.substring(1);
      }
      if (kVocab.contains(symbol)) {
        out.add(Phone(symbol, stress));
      }
    }
    return out;
  }

  static const Map<String, String> _consonants = <String, String>{
    'B': 'b',
    'CH': 'tʃ',
    'D': 'd',
    'DH': 'ð',
    'F': 'f',
    'G': 'ɡ',
    'HH': 'h',
    'JH': 'dʒ',
    'K': 'k',
    'L': 'l',
    'M': 'm',
    'N': 'n',
    'NG': 'ŋ',
    'P': 'p',
    'R': 'ɹ',
    'S': 's',
    'SH': 'ʃ',
    'T': 't',
    'TH': 'θ',
    'V': 'v',
    'W': 'w',
    'Y': 'j',
    'Z': 'z',
    'ZH': 'ʒ',
  };
  static const Map<String, String> _vowels = <String, String>{
    'AA': 'ɑː',
    'AE': 'æ',
    'AH': 'ʌ',
    'AO': 'ɔː',
    'AW': 'aʊ',
    'AY': 'aɪ',
    'EH': 'ɛ',
    'ER': 'ɜː',
    'EY': 'eɪ',
    'IH': 'ɪ',
    'IY': 'iː',
    'OW': 'oʊ',
    'OY': 'ɔɪ',
    'UH': 'ʊ',
    'UW': 'uː',
  };

  /// Pragmatic ARPABET conversion for G2P output. The full convert.py rule
  /// stack needs align.json letter runs; this keeps stress and the phone
  /// inventory so the acoustic model still gets valid input.
  static List<Phone> _fromArpabet(
    List<String> symbols, {
    bool promote = false,
  }) {
    final List<Phone> out = <Phone>[];
    for (final String s in symbols) {
      final String tail = s.isEmpty ? '' : s[s.length - 1];
      final int stress = '012'.contains(tail) ? int.parse(tail) : 0;
      final String base = stress == 0 ? s : s.substring(0, s.length - 1);
      final String? vowel = _vowels[base];
      if (vowel != null) {
        out.add(Phone(vowel, stress));
      } else if (_consonants.containsKey(base)) {
        out.add(Phone(_consonants[base]!, 0));
      }
    }
    return promote ? _promote(out) : out;
  }

  static List<Phone> _promote(List<Phone> phones) {
    final List<Phone> out = List<Phone>.from(phones);
    if (out.any((Phone p) => p.stress == 1)) return out;
    int? target;
    for (int i = 0; i < out.length; i++) {
      if (_vowels.values.contains(out[i].symbol)) {
        target = i;
        break;
      }
    }
    if (target != null) {
      out[target] = Phone(out[target].symbol, 1);
    }
    return out;
  }

  /// Look up one lowercase word; returns phones with a primary stress.
  List<Phone> _word(String word) {
    final List<Phone>? cached = _cache[word];
    if (cached != null) return cached;
    List<Phone>? phones = _exceptions[word] ?? _lexicon[word];
    if (phones == null && word.endsWith("'s") && word.length > 3) {
      final List<Phone>? base = _lexicon[word.substring(0, word.length - 2)];
      if (base != null) {
        phones = <Phone>[...base, const Phone('s', 0)];
      }
    }
    phones ??= _fromArpabet(_g2p.predict(word), promote: true);
    if (phones.isEmpty) {
      phones = word
          .split('')
          .where((c) => _letters.containsKey(c))
          .fold(
            <Phone>[],
            (List<Phone> acc, String c) => <Phone>[...acc, ..._letters[c]!],
          );
    }
    if (phones.isNotEmpty && !phones.any((Phone p) => p.stress == 1)) {
      phones = _promote(phones);
    }
    _cache[word] = phones;
    return phones;
  }

  /// The full pipeline: text -> symbol ids, stress, and word boundaries.
  PhonemeInput phonemize(String text) {
    final List<_Token> stream = _normalize(text);
    final List<_Unit> clause = <_Unit>[];
    final List<String> symbols = <String>['<bos>'];
    final List<int> stress = <int>[0];
    final List<int> wordEnds = <int>[];
    final List<String> words = <String>[];

    void flush() {
      if (clause.isEmpty) return;
      _stressClause(clause);
      _joinClause(clause);
      for (final _SpokenUnit word in _groups(clause)) {
        if (word.phones.isEmpty) continue;
        if (symbols.last == 'ɹ' ||
            _isPhone(symbols.last) ||
            symbols.last == '<unk>') {
          symbols.add('<sp>');
          stress.add(0);
        }
        for (final Phone p in word.phones) {
          symbols.add(p.symbol);
          stress.add(p.stress);
        }
        wordEnds.add(symbols.length);
        words.add(word.text);
      }
      clause.clear();
    }

    for (final _Token token in stream) {
      if (token.punctuation) {
        flush();
        if (symbols.last != token.text) {
          symbols.add(token.text);
          stress.add(0);
        }
        continue;
      }
      final String word = token.text;
      final _FunctionWord? fn = _functions[word];
      final _Unit unit = fn != null
          ? _Unit(word, fn.form, fn.kind, fn.finalForm)
          : _Unit(word, _word(word), 'c', null);
      unit.attach = token.attach;
      clause.add(unit);
    }
    flush();
    symbols.add('<eos>');
    stress.add(0);

    final Map<String, int> index = <String, int>{
      for (int i = 0; i < kVocab.length; i++) kVocab[i]: i,
    };
    return PhonemeInput(
      ids: symbols.map((s) => index[s] ?? 4).toList(),
      stress: stress,
      wordEnds: wordEnds,
      words: words,
    );
  }

  static bool _isPhone(String s) {
    const int first = 17;
    return kVocab.indexOf(s) >= first && !_punctuation.contains(s);
  }

  static const Set<String> _punctuation = <String>{
    ',',
    '.',
    '?',
    '!',
    ';',
    ':',
    '"',
    "'",
    '(',
    ')',
    '—',
    '…',
  };

  // ---- sentence rules (dizione sentence.py, exact) ---------------------

  static const Set<String> _vowelSet = <String>{
    'ə',
    'ɐ',
    'ɚ',
    'ᵻ',
    'ɪ',
    'i',
    'iː',
    'ɛ',
    'æ',
    'ʌ',
    'ɑː',
    'ɔ',
    'ɔː',
    'ʊ',
    'uː',
    'ɜː',
    'eɪ',
    'aɪ',
    'ɔɪ',
    'oʊ',
    'aʊ',
    'iə',
    'oː',
    'ɑːɹ',
    'ɔːɹ',
    'oːɹ',
    'ɪɹ',
    'ɛɹ',
    'ʊɹ',
    'aɪɚ',
    'aɪə',
    'əl',
    'n̩',
  };
  static const Map<String, String> _splitR = <String, String>{
    'ɑːɹ': 'ɑː',
    'ɔːɹ': 'ɔː',
    'oːɹ': 'oː',
    'ɪɹ': 'ɪ',
    'ɛɹ': 'ɛ',
    'ʊɹ': 'ʊ',
  };
  static const Set<String> _rhotics = <String>{'ɚ', 'ɜː', 'aɪɚ'};
  static const Set<String> _noLinkBefore = <String>{'and', 'or', 'if'};
  static const Set<String> _flapBeforeVowel = <String>{'it', 'at'};

  static List<Phone> _unstress(List<Phone> p) =>
      p.map((Phone x) => Phone(x.symbol, 0)).toList();

  static void _stressClause(List<_Unit> units) {
    bool primaryFollows = false;
    for (int i = units.length - 1; i >= 0; i--) {
      final _Unit u = units[i];
      List<Phone> promoted() => u.finalForm != null
          ? List<Phone>.from(u.finalForm!)
          : _promote(u.phones);
      late List<Phone> phones;
      switch (u.kind) {
        case 'u':
          phones = _unstress(u.phones);
        case 'uf':
          phones = i == units.length - 1 ? promoted() : _unstress(u.phones);
        case 'ur':
          phones = primaryFollows ? _unstress(u.phones) : promoted();
        case 's':
          phones = primaryFollows ? u.phones : promoted();
        case 'si':
          phones = !primaryFollows
              ? promoted()
              : (i == 0 ? u.phones : _unstress(u.phones));
        case 'pf':
          phones = i == units.length - 1 ? promoted() : u.phones;
        default:
          phones = u.phones;
      }
      u.phones = phones;
      if (phones.any((Phone p) => p.stress == 1)) primaryFollows = true;
    }
    if (units.isNotEmpty &&
        !units.any((u) => u.phones.any((p) => p.stress != 0))) {
      for (final _Unit u in units.reversed) {
        if (u.phones.any((p) => _vowelSet.contains(p.symbol))) {
          u.phones = _promote(u.phones);
          break;
        }
      }
    }
  }

  static void _joinClause(List<_Unit> units) {
    for (int i = 0; i + 1 < units.length; i++) {
      final _Unit u = units[i];
      final _Unit next = units[i + 1];
      if (u.phones.isEmpty ||
          next.phones.isEmpty ||
          !_vowelSet.contains(next.phones.first.symbol)) {
        continue;
      }
      final Phone last = u.phones.last;
      if (u.word.endsWith('the') && last.symbol == 'ə') {
        u.phones.last = Phone('ɪ', last.stress);
      } else if (u.word.endsWith('to') && last.symbol == 'ə') {
        u.phones.last = Phone('ʊ', last.stress);
      } else if (_noLinkBefore.contains(next.word.split(' ').first)) {
        continue;
      } else if (_splitR.containsKey(last.symbol)) {
        u.phones.last = Phone(_splitR[last.symbol]!, last.stress);
        u.phones.add(const Phone('ɹ', 0));
      } else if (_rhotics.contains(last.symbol)) {
        u.phones.add(const Phone('ɹ', 0));
      } else if (last.symbol == 't' &&
          _flapBeforeVowel.contains(u.word) &&
          u.phones.length > 1 &&
          _vowelSet.contains(u.phones[u.phones.length - 2].symbol)) {
        u.phones.last = const Phone('ɾ', 0);
      }
    }
  }

  static List<_SpokenUnit> _groups(List<_Unit> units) {
    final List<_SpokenUnit> out = <_SpokenUnit>[];
    for (final _Unit u in units) {
      if (u.attach && out.isNotEmpty) {
        // Attached units continue the previous spoken word, so their text is
        // part of the same highlight card.
        out.last.phones.addAll(u.phones);
        out.last.text += u.word;
      } else {
        out.add(_SpokenUnit(List<Phone>.from(u.phones), u.word));
      }
    }
    return out.where((g) => g.phones.isNotEmpty).toList();
  }

  // ---- pragmatic text normalization ------------------------------------

  final List<String> _ones = const <String>[
    '',
    'one',
    'two',
    'three',
    'four',
    'five',
    'six',
    'seven',
    'eight',
    'nine',
    'ten',
    'eleven',
    'twelve',
    'thirteen',
    'fourteen',
    'fifteen',
    'sixteen',
    'seventeen',
    'eighteen',
    'nineteen',
  ];
  final List<String> _tens = const <String>[
    '',
    '',
    'twenty',
    'thirty',
    'forty',
    'fifty',
    'sixty',
    'seventy',
    'eighty',
    'ninety',
  ];
  static const List<String> _scales = <String>[
    '',
    'thousand',
    'million',
    'billion',
    'trillion',
  ];
  static const List<String> _months = <String>[
    'january',
    'february',
    'march',
    'april',
    'may',
    'june',
    'july',
    'august',
    'september',
    'october',
    'november',
    'december',
  ];
  static const Map<String, String> _ordinals = <String, String>{
    'one': 'first',
    'two': 'second',
    'three': 'third',
    'four': 'fourth',
    'five': 'fifth',
    'six': 'sixth',
    'seven': 'seventh',
    'eight': 'eighth',
    'nine': 'ninth',
    'ten': 'tenth',
    'eleven': 'eleventh',
    'twelve': 'twelfth',
    'thirteen': 'thirteenth',
    'fourteen': 'fourteenth',
    'fifteen': 'fifteenth',
    'sixteen': 'sixteenth',
    'seventeen': 'seventeenth',
    'eighteen': 'eighteenth',
    'nineteen': 'nineteenth',
    'twenty': 'twentieth',
    'thirty': 'thirtieth',
    'forty': 'fortieth',
    'fifty': 'fiftieth',
    'sixty': 'sixtieth',
    'seventy': 'seventieth',
    'eighty': 'eightieth',
    'ninety': 'ninetieth',
  };

  String _cardinal(String digits) {
    final BigInt? value = BigInt.tryParse(digits);
    if (value == null || value == BigInt.zero) return 'zero';
    if (digits.length > 15) {
      return digits.split('').map((c) => _ones[int.parse(c)]).join(' ');
    }
    int n = int.parse(digits);
    final List<String> parts = <String>[];
    int scale = 0;
    while (n > 0) {
      final int chunk = n % 1000;
      if (chunk > 0) {
        final List<String> words = <String>[];
        final int hundreds = chunk ~/ 100;
        if (hundreds > 0) words.add('${_ones[hundreds]} hundred');
        final int rest = chunk % 100;
        if (rest > 0) {
          if (rest < 20) {
            words.add(_ones[rest]);
          } else {
            final String tens = _tens[rest ~/ 10];
            final int unit = rest % 10;
            words.add(unit == 0 ? tens : '$tens-${_ones[unit]}');
          }
        }
        if (scale > 0) words.add(_scales[scale]);
        parts.insert(0, words.join(' '));
      }
      n ~/= 1000;
      scale++;
    }
    return parts.join(' ');
  }

  static const Set<String> _marks = <String>{
    ',',
    '.',
    '?',
    '!',
    ';',
    ':',
    '"',
    "'",
    '(',
    ')',
    '—',
    '…',
  };

  static bool _isSpace(String c) =>
      c == ' ' || c == '\n' || c == '\r' || c == '\t';

  static bool _isDigit(String c) =>
      c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;

  static bool _isLetter(String c) {
    final int u = c.codeUnitAt(0);
    return (u >= 65 && u <= 90) || (u >= 97 && u <= 122) || u > 127;
  }

  /// A punctuation mark is only a token boundary when it is not glued inside
  /// a number (`3.14`, `3:45`, `3,500`), a contraction (`that's`) or a
  /// currency amount (`$12.99`, `3.5%`).
  static bool _isMark(String s, int i) {
    final String c = s[i];
    if (!_marks.contains(c)) return false;
    final bool before = i > 0;
    final bool after = i + 1 < s.length;
    if (c == '.' || c == ':' || c == ',') {
      return !(before && after && _isDigit(s[i - 1]) && _isDigit(s[i + 1]));
    }
    if (c == "'") {
      return !(before && after && _isLetter(s[i - 1]) && _isLetter(s[i + 1]));
    }
    if (c == '%') return !(before && _isDigit(s[i - 1]));
    return true;
  }

  List<_Token> _normalize(String text) {
    final String cleaned = text
        .replaceAll('“', '"')
        .replaceAll('”', '"')
        .replaceAll('‘', "'")
        .replaceAll('’', "'")
        .replaceAll('–', '-')
        .replaceAll('—', '—')
        .replaceAll('…', '…');
    final List<_Raw> raw = <_Raw>[];

    int i = 0;
    while (i < cleaned.length) {
      final String ch = cleaned[i];
      if (_isMark(cleaned, i)) {
        raw.add(_Raw(ch, true));
        i++;
      } else if (_isSpace(ch)) {
        i++;
      } else {
        final StringBuffer word = StringBuffer();
        while (i < cleaned.length &&
            !_isSpace(cleaned[i]) &&
            !_isMark(cleaned, i)) {
          word.write(cleaned[i]);
          i++;
        }
        if (word.isNotEmpty) raw.add(_Raw(word.toString(), false));
      }
    }

    final List<_Token> out = <_Token>[];
    for (int k = 0; k < raw.length; k++) {
      final _Raw token = raw[k];
      if (token.punctuation) {
        out.add(_Token(token.text, true));
        continue;
      }
      String word = token.text.toLowerCase();
      final bool hasDigit = word.codeUnits.any((c) => c >= 48 && c <= 57);

      // Money: $12.99 / £5 / €1
      if (word.length > 1 &&
          (word.startsWith(r'$') ||
              word.startsWith('£') ||
              word.startsWith('€'))) {
        final String currency = word.startsWith('£')
            ? 'pound'
            : word.startsWith('€')
            ? 'euro'
            : 'dollar';
        out.addAll(_expandMoney(word.substring(1), currency));
        continue;
      }
      // Times: 3:30
      final List<String> time = word.split(':');
      if (time.length == 2 &&
          int.tryParse(time[0]) != null &&
          int.tryParse(time[1]) != null) {
        out.addAll(_words('${_cardinal(time[0])} ${_cardinal(time[1])}'));
        continue;
      }
      // Dates: 3/14 or 14.03.2026
      final List<String> date = word.split(RegExp(r'[/\\]'));
      if (date.length == 2 &&
          int.tryParse(date[0]) != null &&
          int.tryParse(date[1]) != null) {
        final int month = int.parse(date[0]);
        if (month >= 1 && month <= 12) {
          out.addAll(
            _words('${_months[month - 1]} ${_ordinal(_cardinal(date[1]))}'),
          );
          continue;
        }
      }
      // Percent: 3.5%
      if (word.endsWith('%') && hasDigit) {
        final String n = word.substring(0, word.length - 1);
        final String spoken = n.contains('.')
            ? '${_cardinal(n.split('.')[0])} point ${n.split('.')[1].split('').map((c) => _ones[int.parse(c)]).join(' ')}'
            : _cardinal(n);
        out.addAll(_words('$spoken percent'));
        continue;
      }
      // "10k", "2.5k": spoken as "... thousand".
      final Match? kNumber = RegExp(r'^(\d[\d,.]*)k$').firstMatch(word);
      if (kNumber != null) {
        out.addAll(
          _words(
            '${_cardinal(kNumber.group(1)!.replaceAll(',', ''))} thousand',
          ),
        );
        continue;
      }
      // Plain numbers, decimals, ordinals ("14th"), thousands separators.
      final Match? number = RegExp(r'^(\d[\d,]*)(st|nd|rd|th)?$')
          .firstMatch(word);
      if (number != null) {
        String digits = number.group(1)!.replaceAll(',', '');
        String spoken = _cardinal(digits);
        if (number.group(2) != null) {
          spoken = _ordinal(spoken);
        }
        out.addAll(_words(spoken));
        continue;
      }
      final Match? decimal = RegExp(r'^(\d+)\.(\d+)$').firstMatch(word);
      if (decimal != null) {
        out.addAll(
          _words(
            '${_cardinal(decimal.group(1)!)} point '
            '${decimal.group(2)!.split('').map((c) => _ones[int.parse(c)]).join(' ')}',
          ),
        );
        continue;
      }

      // Abbreviations with a following full stop ("Dr." "No.").
      if (k + 1 < raw.length &&
          raw[k + 1].punctuation &&
          raw[k + 1].text == '.') {
        final List<String>? expansion = _abbreviationWords[word];
        if (expansion != null) {
          out.addAll(_words(expansion.join(' ')));
          k++; // swallow the stop
          continue;
        }
      }
      out.addAll(_splitContractions(word));
    }
    return out;
  }

  List<_Token> _words(String text) => text
      .split(RegExp(r'\s+'))
      .where((s) => s.isNotEmpty)
      .map((s) => _Token(s, false))
      .toList();

  List<_Token> _expandMoney(String amount, String currency) {
    final List<String> parts = amount.split('.');
    String whole = _cardinal(parts[0].replaceAll(',', ''));
    final String plural = currency == 'pound'
        ? 'pounds'
        : currency == 'euro'
        ? 'euros'
        : 'dollars';
    final String fraction = currency == 'pound' ? 'pence' : 'cents';
    if (whole == 'zero') {
      whole = '';
    }
    if (parts.length > 1) {
      return _words(
        '$whole ${whole.isEmpty ? '' : '$plural and '}'
                '${_cardinal(parts[1])} $fraction'
            .trim(),
      );
    }
    if (whole.isEmpty) return _words('zero $plural');
    return _words('$whole $plural');
  }

  static String _ordinal(String cardinal) {
    final String last = cardinal.split(' ').last;
    final String? replacement = _ordinals[last];
    if (replacement == null) return cardinal;
    return cardinal.substring(0, cardinal.length - last.length) + replacement;
  }

  List<_Token> _splitContractions(String word) {
    const Map<String, String> contractions = <String, String>{
      "n't": ' not',
      "'s": ' s',
      "'re": ' are',
      "'ve": ' have',
      "'ll": ' will',
      "'d": ' would',
      "'m": ' am',
    };
    for (final MapEntry<String, String> c in contractions.entries) {
      if (word.endsWith(c.key)) {
        final String stem = word.substring(0, word.length - c.key.length);
        final List<String> expansion = c.value.trim().split(' ');
        final List<_Token> out = _words(stem);
        for (int i = 0; i < expansion.length; i++) {
          out.add(_Token(expansion[i], false, attach: i == 0));
        }
        return out;
      }
    }
    return <_Token>[_Token(word, false)];
  }
}

class _Token {
  const _Token(this.text, this.punctuation, {this.attach = false});

  final String text;
  final bool punctuation;
  final bool attach;
}

class _Raw {
  const _Raw(this.text, this.punctuation);

  final String text;
  final bool punctuation;
}

class _FunctionWord {
  const _FunctionWord(this.kind, this.form, this.finalForm);

  final String kind;
  final List<Phone> form;
  final List<Phone>? finalForm;
}

class _SpokenUnit {
  _SpokenUnit(this.phones, this.text);

  final List<Phone> phones;
  String text;
}

class _Unit {
  // Sentence rules rewrite the last phone and may append a linking r, so each
  // unit must own its list — never mutate the shared lexicon/function tables.
  _Unit(this.word, List<Phone> phones, this.kind, this.finalForm)
    : phones = List<Phone>.from(phones);

  final String word;
  List<Phone> phones;
  final String kind;
  final List<Phone>? finalForm;
  bool attach = false;
}
