/// A book that lives in the on-device library.
///
/// Books are imported by copying the original file into app-private storage,
/// keyed by the SHA-256 of its bytes. [id] is that hash, which makes imports
/// idempotent: picking the same file twice does not create a second entry.
class Book {
  const Book({
    required this.id,
    required this.title,
    required this.format,
    required this.fileName,
    required this.storedFileName,
    required this.sizeBytes,
    required this.addedAt,
    this.author,
    this.coverFileName,
    this.lastOpenedAt,
    this.progression,
    this.page,
    this.locator,
    this.bookmarks = const <Bookmark>[],
  });

  /// SHA-256 of the book's bytes, hex encoded. Doubles as the storage key.
  final String id;

  final String title;
  final String? author;
  final BookFormat format;

  /// Original file name, kept for provenance and re-export.
  final String fileName;

  /// Name of the copy under `library/books/`, e.g. `<id>.epub`.
  final String storedFileName;

  /// Name of the extracted cover under `library/covers/`, if any.
  final String? coverFileName;

  final int sizeBytes;
  final DateTime addedAt;
  final DateTime? lastOpenedAt;

  /// Readium `totalProgression`-style position in `[0, 1]`, for the shelf bar.
  final double? progression;

  /// Last PDF page (1-based). EPUBs use [locator] instead.
  final int? page;

  /// Last Readium locator, serialized with `Locator.toJson()`.
  final Map<String, dynamic>? locator;

  /// Saved positions in this book.
  final List<Bookmark> bookmarks;

  Book copyWith({
    String? title,
    String? author,
    DateTime? lastOpenedAt,
    double? progression,
    int? page,
    Map<String, dynamic>? locator,
    List<Bookmark>? bookmarks,
  }) {
    return Book(
      id: id,
      title: title ?? this.title,
      author: author ?? this.author,
      format: format,
      fileName: fileName,
      storedFileName: storedFileName,
      coverFileName: coverFileName,
      sizeBytes: sizeBytes,
      addedAt: addedAt,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      progression: progression ?? this.progression,
      page: page ?? this.page,
      locator: locator ?? this.locator,
      bookmarks: bookmarks ?? this.bookmarks,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'author': author,
      'format': format.name,
      'fileName': fileName,
      'storedFileName': storedFileName,
      'coverFileName': coverFileName,
      'sizeBytes': sizeBytes,
      'addedAt': addedAt.toIso8601String(),
      'lastOpenedAt': lastOpenedAt?.toIso8601String(),
      'progression': progression,
      'page': page,
      'locator': locator,
      'bookmarks': bookmarks.map((b) => b.toJson()).toList(),
    };
  }

  factory Book.fromJson(Map<String, dynamic> json) {
    return Book(
      id: json['id'] as String,
      title: json['title'] as String? ?? 'Untitled',
      author: json['author'] as String?,
      format: BookFormat.values.firstWhere(
        (BookFormat format) => format.name == json['format'],
        orElse: () => BookFormat.epub,
      ),
      fileName: json['fileName'] as String? ?? 'book.epub',
      storedFileName: json['storedFileName'] as String,
      coverFileName: json['coverFileName'] as String?,
      sizeBytes: (json['sizeBytes'] as num?)?.toInt() ?? 0,
      addedAt: DateTime.tryParse(json['addedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      lastOpenedAt: DateTime.tryParse(json['lastOpenedAt'] as String? ?? ''),
      progression: (json['progression'] as num?)?.toDouble(),
      page: (json['page'] as num?)?.toInt(),
      locator: (json['locator'] as Map?)?.cast<String, dynamic>(),
      bookmarks: (json['bookmarks'] as List<dynamic>?)
              ?.whereType<Map<String, dynamic>>()
              .map(Bookmark.fromJson)
              .toList() ??
          const <Bookmark>[],
    );
  }
}

/// A named position saved while reading. EPUBs store a Readium locator; PDFs
/// store a 1-based page number. Both keep the progression for the shelf bar.
class Bookmark {
  const Bookmark({
    required this.id,
    required this.label,
    required this.createdAt,
    this.locator,
    this.page,
    this.progression,
  });

  final String id;
  final String label;
  final DateTime createdAt;
  final Map<String, dynamic>? locator;
  final int? page;
  final double? progression;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'label': label,
        'createdAt': createdAt.toIso8601String(),
        'locator': locator,
        'page': page,
        'progression': progression,
      };

  factory Bookmark.fromJson(Map<String, dynamic> json) => Bookmark(
        id: json['id'] as String? ?? '',
        label: json['label'] as String? ?? 'Bookmark',
        createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        locator: (json['locator'] as Map?)?.cast<String, dynamic>(),
        page: (json['page'] as num?)?.toInt(),
        progression: (json['progression'] as num?)?.toDouble(),
      );
}

enum BookFormat {
  epub('epub'),
  pdf('pdf');

  const BookFormat(this.extension);

  final String extension;

  static BookFormat? fromExtension(String extension) {
    final String normalized = extension.toLowerCase();
    for (final BookFormat format in BookFormat.values) {
      if (format.extension == normalized) {
        return format;
      }
    }
    return null;
  }

  String get label => extension.toUpperCase();
}
