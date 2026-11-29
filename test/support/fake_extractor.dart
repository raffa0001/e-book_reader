import 'dart:io';

import 'package:ebooks/data/book.dart';
import 'package:ebooks/data/metadata.dart';

/// Metadata extractor that never touches native PDF rendering, so repository
/// and widget tests stay host-runnable.
class FakeMetadataExtractor implements MetadataExtractor {
  const FakeMetadataExtractor();

  @override
  Future<BookMetadata> extract({
    required File file,
    required BookFormat format,
    required String fallbackTitle,
  }) async {
    return BookMetadata(
      title: 'Extracted: $fallbackTitle',
      author: 'A. Author',
    );
  }
}
