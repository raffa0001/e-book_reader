import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum EpubLayout { paginated, scroll }

enum PageColumns { one, two }

enum PdfLayout { pages, continuous }

enum ReaderTheme { system, light, sepia, dark }

/// Reader preferences shared by both engines. Stored as JSON in one
/// SharedPreferences key; small enough that a drift table would be overkill.
class ReaderSettings {
  const ReaderSettings({
    this.epubLayout = EpubLayout.paginated,
    this.columns = PageColumns.one,
    this.pdfLayout = PdfLayout.pages,
    this.twoPages = false,
    this.theme = ReaderTheme.system,
    this.fontScale = 1.0,
    this.ttsSpeed = 1.0,
    this.ttsVoiceId,
    this.ttsVoiceLanguage,
    this.ttsVoiceLocale,
    this.narrationFollow = true,
    this.narrationAutoAdvance = true,
    this.tinyVocaVoice = 0,
    this.tinyVocaSpeed = 1.0,
    this.curlReader = false,
  });

  static const ReaderSettings defaults = ReaderSettings();

  final EpubLayout epubLayout;
  final PageColumns columns;
  final PdfLayout pdfLayout;
  final bool twoPages;
  final ReaderTheme theme;
  final double fontScale;
  final double ttsSpeed;
  final String? ttsVoiceId;
  final String? ttsVoiceLanguage;
  final String? ttsVoiceLocale;
  final bool narrationFollow;

  /// When on-device narration finishes a page, turn to the next page and
  /// keep reading (biyori's ask); off means narration stops at page end.
  final bool narrationAutoAdvance;
  final int tinyVocaVoice;
  final double tinyVocaSpeed;

  /// Opens EPUBs in the experimental Flutter-drawn pager with a real page
  /// fold, instead of Readium.
  final bool curlReader;

  ReaderSettings copyWith({
    EpubLayout? epubLayout,
    PageColumns? columns,
    PdfLayout? pdfLayout,
    bool? twoPages,
    ReaderTheme? theme,
    double? fontScale,
    double? ttsSpeed,
    String? ttsVoiceId,
    String? ttsVoiceLanguage,
    String? ttsVoiceLocale,
    bool? narrationFollow,
    bool? narrationAutoAdvance,
    int? tinyVocaVoice,
    double? tinyVocaSpeed,
    bool? curlReader,
  }) {
    return ReaderSettings(
      epubLayout: epubLayout ?? this.epubLayout,
      columns: columns ?? this.columns,
      pdfLayout: pdfLayout ?? this.pdfLayout,
      twoPages: twoPages ?? this.twoPages,
      theme: theme ?? this.theme,
      fontScale: fontScale ?? this.fontScale,
      ttsSpeed: ttsSpeed ?? this.ttsSpeed,
      ttsVoiceId: ttsVoiceId ?? this.ttsVoiceId,
      ttsVoiceLanguage: ttsVoiceLanguage ?? this.ttsVoiceLanguage,
      ttsVoiceLocale: ttsVoiceLocale ?? this.ttsVoiceLocale,
      narrationFollow: narrationFollow ?? this.narrationFollow,
      narrationAutoAdvance: narrationAutoAdvance ?? this.narrationAutoAdvance,
      tinyVocaVoice: tinyVocaVoice ?? this.tinyVocaVoice,
      tinyVocaSpeed: tinyVocaSpeed ?? this.tinyVocaSpeed,
      curlReader: curlReader ?? this.curlReader,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'epubLayout': epubLayout.name,
    'columns': columns.name,
    'pdfLayout': pdfLayout.name,
    'twoPages': twoPages,
    'theme': theme.name,
    'fontScale': fontScale,
    'ttsSpeed': ttsSpeed,
    'ttsVoiceId': ttsVoiceId,
    'ttsVoiceLanguage': ttsVoiceLanguage,
    'ttsVoiceLocale': ttsVoiceLocale,
    'narrationFollow': narrationFollow,
    'narrationAutoAdvance': narrationAutoAdvance,
    'tinyVocaVoice': tinyVocaVoice,
    'tinyVocaSpeed': tinyVocaSpeed,
    'curlReader': curlReader,
  };

  factory ReaderSettings.fromJson(Map<String, dynamic> json) {
    T parse<T extends Enum>(String key, List<T> values, T fallback) =>
        values.firstWhere(
          (T value) => value.name == json[key],
          orElse: () => fallback,
        );

    double number(String key, double fallback) {
      final Object? value = json[key];
      return value is num ? value.toDouble() : fallback;
    }

    return ReaderSettings(
      epubLayout: parse('epubLayout', EpubLayout.values, EpubLayout.paginated),
      columns: parse('columns', PageColumns.values, PageColumns.one),
      pdfLayout: parse('pdfLayout', PdfLayout.values, PdfLayout.pages),
      twoPages: json['twoPages'] is bool ? json['twoPages'] as bool : false,
      theme: parse('theme', ReaderTheme.values, ReaderTheme.system),
      fontScale: number('fontScale', 1.0),
      ttsSpeed: number('ttsSpeed', 1.0),
      ttsVoiceId: json['ttsVoiceId'] as String?,
      ttsVoiceLanguage: json['ttsVoiceLanguage'] as String?,
      ttsVoiceLocale: json['ttsVoiceLocale'] as String?,
      narrationFollow: json['narrationFollow'] is bool
          ? json['narrationFollow'] as bool
          : true,
      narrationAutoAdvance: json['narrationAutoAdvance'] is bool
          ? json['narrationAutoAdvance'] as bool
          : true,
      tinyVocaVoice: json['tinyVocaVoice'] is int
          ? (json['tinyVocaVoice'] as int).clamp(0, 1)
          : 0,
      tinyVocaSpeed: number('tinyVocaSpeed', 1.0).clamp(0.7, 1.5),
      curlReader: json['curlReader'] is bool
          ? json['curlReader'] as bool
          : false,
    );
  }

  /// Readium colors for the chosen theme, or `null` for the system default.
  ({Color background, Color text})? get colors => switch (theme) {
    ReaderTheme.light => (
      background: const Color(0xFFFFFFFF),
      text: const Color(0xFF1A1A1A),
    ),
    ReaderTheme.sepia => (
      background: const Color(0xFFF4ECD8),
      text: const Color(0xFF4A3B2A),
    ),
    ReaderTheme.dark => (
      background: const Color(0xFF121212),
      text: const Color(0xFFECECEC),
    ),
    ReaderTheme.system => null,
  };
}

class ReaderSettingsStore extends ChangeNotifier {
  ReaderSettingsStore._(this._preferences, ReaderSettings value)
    : _value = value;

  /// In-memory store for tests and previews; nothing is persisted.
  ReaderSettingsStore.memory()
    : _preferences = null,
      _value = ReaderSettings.defaults;

  static const String _key = 'reader_settings_v1';

  static Future<ReaderSettingsStore> open() async {
    final SharedPreferences preferences = await SharedPreferences.getInstance();
    ReaderSettings value = ReaderSettings.defaults;
    final String? raw = preferences.getString(_key);
    if (raw != null) {
      try {
        value = ReaderSettings.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      } on Object {
        // A bad settings blob must never keep the app from starting.
      }
    }
    return ReaderSettingsStore._(preferences, value);
  }

  final SharedPreferences? _preferences;
  ReaderSettings _value;

  ReaderSettings get value => _value;

  Future<void> update(ReaderSettings value) async {
    if (value == _value) {
      return;
    }
    _value = value;
    await _preferences?.setString(_key, jsonEncode(value.toJson()));
    notifyListeners();
  }
}
