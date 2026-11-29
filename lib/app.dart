import 'package:material_ui/material_ui.dart';

import 'data/library_repository.dart';
import 'features/dictionary/dictionary_service.dart';
import 'features/dictionary/saved_words_store.dart';
import 'features/library/library_screen.dart';
import 'features/reader/reader_settings.dart';

const Color _seed = Color(0xFF8B5E3C);

class EbooksApp extends StatelessWidget {
  EbooksApp({
    super.key,
    required this.repository,
    this.settings,
    DictionaryService? dictionaryService,
    SavedWordsStore? savedWords,
  })  : dictionaryService = dictionaryService ?? DictionaryService(),
        savedWords = savedWords ?? SavedWordsStore.memory();

  final LibraryRepository repository;
  final ReaderSettingsStore? settings;
  final DictionaryService dictionaryService;
  final SavedWordsStore savedWords;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'E-Books',
      debugShowCheckedModeBanner: false,
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      home: LibraryScreen(
        repository: repository,
        settings: settings ?? ReaderSettingsStore.memory(),
        dictionaryService: dictionaryService,
        savedWords: savedWords,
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
