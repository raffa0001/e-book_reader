import 'dart:io';
import 'dart:typed_data';

import 'package:epub_pro/epub_pro.dart';
import 'package:image/image.dart' as img;
import 'package:pdfx/pdfx.dart';

import 'book.dart';

/// Title/author/cover pulled out of an imported file.
class BookMetadata {
  const BookMetadata({required this.title, this.author, this.coverPng});

  final String title;
  final String? author;
  final Uint8List? coverPng;
}

/// Extracts metadata from an already-copied library file.
///
/// Kept behind an interface so repository tests can run without native PDF
/// rendering, and so a heavier extractor (Readium's `loadPublication`) can be
/// swapped in later.
abstract class MetadataExtractor {
  Future<BookMetadata> extract({
    required File file,
    required BookFormat format,
    required String fallbackTitle,
  });
}

class DefaultMetadataExtractor implements MetadataExtractor {
  const DefaultMetadataExtractor();

  static const int _coverWidth = 480;

  @override
  Future<BookMetadata> extract({
    required File file,
    required BookFormat format,
    required String fallbackTitle,
  }) async {
    switch (format) {
      case BookFormat.epub:
        return _fromEpub(file, fallbackTitle);
      case BookFormat.pdf:
        return _fromPdf(file, fallbackTitle);
    }
  }

  Future<BookMetadata> _fromEpub(File file, String fallbackTitle) async {
    final EpubBook epub = await EpubReader.readBook(file.readAsBytesSync());
    final String title = _clean(epub.title) ?? fallbackTitle;
    final String? author = _clean(epub.author);
    final img.Image? cover = epub.coverImage;
    return BookMetadata(
      title: title,
      author: author,
      coverPng: cover == null ? null : _encodeCover(cover),
    );
  }

  Future<BookMetadata> _fromPdf(File file, String fallbackTitle) async {
    PdfDocument? document;
    PdfPage? page;
    try {
      document = await PdfDocument.openFile(file.path);
      page = await document.getPage(1);
      final double width = page.width;
      if (width <= 0) {
        return BookMetadata(title: fallbackTitle);
      }
      final PdfPageImage? rendered = await page.render(
        width: _coverWidth.toDouble(),
        height: _coverWidth * page.height / width,
        format: PdfPageImageFormat.png,
      );
      return BookMetadata(title: fallbackTitle, coverPng: rendered?.bytes);
    } on Object {
      // A PDF that cannot render a cover is still importable.
      return BookMetadata(title: fallbackTitle);
    } finally {
      try {
        await page?.close();
      } on Object {
        // Already closed by the native side.
      }
      try {
        await document?.close();
      } on Object {
        // Already closed by the native side.
      }
    }
  }

  Uint8List _encodeCover(img.Image cover) {
    final img.Image resized = cover.width > _coverWidth
        ? img.copyResize(cover, width: _coverWidth)
        : cover;
    return img.encodePng(resized);
  }

  String? _clean(String? value) {
    final String? trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}
