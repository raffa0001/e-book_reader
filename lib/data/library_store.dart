import 'dart:convert';
import 'dart:io';

import 'book.dart';

/// Persists the library index as a single JSON file.
///
/// Writes go through a temporary file + rename so a crash mid-write cannot
/// leave a truncated index. A corrupt index is quarantined instead of
/// crashing the app; the book files themselves are never touched.
///
/// Drift can replace this later behind [LibraryRepository]; for a few hundred
/// books a JSON index is enough and keeps the app free of native SQLite.
class LibraryStore {
  LibraryStore(this.indexFile);

  final File indexFile;

  Future<List<Book>> load() async {
    if (!indexFile.existsSync()) {
      return <Book>[];
    }
    try {
      final String raw = await indexFile.readAsString();
      if (raw.trim().isEmpty) {
        return <Book>[];
      }
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) {
        throw const FormatException('library index is not a list');
      }
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(Book.fromJson)
          .toList(growable: false);
    } on Object {
      await _quarantine();
      return <Book>[];
    }
  }

  Future<void> save(List<Book> books) async {
    await indexFile.parent.create(recursive: true);
    final File temporary = File('${indexFile.path}.tmp');
    await temporary.writeAsString(
      jsonEncode(books.map((Book book) => book.toJson()).toList()),
      flush: true,
    );
    try {
      await temporary.rename(indexFile.path);
    } on FileSystemException {
      // rename() cannot replace an existing file on some platforms.
      if (indexFile.existsSync()) {
        await indexFile.delete();
      }
      await temporary.rename(indexFile.path);
    }
  }

  Future<void> _quarantine() async {
    try {
      final String suffix = DateTime.now().millisecondsSinceEpoch.toString();
      await indexFile.rename('${indexFile.path}.corrupt-$suffix');
    } on FileSystemException {
      // Best effort only.
    }
  }
}
