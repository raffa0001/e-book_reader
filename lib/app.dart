import 'package:material_ui/material_ui.dart';

import 'data/library_repository.dart';
import 'features/dictionary/dictionary_service.dart';
import 'features/dictionary/saved_words_store.dart';
import 'features/library/library_screen.dart';
import 'features/reader/reader_settings.dart';
import 'features/settings/appearance.dart';

const Color _seed = Color(0xFF8B5E3C);

class EbooksApp extends StatefulWidget {
  EbooksApp({
    super.key,
    required this.repository,
    this.settings,
    DictionaryService? dictionaryService,
    SavedWordsStore? savedWords,
    AppearanceStore? appearance,
  }) : dictionaryService = dictionaryService ?? DictionaryService(),
       savedWords = savedWords ?? SavedWordsStore.memory(),
       appearance = appearance ?? AppearanceStore.memory();

  final LibraryRepository repository;
  final ReaderSettingsStore? settings;
  final DictionaryService dictionaryService;
  final SavedWordsStore savedWords;
  final AppearanceStore appearance;

  @override
  State<EbooksApp> createState() => _EbooksAppState();
}

class _EbooksAppState extends State<EbooksApp> {
  @override
  void initState() {
    super.initState();
    widget.appearance.addListener(_onAppearanceChanged);
  }

  @override
  void dispose() {
    widget.appearance.removeListener(_onAppearanceChanged);
    super.dispose();
  }

  void _onAppearanceChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    // Above MaterialApp, so pushed reader routes can reach it.
    return AppearanceScope(
      store: widget.appearance,
      child: _app(),
    );
  }

  Widget _app() {
    return MaterialApp(
      title: 'E-Books',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: switch (widget.appearance.value.mode) {
        AppearanceMode.system => ThemeMode.system,
        AppearanceMode.light => ThemeMode.light,
        AppearanceMode.dark => ThemeMode.dark,
      },
      home: LibraryScreen(
        repository: widget.repository,
        settings: widget.settings ?? ReaderSettingsStore.memory(),
        dictionaryService: widget.dictionaryService,
        savedWords: widget.savedWords,
        appearance: widget.appearance,
      ),
    );
  }

  ThemeData _theme(Brightness brightness) {
    return ThemeData(
      colorSchemeSeed: _seed,
      brightness: brightness,
      useMaterial3: true,
    );
  }
}

/// Shown when the library cannot even be opened (e.g. storage unavailable).
class StartupFailureApp extends StatelessWidget {
  const StartupFailureApp({
    super.key,
    required this.error,
    required this.stackTrace,
  });

  final Object error;
  final StackTrace stackTrace;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'E-Books',
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                const Icon(Icons.error_outline, size: 48),
                const SizedBox(height: 12),
                Text(
                  'The library could not be opened.',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 12),
                SelectableText('$error\n\n$stackTrace'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
