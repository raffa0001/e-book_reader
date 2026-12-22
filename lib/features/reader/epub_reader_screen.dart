import 'dart:async';
import 'dart:io';

// Readium defines its own EpubLayout; ours is a UI preference with the same
// name, so hide the plugin type in this file.
import 'package:flutter_readium/flutter_readium.dart' hide EpubLayout;
import 'package:material_ui/material_ui.dart';

import '../audio/tiny_voca/narration_controller.dart';
import '../audio/tiny_voca/synthesis.dart';
import '../translation/translation_cache.dart';
import '../translation/translation_sheet.dart';
import '../../data/book.dart';
import '../../data/library_repository.dart';
import 'read_aloud_sheet.dart';
import 'reader_settings.dart';
import 'reader_settings_sheet.dart';

/// EPUB reader backed by Readium's native navigator.
///
/// Layout, columns, theme and font size come from [ReaderSettingsStore]; the
/// reading position is a Readium [Locator] saved in the library index, so
/// reopening a book resumes where the reader stopped.
class EpubReaderScreen extends StatefulWidget {
  const EpubReaderScreen({
    super.key,
    required this.book,
    required this.repository,
    required this.settings,
  });

  final Book book;
  final LibraryRepository repository;
  final ReaderSettingsStore settings;

  @override
  State<EpubReaderScreen> createState() => _EpubReaderScreenState();
}

class _EpubReaderScreenState extends State<EpubReaderScreen> {
  final FlutterReadium _readium = FlutterReadium();
  final NarrationController _narration = NarrationController();

  Publication? _publication;
  Locator? _initialLocator;
  Locator? _lastLocator;
  StreamSubscription<Locator>? _locatorSubscription;
  StreamSubscription<ReadiumTimebasedState>? _ttsSubscription;
  Timer? _saveTimer;
  Object? _error;

