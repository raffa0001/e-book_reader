import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'book.dart';
import 'library_store.dart';
import 'metadata.dart';

/// A file selected for import, decoupled from file_picker so the repository
/// can be tested without a platform channel.
class ImportSource {
  const ImportSource({required this.name, required this.readBytes});

  final String name;
  final Future<Uint8List> Function() readBytes;
}

class ImportSummary {
  const ImportSummary({
    required this.imported,
    required this.duplicates,
    required this.failed,
    this.errors = const <String>[],
  });

  final int imported;
  final int duplicates;
  final int failed;
  final List<String> errors;
}

/// Owns the on-device library.
///
/// Layout under the app documents directory:
///
/// ```
/// library/
///   index.json          metadata for every book
///   books/<sha256>.<ext>  the imported copy
///   covers/<sha256>.png   extracted cover, if any
/// ```
///
/// Copy-on-import is deliberate: Readium and pdfx both need a real file path,
/// and a stable copy survives SAF permission loss, moves and cloud-only files.
class LibraryRepository extends ChangeNotifier {
  LibraryRepository.at(
    Directory root, {
    MetadataExtractor extractor = const DefaultMetadataExtractor(),
  })  : _root = root,
        // ignore: prefer_initializing_formals
        _extractor = extractor,
        _store = LibraryStore(File(p.join(root.path, 'index.json')));

  static Future<LibraryRepository> open({
    MetadataExtractor extractor = const DefaultMetadataExtractor(),
  }) async {
    final Directory documents = await getApplicationDocumentsDirectory();
    return LibraryRepository.at(
      Directory(p.join(documents.path, 'library')),
      extractor: extractor,
    );
  }

  final Directory _root;
  final LibraryStore _store;
  final MetadataExtractor _extractor;

  List<Book> _books = <Book>[];

  /// Serializes index writes: the reader saves progress while an import or a
  /// delete may be running, and two writers must never share the temp file.
  Future<void> _writeChain = Future<void>.value();

  List<Book> get books => List<Book>.unmodifiable(_books);

  bool get isEmpty => _books.isEmpty;

  Directory get booksDirectory => Directory(p.join(_root.path, 'books'));

  Directory get coversDirectory => Directory(p.join(_root.path, 'covers'));

  File fileFor(Book book) => File(p.join(booksDirectory.path, book.storedFileName));

  File? coverFor(Book book) {
    final String? name = book.coverFileName;
    return name == null ? null : File(p.join(coversDirectory.path, name));
  }

  Future<void> load() async {
    _books = await _store.load();
    notifyListeners();
  }

  Future<ImportSummary> importSources(
    List<ImportSource> sources, {
    void Function(int completed, int total)? onProgress,
  }) async {
    await booksDirectory.create(recursive: true);
    await coversDirectory.create(recursive: true);

    int imported = 0;
    int duplicates = 0;
    int failed = 0;
    final List<String> errors = <String>[];

    for (int i = 0; i < sources.length; i++) {
      final ImportSource source = sources[i];
      try {
        final String extension = p.extension(source.name);
        final BookFormat? format = extension.isEmpty
            ? null
            : BookFormat.fromExtension(extension.substring(1));
        if (format == null) {
          failed++;
          errors.add('${source.name}: not an EPUB or PDF');
          continue;
        }

        final Uint8List bytes = await source.readBytes();
        final String id = sha256.convert(bytes).toString();
        if (_books.any((Book book) => book.id == id)) {
          duplicates++;
          continue;
        }

        final String storedFileName = '$id.${format.extension}';
        final File target = File(p.join(booksDirectory.path, storedFileName));
        await target.writeAsBytes(bytes, flush: true);

        final String fallbackTitle = p.basenameWithoutExtension(source.name);
        BookMetadata metadata;
        try {
          metadata = await _extractor.extract(
            file: target,
            format: format,
            fallbackTitle: fallbackTitle,
          );
        } on Object {
          metadata = BookMetadata(title: fallbackTitle);
        }

        String? coverFileName;
        final Uint8List? cover = metadata.coverPng;
        if (cover != null) {
          coverFileName = '$id.png';
          await File(p.join(coversDirectory.path, coverFileName))
              .writeAsBytes(cover, flush: true);
        }

        _books.insert(
          0,
          Book(
            id: id,
            title: metadata.title,
            author: metadata.author,
            format: format,
            fileName: source.name,
            storedFileName: storedFileName,
            coverFileName: coverFileName,
            sizeBytes: bytes.length,
            addedAt: DateTime.now(),
          ),
        );
        imported++;
      } on Object catch (error) {
        failed++;
        errors.add('${source.name}: $error');
      } finally {
        onProgress?.call(i + 1, sources.length);
      }
    }

    if (imported > 0) {
      await _persist();
    }
    return ImportSummary(
      imported: imported,
      duplicates: duplicates,
      failed: failed,
      errors: errors,
    );
  }

  /// Removes [book] from the library. With [files], also deletes the stored
  /// copy and cover from app storage; the reader's original files are never
  /// touched either way.
  Future<void> delete(Book book, {bool files = false}) async {
    if (files) {
      final File file = fileFor(book);
      if (file.existsSync()) {
        await file.delete();
      }
      final File? cover = coverFor(book);
      if (cover != null && cover.existsSync()) {
        await cover.delete();
      }
    }
    _books.removeWhere((Book candidate) => candidate.id == book.id);
    await _persist();
  }

  Future<void> markOpened(Book book) async {
    _update(book.id, (Book current) => current.copyWith(lastOpenedAt: DateTime.now()));
    await _persist();
  }

  Future<void> saveProgress(
    Book book, {
    Map<String, dynamic>? locator,
    int? page,
    double? progression,
  }) async {
    _update(
      book.id,
      (Book current) => current.copyWith(
        locator: locator,
        page: page,
        progression: progression,
        lastOpenedAt: DateTime.now(),
      ),
    );
    await _persist();
  }

  Future<void> addBookmark(
    Book book, {
    required String label,
    Map<String, dynamic>? locator,
    int? page,
    double? progression,
  }) async {
    final Bookmark bookmark = Bookmark(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      label: label,
      createdAt: DateTime.now(),
      locator: locator,
      page: page,
      progression: progression,
    );
    _update(
      book.id,
      (Book current) => current.copyWith(
        bookmarks: <Bookmark>[bookmark, ...current.bookmarks],
      ),
    );
    await _persist();
  }

  Future<void> removeBookmark(Book book, String bookmarkId) async {
    _update(
      book.id,
      (Book current) => current.copyWith(
        bookmarks: current.bookmarks
            .where((Bookmark b) => b.id != bookmarkId)
            .toList(),
      ),
    );
    await _persist();
  }

  void _update(String id, Book Function(Book current) update) {
    final int index = _books.indexWhere((Book book) => book.id == id);
    if (index >= 0) {
      _books[index] = update(_books[index]);
    }
  }

  Future<void> _persist() {
    final List<Book> snapshot = List<Book>.of(_books);
    final Future<void> write = _writeChain.then((_) => _store.save(snapshot));
    _writeChain = write.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    notifyListeners();
    return write;
  }
}
