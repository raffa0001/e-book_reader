import 'dart:io';
import 'dart:typed_data';

import 'package:ebooks/data/book.dart';
import 'package:ebooks/data/library_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'support/fake_extractor.dart';

ImportSource _epubSource(Uint8List bytes) {
  return ImportSource(
    name: 'reading_room.epub',
    readBytes: () async => bytes,
  );
}

void main() {
  late Directory temporary;
  late LibraryRepository repository;

  setUp(() async {
    temporary = await Directory.systemTemp.createTemp('ebooks_library_test');
    repository = LibraryRepository.at(
      Directory(p.join(temporary.path, 'library')),
      extractor: const FakeMetadataExtractor(),
    );
    await repository.load();
  });

  tearDown(() async {
    await temporary.delete(recursive: true);
  });

  test('imports a book, copies it and extracts metadata', () async {
    final Uint8List bytes = Uint8List.fromList(<int>[1, 2, 3, 4]);

    final ImportSummary summary =
        await repository.importSources(<ImportSource>[_epubSource(bytes)]);

    expect(summary.imported, 1);
    expect(summary.duplicates, 0);
    expect(summary.failed, 0);

    final Book book = repository.books.single;
    expect(book.title, 'Extracted: reading_room');
    expect(book.author, 'A. Author');
    expect(book.format, BookFormat.epub);
    expect(book.sizeBytes, bytes.length);
    expect(await repository.fileFor(book).exists(), isTrue);
  });

  test('importing the same bytes twice does not duplicate', () async {
    final Uint8List bytes = Uint8List.fromList(<int>[9, 9, 9]);

    await repository.importSources(<ImportSource>[_epubSource(bytes)]);
    final ImportSummary second =
        await repository.importSources(<ImportSource>[_epubSource(bytes)]);

    expect(second.imported, 0);
    expect(second.duplicates, 1);
    expect(repository.books, hasLength(1));
  });

  test('rejects unsupported extensions', () async {
    final ImportSummary summary = await repository.importSources(<ImportSource>[
      ImportSource(
        name: 'notes.txt',
        readBytes: () async => Uint8List.fromList(<int>[1]),
      ),
    ]);

    expect(summary.failed, 1);
    expect(summary.imported, 0);
    expect(repository.books, isEmpty);
  });

  test('persists reading progress across a reopen', () async {
    await repository.importSources(
      <ImportSource>[_epubSource(Uint8List.fromList(<int>[5, 5, 5]))],
    );
    final Book book = repository.books.single;

    await repository.saveProgress(
      book,
      locator: <String, dynamic>{'href': 'ch1.xhtml', 'type': 'application/xhtml+xml'},
      progression: 0.42,
    );

    final LibraryRepository reopened = LibraryRepository.at(
      Directory(p.join(temporary.path, 'library')),
      extractor: const FakeMetadataExtractor(),
    );
    await reopened.load();

    expect(reopened.books.single.progression, 0.42);
    expect(reopened.books.single.locator?['href'], 'ch1.xhtml');
  });

  test('bookmarks survive a reopen and can be removed', () async {
    await repository.importSources(
      <ImportSource>[_epubSource(Uint8List.fromList(<int>[6, 6, 6]))],
    );
    final Book book = repository.books.single;

    await repository.addBookmark(
      book,
      label: 'Chapter 2',
      locator: <String, dynamic>{'href': 'ch2.xhtml', 'type': 'application/xhtml+xml'},
      progression: 0.6,
    );
    expect(repository.books.single.bookmarks, hasLength(1));

    final LibraryRepository reopened = LibraryRepository.at(
      Directory(p.join(temporary.path, 'library')),
      extractor: const FakeMetadataExtractor(),
    );
    await reopened.load();
    final Bookmark saved = reopened.books.single.bookmarks.single;
    expect(saved.label, 'Chapter 2');
    expect(saved.locator?['href'], 'ch2.xhtml');

    await reopened.removeBookmark(reopened.books.single, saved.id);
    expect(reopened.books.single.bookmarks, isEmpty);
  });

  test('deleting removes the index entry but keeps the stored copy', () async {
    await repository.importSources(
      <ImportSource>[_epubSource(Uint8List.fromList(<int>[7, 7, 7]))],
    );
    final Book book = repository.books.single;
    final File copy = repository.fileFor(book);
    expect(copy.existsSync(), isTrue);

    await repository.delete(book);

    expect(repository.books, isEmpty);
    expect(copy.existsSync(), isTrue, reason: 'remove must not delete files');
    final LibraryRepository reopened = LibraryRepository.at(
      Directory(p.join(temporary.path, 'library')),
      extractor: const FakeMetadataExtractor(),
    );
    await reopened.load();
    expect(reopened.books, isEmpty);
  });

  test('delete with files removes the stored copy and cover', () async {
    await repository.importSources(
      <ImportSource>[_epubSource(Uint8List.fromList(<int>[9, 9, 9]))],
    );
    final Book book = repository.books.single;
    final File copy = repository.fileFor(book);
    expect(copy.existsSync(), isTrue);

    await repository.delete(book, files: true);

    expect(repository.books, isEmpty);
    expect(copy.existsSync(), isFalse);
  });

  test('a corrupt index is quarantined instead of crashing', () async {
    final File index = File(p.join(temporary.path, 'library', 'index.json'));
    await index.parent.create(recursive: true);
    await index.writeAsString('{not json');

    final LibraryRepository reopened = LibraryRepository.at(
      Directory(p.join(temporary.path, 'library')),
      extractor: const FakeMetadataExtractor(),
    );
    await reopened.load();

    expect(reopened.books, isEmpty);
    final bool quarantined = index.parent
        .listSync()
        .whereType<File>()
        .any((File file) => file.path.contains('index.json.corrupt-'));
    expect(quarantined, isTrue);
  });
}
