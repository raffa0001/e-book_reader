import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/book.dart';
import '../../data/library_repository.dart';
import '../dictionary/dictionary_screen.dart';
import '../dictionary/dictionary_service.dart';
import '../dictionary/saved_words_store.dart';
import 'bookmarks_sheet.dart';
import '../reader/reader_route.dart';
import '../reader/page_colors_editor.dart';
import '../reader/reader_settings.dart';
import '../settings/appearance.dart';
import 'book_tile.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({
    super.key,
    required this.repository,
    required this.settings,
    required this.dictionaryService,
    required this.savedWords,
    this.appearance,
  });

  final LibraryRepository repository;
  final ReaderSettingsStore settings;
  final DictionaryService dictionaryService;
  final SavedWordsStore savedWords;

  /// App-wide brightness preference; null falls back to an in-memory store
  /// (previews and tests).
  final AppearanceStore? appearance;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  bool _importing = false;
  int _completed = 0;
  int _total = 0;

  late final AppearanceStore _appearance =
      widget.appearance ?? AppearanceStore.memory();

  @override
  void initState() {
    super.initState();
    _appearance.addListener(_onAppearanceChanged);
    widget.repository.addListener(_onRepositoryChanged);
  }

  void _onRepositoryChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onAppearanceChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _appearance.removeListener(_onAppearanceChanged);
    widget.repository.removeListener(_onRepositoryChanged);
    _search.dispose();
    super.dispose();
  }

  Future<void> _showPageColors() {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (BuildContext context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: PageColorsEditor(store: widget.settings),
        ),
      ),
    );
  }

  /// Bottom sheet with the three brightness options.
  ///
  /// A popup menu proved unreliable on device (invisible options); every
  /// other setting in the app is a sheet, so appearance joins them.
  Future<void> _showAppearanceSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.contrast_outlined),
                  const SizedBox(width: 8),
                  Text(
                    'Appearance',
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                  ),
                ],
              ),
            ),
            for (final AppearanceMode mode in AppearanceMode.values)
              ListTile(
                leading: Icon(switch (mode) {
                  AppearanceMode.system => Icons.brightness_auto_outlined,
                  AppearanceMode.light => Icons.light_mode_outlined,
                  AppearanceMode.dark => Icons.dark_mode_outlined,
                }),
                title: Text(switch (mode) {
                  AppearanceMode.system => 'Follow system',
                  AppearanceMode.light => 'Light',
                  AppearanceMode.dark => 'Dark',
                }),
                trailing: _appearance.value.mode == mode
                    ? const Icon(Icons.check)
                    : null,
                onTap: () async {
                  await _appearance.update(AppearanceSettings(mode: mode));
                  if (sheetContext.mounted) {
                    Navigator.of(sheetContext).pop();
                  }
                },
              ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: const Text('Page colors'),
              subtitle: const Text('Paper and text in light and dark mode'),
              onTap: () {
                Navigator.of(sheetContext).pop();
                unawaited(_showPageColors());
              },
            ),
          ],
        ),
      ),
    );
  }

  List<Book> _visibleBooks() {
    final List<Book> books = List<Book>.of(widget.repository.books)
      ..sort((Book a, Book b) {
        final DateTime aDate = a.lastOpenedAt ?? a.addedAt;
        final DateTime bDate = b.lastOpenedAt ?? b.addedAt;
        return bDate.compareTo(aDate);
      });
    final String query = _query.trim().toLowerCase();
    if (query.isEmpty) {
      return books;
    }
    return books
        .where(
          (Book book) =>
              book.title.toLowerCase().contains(query) ||
              (book.author?.toLowerCase().contains(query) ?? false),
        )
        .toList();
  }

  Future<void> _import() async {
    if (_importing) {
      return;
    }
    final List<PlatformFile> picked;
    try {
      picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const <String>['epub', 'pdf'],
        dialogTitle: 'Add books to your library',
      );
    } on Object catch (error) {
      _message('Could not open the file picker: $error');
      return;
    }
    if (picked.isEmpty || !mounted) {
      return;
    }

    setState(() {
      _importing = true;
      _completed = 0;
      _total = picked.length;
    });
    try {
      final ImportSummary summary = await widget.repository.importSources(
        picked
            .map(
              (PlatformFile file) =>
                  ImportSource(name: file.name, readBytes: file.readAsBytes),
            )
            .toList(),
        onProgress: (int completed, int total) {
          if (!mounted) {
            return;
          }
          setState(() {
            _completed = completed;
            _total = total;
          });
        },
      );
      if (!mounted) {
        return;
      }
      final List<String> parts = <String>[
        if (summary.imported > 0) '${summary.imported} added',
        if (summary.duplicates > 0) '${summary.duplicates} already here',
        if (summary.failed > 0) '${summary.failed} failed',
      ];
      _message(parts.isEmpty ? 'Nothing imported' : parts.join(' · '));
    } finally {
      if (mounted) {
        setState(() => _importing = false);
      }
    }
  }

  void _open(Book book) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (BuildContext context) => ReaderRoute(
          book: book,
          repository: widget.repository,
          settings: widget.settings,
          dictionaryService: widget.dictionaryService,
        ),
      ),
    );
  }

  /// Two independent confirmations before [book] leaves the library; with
  /// [files], the stored copy and cover go too.
  Future<void> _confirmRemove(Book book, {bool files = false}) async {
    final String action = files ? 'Delete' : 'Remove';
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(files ? 'Delete stored files?' : 'Remove book?'),
        content: Text(
          files
              ? 'The stored copy and cover of "${book.title}" will be '
                    'deleted from app storage. Your original file is not '
                    'touched.'
              : '"${book.title}" will be removed from the library. '
                    'No files are deleted.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    if (!mounted) {
      return;
    }
    final bool? confirmedAgain = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text(files ? 'Delete for sure?' : 'Remove for sure?'),
        content: Text(
          files
              ? 'The stored copy will not come back unless you import the '
                    'original file again.'
              : 'The stored copy stays in app storage, so importing the '
                    'file again brings the book back.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (confirmedAgain != true) {
      return;
    }
    await widget.repository.delete(book, files: files);
    _message(
      files ? 'Book and stored files deleted.' : 'Removed from the library.',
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
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Library'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Appearance',
            icon: const Icon(Icons.contrast_outlined),
            onPressed: () => unawaited(_showAppearanceSheet()),
          ),
          IconButton(
            tooltip: 'Bookmarks',
            icon: const Icon(Icons.bookmarks_outlined),
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (BuildContext context) => BookmarksSheet(
                repository: widget.repository,
                settings: widget.settings,
                dictionaryService: widget.dictionaryService,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Dictionary',
            icon: const Icon(Icons.menu_book_outlined),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (BuildContext context) => DictionaryScreen(
                  service: widget.dictionaryService,
                  saved: widget.savedWords,
                ),
              ),
            ),
          ),
        ],
        bottom: _importing
            ? PreferredSize(
                preferredSize: const Size.fromHeight(4),
                child: LinearProgressIndicator(
                  value: _total == 0 ? null : _completed / _total,
                ),
              )
            : null,
      ),
      body: Column(
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              controller: _search,
              onChanged: (String value) => setState(() => _query = value),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search title or author',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                      ),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: widget.repository,
              builder: (BuildContext context, Widget? child) {
                if (widget.repository.isEmpty) {
                  return _EmptyLibrary(onImport: _import);
                }
                final List<Book> books = _visibleBooks();
                if (books.isEmpty) {
                  return const Center(child: Text('No matches'));
                }
                return GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 220,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    childAspectRatio: 0.62,
                  ),
                  itemCount: books.length,
                  itemBuilder: (BuildContext context, int index) {
                    final Book book = books[index];
                    return BookTile(
                      book: book,
                      cover: widget.repository.coverFor(book),
                      onTap: () => _open(book),
                      onRemove: () => _confirmRemove(book),
                      onDeleteFiles: () => _confirmRemove(book, files: true),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _importing ? null : _import,
        icon: const Icon(Icons.add),
        label: const Text('Import'),
      ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.onImport});

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.auto_stories_outlined,
              size: 72,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text('No books yet', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text(
              'Import an EPUB or PDF to start your library. '
              'Books are copied into the app so they stay available offline.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: onImport,
              icon: const Icon(Icons.add),
              label: const Text('Import books'),
            ),
          ],
        ),
      ),
    );
  }
}