  bool _ttsEnabled = false;
  TimebasedState _ttsState = TimebasedState.none;
  List<ReaderTTSVoice> _voices = const <ReaderTTSVoice>[];

  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_onSettingsChanged);
    _ttsSubscription = _readium.onTimebasedPlayerStateChanged.listen((
      ReadiumTimebasedState state,
    ) {
      // Readium emits repeated state events; rebuilding the reader for each
      // duplicate is wasted work while speech is running.
      if (!mounted || state.state == _ttsState) {
        return;
      }
      setState(() => _ttsState = state.state);
    });
    unawaited(_open());
  }

  Future<void> _open() async {
    setState(() {
      _error = null;
      _publication = null;
    });
    try {
      await _readium.closePublication();
      _applyPreferences();
      final Publication publication = await _readium.openPublication(
        widget.repository.fileFor(widget.book).path,
      );
      _locatorSubscription?.cancel();
      _locatorSubscription = _readium.onTextLocatorChanged.listen(_onLocator);
      if (!mounted) {
        await _readium.closePublication();
        return;
      }
      final Map<String, dynamic>? saved = widget.book.locator;
      setState(() {
        _initialLocator = saved == null ? null : Locator.fromJson(saved);
        _publication = publication;
      });
      unawaited(widget.repository.markOpened(widget.book));
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    }
  }

  EPUBPreferences _preferences(ReaderSettings settings) {
    final ({Color background, Color text})? colors = settings.colors;
    return EPUBPreferences(
      scroll: settings.epubLayout == EpubLayout.scroll,
      columnCount: settings.epubLayout == EpubLayout.scroll
          ? null
          : (settings.columns == PageColumns.two
                ? EpubColumnCount.two
                : EpubColumnCount.one),
      fontSize: settings.fontScale,
      backgroundColor: colors?.background,
      textColor: colors?.text,
      // Publisher styles override font size/colors, so only respect them when
      // the user has not chosen a theme.
      publisherStyles: colors == null ? null : false,
    );
  }

  /// Language Readium asks the engine to speak. Android selects voices from a
  /// map keyed by this language — not by the voice's own locale.
  String get _publicationLanguage {
    final List<String> languages =
        _publication?.metadata.languages ?? const <String>[];
    return languages.isEmpty ? 'en' : languages.first;
  }

  /// Android Readium selects voices from the per-language `voices` map;
  /// `voiceIdentifier` alone is not enough. Keep both for other platforms.
  TTSPreferences _ttsPreferences(ReaderSettings settings) {
    final String? identifier = settings.ttsVoiceId;
    final String? language = settings.ttsVoiceLanguage;
    return TTSPreferences(
      speed: settings.ttsSpeed,
      voiceIdentifier: identifier,
      languageOverride: settings.ttsVoiceLocale,
      voices: identifier != null && language != null
          ? <String, String>{language: identifier}
          : const <String, String>{},
    );
  }

  void _applyPreferences() {
    final ReaderSettings settings = widget.settings.value;
    final EPUBPreferences preferences = _preferences(settings);
    _readium.setDefaultPreferences(preferences);
    if (_publication != null) {
      unawaited(_readium.setEPUBPreferences(preferences));
    }
    if (_ttsEnabled) {
      unawaited(_readium.ttsSetPreferences(_ttsPreferences(settings)));
      unawaited(_readium.setNarrationSyncEnabled(settings.narrationFollow));
    }
  }

  void _onSettingsChanged() {
    _applyPreferences();
    if (mounted) {
      setState(() {});
    }
  }

  void _onLocator(Locator locator) {
    _lastLocator = locator;
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 900), _persist);
  }

  void _persist() {
    final Locator? locator = _lastLocator;
    if (locator == null) {
      return;
    }
    unawaited(
      widget.repository.saveProgress(
        widget.book,
        locator: locator.toJson(),
        progression:
            locator.locations?.totalProgression ??
            locator.locations?.progression,
      ),
    );
  }

  Future<void> _turnPage(bool forward) async {
    try {
      if (forward) {
        await _readium.goForward();
      } else {
        await _readium.goBackward();
      }
    } on Object catch (error) {
      _message('$error');
    }
  }

  Future<void> _playTts() async {
    final ReaderSettings settings = widget.settings.value;
    if (!_ttsEnabled) {
      // stop() tears down the time-based navigator, so it has to be enabled
      // again for each new playback session.
      await _readium.ttsEnable(_ttsPreferences(settings));
      if (settings.ttsVoiceId != null) {
        await _readium.ttsSetVoice(
          settings.ttsVoiceId!,
          settings.ttsVoiceLanguage,
        );
      }
      await _readium.setNarrationSyncEnabled(settings.narrationFollow);
      if (mounted) {
        setState(() => _ttsEnabled = true);
      }
    }
    await _readium.play(null);
  }

  Future<void> _resumeTts() async {
    if (!_ttsEnabled) {
      await _playTts();
      return;
    }
    await _readium.resume();
  }

  Future<void> _stopTts() async {
    await _readium.stop();
    if (mounted) {
      setState(() {
        _ttsEnabled = false;
        _ttsState = TimebasedState.none;
      });
    }
  }

  Future<List<ReaderTTSVoice>> _loadVoices() async {
    try {
      final List<ReaderTTSVoice> voices = await _readium
          .ttsGetAvailableVoices();
      final List<String> languages =
          _publication?.metadata.languages ?? const <String>[];
      final String? bookLanguage = languages.isEmpty
          ? null
          : languages.first.toLowerCase();
      voices.sort((ReaderTTSVoice a, ReaderTTSVoice b) {
        // Voices matching the book's language come first, then offline voices.
        final int aMatch =
            bookLanguage != null &&
                a.language.toLowerCase().startsWith(bookLanguage)
            ? 0
            : 1;
        final int bMatch =
            bookLanguage != null &&
                b.language.toLowerCase().startsWith(bookLanguage)
            ? 0
            : 1;
        if (aMatch != bMatch) {
          return aMatch.compareTo(bMatch);
        }
        if (a.networkRequired != b.networkRequired) {
          return a.networkRequired ? 1 : -1;
        }
        final int byLanguage = a.language.compareTo(b.language);
        return byLanguage != 0 ? byLanguage : a.name.compareTo(b.name);
      });
      // Some engine voices are catalogued under several friendly names but
      // share one native identifier; those cannot be switched independently.
      final List<ReaderTTSVoice> unique = <ReaderTTSVoice>[];
      final Set<String> seen = <String>{};
      for (final ReaderTTSVoice voice in voices) {
        if (seen.add(voice.identifier)) {
          unique.add(voice);
        }
      }
      if (mounted) {
        setState(() => _voices = unique);
      }
      return unique;
    } on Object {
      // Voice list is optional; playback still works with the default voice.
      return <ReaderTTSVoice>[];
    }
  }

  Future<void> _selectVoice(ReaderTTSVoice voice) async {
    // Register the voice under the language the publication is read in; the
    // voice's own locale is kept separately as a language override.
    final String key = _publicationLanguage;
    await widget.settings.update(
      widget.settings.value.copyWith(
        ttsVoiceId: voice.identifier,
        ttsVoiceLanguage: key,
        ttsVoiceLocale: voice.language,
      ),
    );
    // Android's TTS engine does not apply a new voice to an already-running
    // navigator. Recreate it so the choice takes effect immediately.
    if (_ttsEnabled) {
      final bool wasPlaying = _ttsState == TimebasedState.playing;
      await _stopTts();
      if (wasPlaying) {
        await _playTts();
      }
    }
  }

  Future<void> _setTtsSpeed(double speed) async {
    await widget.settings.update(
      widget.settings.value.copyWith(ttsSpeed: speed),
    );
  }

  Future<void> _setNarrationFollow(bool follow) async {
    await widget.settings.update(
      widget.settings.value.copyWith(narrationFollow: follow),
    );
  }

  /// Opens the single read-aloud sheet without starting playback: the user
  /// picks an engine and voice, then presses Play when ready.
  Future<void> _showReadAloud() async {
    final ReaderSettings settings = widget.settings.value;
    final List<String> languages =
        _publication?.metadata.languages ?? const <String>[];
    final TinyVocaVoice voice = TinyVocaVoice.values[
        settings.tinyVocaVoice.clamp(0, TinyVocaVoice.values.length - 1)];
    final String text = await _loadNarrationText();
    if (!mounted) {
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) => ReadAloudSheet(
        initialVoices: _voices,
        loadVoices: _loadVoices,
        bookLanguage: languages.isEmpty ? null : languages.first,
        voiceId: settings.ttsVoiceId,
        systemSpeed: settings.ttsSpeed,
        follow: settings.narrationFollow,
        systemEnabled: _ttsEnabled,
        systemState: _ttsState,
        stateStream: _readium.onTimebasedPlayerStateChanged,
        onPlay: _playTts,
        onPause: () => _readium.pause(),
        onResume: _resumeTts,
        onStopSystem: _stopTts,
        onPrevious: () => _readium.previous(),
        onNext: () => _readium.next(),
        onSelectVoice: _selectVoice,
        onSystemSpeedChanged: _setTtsSpeed,
        onFollowChanged: _setNarrationFollow,
        narration: _narration,
        text: text,
        tinyVoice: voice,
        tinySpeed: settings.tinyVocaSpeed,
        onTinyVoiceChanged: _setTinyVocaVoice,
        onTinySpeedChanged: _setTinyVocaSpeed,
        onError: _message,
      ),
    );
  }

  /// Text of the chapter at the current reading position. Readium's locator
  /// usually carries only a href (no text snippet), so resolve the resource to
  /// an app-owned file and strip its XHTML. Falls back to the locator snippet.
  Future<String> _loadNarrationText() async {
    final Locator? locator = _lastLocator ?? _initialLocator;
    if (locator == null) {
      return '';
    }
    try {
      final String url = await _readium.getResourceUrl(locator.href);
      final File file = File.fromUri(Uri.parse(url));
      if (await file.exists()) {
        final String html = await file.readAsString();
        final String text = _plainText(html);
        if (text.isNotEmpty) {
          return text;
        }
      }
    } on Object {
      // Fall through to whatever context the locator carries.
    }
    final LocatorText? snippet = locator.text;
    if (snippet == null) {
      return '';
    }
    return <String>[
      snippet.before ?? '',
      snippet.highlight ?? '',
      snippet.after ?? '',
    ].join(' ').trim();
  }

  static String _plainText(String html) {
    String text = html.replaceAll(
      RegExp(r'<(script|style)[^>]*>.*?</\1>', caseSensitive: false, dotAll: true),
      ' ',
    );
    text = text.replaceAll(RegExp(r'<[^>]+>'), ' ');
    text = text
        .replaceAll('&nbsp;', ' ')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&#x27;', "'");
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  Future<void> _setTinyVocaVoice(TinyVocaVoice voice) async {
    await widget.settings.update(
      widget.settings.value.copyWith(tinyVocaVoice: voice.voiceIndex),
    );
  }

  Future<void> _setTinyVocaSpeed(double speed) async {
    await widget.settings.update(
      widget.settings.value.copyWith(tinyVocaSpeed: speed),
    );
  }

  /// Opens the translation sheet prefilled with the chapter at the current
  /// position; the result is cached per book.
  Future<void> _showTranslate() async {
    final String text = await _loadNarrationText();
    final TranslationCache cache = await TranslationCache.open(widget.book.id);
    if (!mounted) {
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) => TranslationSheet(
        source: text,
        cache: cache,
        bookLanguage: _publicationLanguage,
        onMessage: _message,
      ),
    );
  }

  Future<void> _addBookmark() async {
    final Locator? locator = _lastLocator ?? _initialLocator;
    if (locator == null) {
      _message('Open the book to a page first.');
      return;
    }
    await widget.repository.addBookmark(
      widget.book,
      label: locator.title ?? 'Reading position',
      locator: locator.toJson(),
      progression: locator.locations?.totalProgression,
    );
    _message('Bookmark saved.');
  }

  void _showSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) =>
          ReaderSettingsSheet(store: widget.settings, isEpub: true),
    );
  }

  void _message(String text) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _locatorSubscription?.cancel();
    _ttsSubscription?.cancel();
    widget.settings.removeListener(_onSettingsChanged);
    _persist();
    if (_ttsEnabled) {
      unawaited(_readium.stop());
    }
    _narration.dispose();
    unawaited(_readium.closePublication());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.book.title, overflow: TextOverflow.ellipsis),
        actions: <Widget>[
          IconButton(
            tooltip: 'Read aloud',
            icon: Icon(
              _ttsState == TimebasedState.playing ||
                      _narration.state.value.status == NarrationStatus.playing
                  ? Icons.volume_up
                  : Icons.volume_up_outlined,
            ),
            onPressed: () => unawaited(_showReadAloud()),
          ),
          IconButton(
            tooltip: 'Add bookmark',
            icon: const Icon(Icons.bookmark_add_outlined),
            onPressed: () => unawaited(_addBookmark()),
          ),
          IconButton(
            tooltip: 'Translate',
            icon: const Icon(Icons.translate),
            onPressed: () => unawaited(_showTranslate()),
          ),
          IconButton(
            tooltip: 'Reading settings',
            icon: const Icon(Icons.tune_outlined),
            onPressed: _showSettings,
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Expanded(child: _buildBody()),
          _buildControls(),
        ],
      ),
    );
  }

  Widget _buildBody() {
    final Object? error = _error;
    if (error != null) {
      return _ReaderError(
        message: 'Could not open this EPUB.\n\n$error',
        onRetry: () => unawaited(_open()),
      );
    }
    final Publication? publication = _publication;
    if (publication == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return ReadiumReaderWidget(
      publication: publication,
      initialLocator: _initialLocator,
      loadingWidget: const Center(child: CircularProgressIndicator()),
    );
  }

  Widget _buildControls() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      child: SafeArea(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: <Widget>[
            IconButton(
              tooltip: 'Previous page',
              icon: const Icon(Icons.arrow_back),
              onPressed: () => unawaited(_turnPage(false)),
            ),
            IconButton(
              tooltip: 'Next page',
              icon: const Icon(Icons.arrow_forward),
              onPressed: () => unawaited(_turnPage(true)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReaderError extends StatelessWidget {
  const _ReaderError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.error_outline, size: 48),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
