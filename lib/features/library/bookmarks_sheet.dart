import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/book.dart';
import '../../data/library_repository.dart';
import '../dictionary/dictionary_service.dart';
import '../reader/reader_route.dart';
import '../reader/reader_settings.dart';

/// All saved positions, across books. Tapping one reopens the reader at that
/// exact locator/page; deleting only removes the bookmark, never the book.
class BookmarksSheet extends StatelessWidget {
  const BookmarksSheet({
    super.key,
    required this.repository,
    required this.settings,
    required this.dictionaryService,
  });

  final LibraryRepository repository;
  final ReaderSettingsStore settings;
  final DictionaryService dictionaryService;

  @override
  Widget build(BuildContext context) {
    final List<({Book book, Bookmark bookmark})> all = <({Book book, Bookmark bookmark})>[
      for (final Book book in repository.books)
        for (final Bookmark bookmark in book.bookmarks)
          (book: book, bookmark: bookmark),
    ];
    final ThemeData theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text('Bookmarks', style: theme.textTheme.titleLarge),
            const SizedBox(height: 10),
            if (all.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No bookmarks yet. Tap the bookmark button while reading.',
                  style: theme.textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: all.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (BuildContext context, int index) {
                    final ({Book book, Bookmark bookmark}) item = all[index];
                    return ListTile(
                      leading: const Icon(Icons.bookmark),
                      title: Text(item.bookmark.label,
                          overflow: TextOverflow.ellipsis),
                      subtitle: Text(item.book.title,
                          overflow: TextOverflow.ellipsis),
                      trailing: IconButton(
                        tooltip: 'Delete bookmark',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => unawaited(repository.removeBookmark(
                          item.book,
                          item.bookmark.id,
                        )),
                      ),
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (BuildContext context) => ReaderRoute(
                              book: item.book.copyWith(
                                locator: item.bookmark.locator,
                                page: item.bookmark.page,
                                progression: item.bookmark.progression,
                              ),
                              repository: repository,
                              settings: settings,
                              dictionaryService: dictionaryService,
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
