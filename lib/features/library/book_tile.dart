import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../data/book.dart';

class BookTile extends StatelessWidget {
  const BookTile({
    super.key,
    required this.book,
    required this.onTap,
    required this.onRemove,
    required this.onDeleteFiles,
    this.cover,
  });

  final Book book;
  final File? cover;
  final VoidCallback onTap;

  /// Removes the entry from the library; stored files stay.
  final VoidCallback onRemove;

  /// Removes the entry and deletes the stored copy and cover.
  final VoidCallback onDeleteFiles;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final double? progress = book.progression;
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(
              child: Stack(
                children: <Widget>[
                  Positioned.fill(
                    child: cover == null
                        ? _CoverPlaceholder(book: book)
                        : Image.file(
                            cover!,
                            fit: BoxFit.cover,
                            errorBuilder: (
                              BuildContext context,
                              Object error,
                              StackTrace? stackTrace,
                            ) =>
                                _CoverPlaceholder(book: book),
                          ),
                  ),
                  Positioned(
                    top: 2,
                    right: 2,
                    child: PopupMenuButton<String>(
                      tooltip: 'Book actions',
                      icon: Icon(
                        Icons.more_vert,
                        size: 20,
                        color: theme.colorScheme.onSurface,
                      ),
                      color: theme.colorScheme.surface,
                      onSelected: (String value) {
                        if (value == 'remove') {
                          onRemove();
                        } else if (value == 'delete') {
                          onDeleteFiles();
                        }
                      },
                      itemBuilder: (BuildContext context) =>
                          const <PopupMenuEntry<String>>[
                        PopupMenuItem<String>(
                          value: 'remove',
                          child: Text('Remove from library'),
                        ),
                        PopupMenuItem<String>(
                          value: 'delete',
                          child: Text('Delete stored files'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    book.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  if (book.author != null) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      book.author!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            SizedBox(
              height: 3,
              child: progress != null && progress > 0
                  ? LinearProgressIndicator(value: progress.clamp(0.0, 1.0))
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      ),
    );
  }
}

class _CoverPlaceholder extends StatelessWidget {
  const _CoverPlaceholder({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final int seed = book.id.hashCode.abs();
    final Color base = Color.lerp(
      colors.primaryContainer,
      colors.tertiaryContainer,
      (seed % 100) / 100,
    )!;
    return Container(
      color: base,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(
            book.format == BookFormat.pdf
                ? Icons.picture_as_pdf_outlined
                : Icons.menu_book_outlined,
            size: 40,
            color: colors.onPrimaryContainer,
          ),
          const SizedBox(height: 8),
          Text(
            book.format.label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colors.onPrimaryContainer,
                  letterSpacing: 1.2,
                ),
          ),
        ],
      ),
    );
  }
}
