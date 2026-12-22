import 'package:material_ui/material_ui.dart';

import '../../data/book.dart';
import '../../data/library_repository.dart';
import '../dictionary/dictionary_service.dart';
import 'curl/curl_reader_screen.dart';
import 'epub_reader_screen.dart';
import 'pdf_reader_screen.dart';
import 'reader_settings.dart';

/// Picks the right reading engine for a book.
///
/// EPUB goes through Readium; PDFs use pdfx's pdfium renderer.
class ReaderRoute extends StatelessWidget {
  const ReaderRoute({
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
  Widget build(BuildContext context) {
    switch (book.format) {
      case BookFormat.epub:
        if (settings.value.curlReader) {
          return CurlReaderScreen(
            book: book,
            repository: repository,
            settings: settings,
          );
        }
        return EpubReaderScreen(
          book: book,
          repository: repository,
          settings: settings,
          dictionaryService: dictionaryService,
        );
      case BookFormat.pdf:
        return PdfReaderScreen(
          book: book,
          repository: repository,
          settings: settings,
        );
    }
  }
}
