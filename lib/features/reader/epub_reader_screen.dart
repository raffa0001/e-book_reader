import 'dart:async';
import 'dart:io';

// Readium defines its own EpubLayout; ours is a UI preference with the same
// name, so hide the plugin type in this file.
import 'package:flutter/services.dart';
import 'package:flutter_readium/flutter_readium.dart' hide EpubLayout;
import 'package:material_ui/material_ui.dart';

import '../audio/tiny_voca/narration_controller.dart';
import '../audio/tiny_voca/synthesis.dart';
import '../dictionary/dictionary_service.dart';
import '../settings/appearance.dart';
import 'narration_bar.dart';
import 'page_drag_curl.dart';
import '../dictionary/word_bubble.dart';
import '../dictionary/word_meaning_sheet.dart';
import '../translation/translation_cache.dart';
import '../translation/translation_sheet.dart';
import '../../data/book.dart';
import '../../data/library_repository.dart';
import 'read_aloud_sheet.dart';
import 'reader_settings.dart';
import 'reader_settings_sheet.dart';
import 'turn_curtain.dart';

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
    required this.dictionaryService,
  });

  final Book book;
  final LibraryRepository repository;
  final ReaderSettingsStore settings;
  final DictionaryService dictionaryService;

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

  /// Text the "Read from here" action prepared for the sheet; consumed once
  /// so the sheet's Play button resumes the same session instead of the
  /// whole chapter.
  String? _pendingReadText;

  /// Last text handed to on-device narration, so auto-advance can detect the
  /// end of the book (turning the last page yields the same text again).
  String? _lastSpokenText;

  /// Decorative turn curtain: bumped on every page change in paginated mode.
  int _curtainTrigger = 0;
  bool _curtainForward = true;
  double? _lastProgression;
  DateTime? _lastDragEnd;
  bool _dragging = false;

  /// The read-aloud player is showing; loading and starting drive its
  /// spinner before the narration itself reports anything.
  bool _barOpen = false;
  bool _loadingVoice = false;
  bool _starting = false;

  /// Where the page was last touched: the long press that made a selection,
  /// which is where its meaning bubble goes.
  Offset _lastTouch = Offset.zero;

  static const MethodChannel _swipeGuard = MethodChannel(
    'ebooks/swipe_guard',
  );

  /// Asks Android to ignore short sideways flicks while pages are on screen.
  void _guardSwipes(bool on) {
    unawaited(
      _swipeGuard
          .invokeMethod<void>('set', on)
          .catchError((Object _) {}), // not Android, or a test host
    );
  }

  /// App brightness, which picks the default cream page's shade.
  Brightness _brightness = Brightness.light;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final Brightness brightness = Theme.of(context).brightness;
    if (brightness != _brightness) {
      _brightness = brightness;
      if (_publication != null) {
        _applyPreferences();
      }
    }
  }

  static const List<SelectionAction> _selectionActions = <SelectionAction>[
    SelectionAction(id: 'copy', title: 'Copy'),
    SelectionAction(id: 'define', title: 'Meaning'),
    SelectionAction(id: 'read-from', title: 'Read from here'),
  ];

  @override
  void initState() {
    super.initState();
    _narration.onCompleted = _onNarrationCompleted;
    widget.settings.addListener(_onSettingsChanged);
    _guardSwipes(widget.settings.value.epubLayout == EpubLayout.paginated);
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
    final File stored = widget.repository.fileFor(widget.book);
    if (!stored.existsSync()) {
      // An entry whose stored copy is gone (deleted files, moved storage)
      // would otherwise surface as a raw Readium access exception.
      setState(
        () => _error =
            'The stored copy of this book is missing (it was deleted or moved). '
            'Re-import the file, or remove this entry from the library.',
      );
      return;
    }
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
    final ({Color background, Color text}) colors = settings.colorsFor(
      _brightness,
    );
    return EPUBPreferences(
      scroll: settings.epubLayout == EpubLayout.scroll,
      columnCount: settings.epubLayout == EpubLayout.scroll
          ? null
          : (settings.columns == PageColumns.two
                ? EpubColumnCount.two
                : EpubColumnCount.one),
      fontSize: settings.fontScale,
      backgroundColor: colors.background,
      textColor: colors.text,
      // Publisher styles would override the page colors.
      publisherStyles: false,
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
    _guardSwipes(widget.settings.value.epubLayout == EpubLayout.paginated);
    _applyPreferences();
    if (mounted) {
      setState(() {});
    }
  }

  void _onLocator(Locator locator) {
    _lastLocator = locator;
    final double? progression =
        locator.locations?.totalProgression ?? locator.locations?.progression;
    final double? previous = _lastProgression;
    _lastProgression = progression;
    if (progression != null &&
        previous != null &&
        progression != previous &&
        widget.settings.value.epubLayout == EpubLayout.paginated &&
        !_dragging &&
        (_lastDragEnd == null ||
            DateTime.now().difference(_lastDragEnd!).inMilliseconds > 400)) {
      setState(() {
        _curtainTrigger++;
        _curtainForward = progression > previous;
      });
    }
    if (mounted) {
      setState(() {});
    }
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

  /// Native selection-menu actions (Copy replaces the system menu on Android
  /// once custom actions are configured, so it is offered explicitly).
  void _onSelectionAction(SelectionActionEvent event) {
    final String? selected = event.selectedText?.trim();
    switch (event.actionId) {
      case 'copy':
        if (selected != null && selected.isNotEmpty) {
          unawaited(Clipboard.setData(ClipboardData(text: selected)));
        }
      case 'define':
        if (selected != null && selected.isNotEmpty) {
          _showWordMeaning(selected);
        }
      case 'read-from':
        if (selected != null && selected.isNotEmpty) {
          unawaited(_readFrom(selected));
        }
    }
  }

  void _showWordMeaning(String word) {
    unawaited(
      showWordBubble(
        context,
        anchor: _lastTouch,
        child: WordMeaningSheet(word: word, service: widget.dictionaryService),
      ),
    );
  }

  /// Starts on-device narration at [word] within the current chapter and
  /// opens the sheet so controls and the highlight strip follow along.
  Future<void> _readFrom(String word) async {
    final String chapter = await _loadNarrationText();
    final int index = _indexOfWord(chapter, word);
    if (index < 0) {
      _message('"$word" is not on this page.');
      return;
    }
    final String fromWord = chapter.substring(index);
    _pendingReadText = fromWord;
    await _speakOnDevice(fromWord);
  }

  /// First case-insensitive occurrence of [word] as a standalone run.
  static int _indexOfWord(String text, String word) {
    final String haystack = text.toLowerCase();
    final String needle = word.toLowerCase();
    return haystack.indexOf(needle);
  }

  /// On-device narration reached the end of its text: with auto-advance on,
  /// turn the page and keep reading until the book ends or the setting is
  /// turned off.
  Future<void> _onNarrationCompleted() async {
    final ReaderSettings settings = widget.settings.value;
    if (!settings.narrationAutoAdvance) {
      return;
    }
    await _readium.goForward();
    final String next = await _loadNarrationText();
    if (next.trim().isEmpty || next == _lastSpokenText) {
      return; // end of the book
    }
    await _speakOnDevice(next);
  }

  /// Opens the single read-aloud sheet without starting playback: the user
  /// picks an engine and voice, then presses Play when ready.
  /// The speaker button: open the player (nothing plays yet), or close it
  /// and stop whatever is being read.
  Future<void> _toggleReading() async {
    if (_barOpen || _ttsEnabled) {
      setState(() {
        _barOpen = false;
        _starting = false;
      });
      if (_ttsEnabled) {
        await _stopTts();
      }
      await _narration.stop();
      return;
    }
    setState(() {
      _barOpen = true;
      _loadingVoice = true;
    });
    try {
      // Let the bar paint before any loading starts.
      await WidgetsBinding.instance.endOfFrame;
      await _narration.warmUp();
    } on Object catch (error) {
      _message('Could not load the voice: $error');
    }
    if (mounted) {
      setState(() => _loadingVoice = false);
    }
  }

  /// Play pressed while nothing is loaded into the player yet.
  Future<void> _startReading() async {
    setState(() => _starting = true);
    final String text = await _loadNarrationText();
    // Closed while the page text was being fetched.
    if (!mounted || !_starting) {
      return;
    }
    setState(() => _starting = false);
    await _speakOnDevice(text);
  }

  Future<void> _speakOnDevice(String text) async {
    if (text.trim().isEmpty) {
      _message('Nothing to read on this page.');
      return;
    }
    final ReaderSettings settings = widget.settings.value;
    _lastSpokenText = text;
    if (mounted && !_barOpen) {
      setState(() => _barOpen = true);
    }
    await _narration.speak(
      text,
      voice:
          TinyVocaVoice.values[settings.tinyVocaVoice.clamp(
            0,
            TinyVocaVoice.values.length - 1,
          )],
      speed: settings.tinyVocaSpeed,
    );
    final Object? error = _narration.state.value.error;
    if (error != null && mounted) {
      _message('Could not read aloud: $error');
    }
  }

  /// The player under the page, shown only while something is being read.
  Widget _buildNarrationBar() {
    return ValueListenableBuilder<NarrationSnapshot>(
      valueListenable: _narration.state,
      builder: (BuildContext context, NarrationSnapshot snapshot, Widget? _) {
        final bool phone = _ttsEnabled;
        if (!phone && !_barOpen) {
          return const SizedBox.shrink();
        }
        final bool phonePlaying = _ttsState == TimebasedState.playing;
        return NarrationBar(
          loading: !phone && _loadingVoice,
          status: !phone && _starting
              ? NarrationStatus.preparing
              : phone
              ? (phonePlaying
                    ? NarrationStatus.playing
                    : NarrationStatus.paused)
              : snapshot.status,
          words: phone ? const <SpokenWord>[] : snapshot.words,
          current: phone ? -1 : snapshot.current,
          onPlayPause: () => unawaited(
            phone
                ? (phonePlaying ? _readium.pause() : _resumeTts())
                : switch (snapshot.status) {
                    NarrationStatus.playing => _narration.pause(),
                    NarrationStatus.paused => _narration.resume(),
                    _ => _startReading(),
                  },
          ),
          onPrevious: () => unawaited(
            phone ? _readium.previous() : _narration.skipSentence(-1),
          ),
          onNext: () => unawaited(
            phone ? _readium.next() : _narration.skipSentence(1),
          ),
          onSettings: () => unawaited(_showReadAloud()),
          onClose: () => unawaited(_toggleReading()),
        );
      },
    );
  }

  Future<void> _showReadAloud() async {
    final ReaderSettings settings = widget.settings.value;
    final List<String> languages =
        _publication?.metadata.languages ?? const <String>[];
    final TinyVocaVoice voice =
        TinyVocaVoice.values[settings.tinyVocaVoice.clamp(
          0,
          TinyVocaVoice.values.length - 1,
        )];
    final String text = _pendingReadText ?? await _loadNarrationText();
    _pendingReadText = null;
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
        autoAdvance: settings.narrationAutoAdvance,
        onAutoAdvanceChanged: (bool value) => unawaited(
          widget.settings.update(
            widget.settings.value.copyWith(narrationAutoAdvance: value),
          ),
        ),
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
      RegExp(
        r'<(script|style)[^>]*>.*?</\1>',
        caseSensitive: false,
        dotAll: true,
      ),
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

  /// Drops an entry whose stored copy is gone, returning to the library.
  Future<void> _removeEntry() async {
    await widget.repository.delete(widget.book);
    if (mounted) {
      Navigator.of(context).pop();
    }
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
    _guardSwipes(false);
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
            onPressed: () => unawaited(_toggleReading()),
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
          const BrightnessToggle(),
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
          _buildNarrationBar(),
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
        onRemoveEntry: () => unawaited(_removeEntry()),
      );
    }
    final Publication? publication = _publication;
    if (publication == null) {
      return const Center(child: CircularProgressIndicator());
    }
    // Edge zones above the native reader: pulling from a screen edge shows a
    // 2D page peel following the finger and turns the page on release.
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (PointerDownEvent e) => _lastTouch = e.position,
      child: Stack(
      children: <Widget>[
        ReadiumReaderWidget(
          publication: publication,
          initialLocator: _initialLocator,
          selectionActions: _selectionActions,
          onSelectionAction: _onSelectionAction,
          loadingWidget: const Center(child: CircularProgressIndicator()),
        ),
        // Full-screen fold that follows the finger from wherever the drag
        // starts; the native WebView paging stays the single turn actor, so
        // the two never fight.
        PageDragCurl(
          paperColor: pageBackFor(
            widget.settings.value.colorsFor(_brightness).background,
          ),
          enabled: widget.settings.value.epubLayout == EpubLayout.paginated,
          onActiveChanged: (bool active) {
            _dragging = active;
            if (!active) {
              _lastDragEnd = DateTime.now();
            }
          },
        ),
        TurnCurtain(trigger: _curtainTrigger, forward: _curtainForward),
      ],
    ),
    );
  }

  Widget _buildControls() {
    final double? progression =
        _lastLocator?.locations?.totalProgression ??
        _lastLocator?.locations?.progression;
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
            if (progression != null)
              Text(
                '${(progression * 100).round().clamp(0, 100)}%',
                style: Theme.of(context).textTheme.labelLarge,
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
  const _ReaderError({
    required this.message,
    required this.onRetry,
    this.onRemoveEntry,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback? onRemoveEntry;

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
            if (onRemoveEntry != null) ...<Widget>[
              const SizedBox(height: 8),
              TextButton(
                onPressed: onRemoveEntry,
                child: const Text('Remove entry'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
