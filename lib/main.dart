import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/library_repository.dart';
import 'features/dictionary/dictionary_service.dart';
import 'features/dictionary/saved_words_store.dart';
import 'features/reader/reader_settings.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    final LibraryRepository repository = await LibraryRepository.open();
    await repository.load();
    final ReaderSettingsStore settings = await ReaderSettingsStore.open();
    final SavedWordsStore savedWords = await SavedWordsStore.create();
    runApp(EbooksApp(
      repository: repository,
      settings: settings,
      savedWords: savedWords,
      dictionaryService: DictionaryService(),
    ));
  } on Object catch (error, stackTrace) {
    runApp(StartupFailureApp(error: error, stackTrace: stackTrace));
  }
}
