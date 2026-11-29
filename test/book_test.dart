import 'package:ebooks/data/book.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Book survives a JSON round trip', () {
    final Book book = Book(
      id: 'abc123',
      title: 'The Reading Room',
      author: 'E-Books Spike',
      format: BookFormat.pdf,
      fileName: 'reading room.pdf',
      storedFileName: 'abc123.pdf',
      coverFileName: 'abc123.png',
      sizeBytes: 4096,
      addedAt: DateTime.utc(2026, 11, 27, 10, 30),
      lastOpenedAt: DateTime.utc(2026, 11, 28, 8, 15),
      progression: 0.37,
      page: 12,
      locator: <String, dynamic>{'href': 'ch2.xhtml'},
    );

    final Book restored = Book.fromJson(book.toJson());

    expect(restored.id, book.id);
    expect(restored.title, book.title);
    expect(restored.author, book.author);
    expect(restored.format, BookFormat.pdf);
    expect(restored.fileName, book.fileName);
    expect(restored.storedFileName, book.storedFileName);
    expect(restored.coverFileName, book.coverFileName);
    expect(restored.sizeBytes, book.sizeBytes);
    expect(restored.addedAt, book.addedAt);
    expect(restored.lastOpenedAt, book.lastOpenedAt);
    expect(restored.progression, book.progression);
    expect(restored.page, book.page);
    expect(restored.locator, book.locator);
  });

  test('format lookup ignores case and the leading dot', () {
    expect(BookFormat.fromExtension('EPUB'), BookFormat.epub);
    expect(BookFormat.fromExtension('pdf'), BookFormat.pdf);
    expect(BookFormat.fromExtension('txt'), isNull);
  });

  test('copyWith keeps existing progress when not overridden', () {
    final Book book = Book(
      id: 'id',
      title: 'Title',
      format: BookFormat.epub,
      fileName: 'a.epub',
      storedFileName: 'id.epub',
      sizeBytes: 1,
      addedAt: DateTime.utc(2026),
      progression: 0.5,
      page: 3,
    );

    final Book updated = book.copyWith(lastOpenedAt: DateTime.utc(2026, 2));

    expect(updated.progression, 0.5);
    expect(updated.page, 3);
    expect(updated.lastOpenedAt, DateTime.utc(2026, 2));
  });
}
