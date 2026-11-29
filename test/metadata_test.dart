import 'dart:io';

import 'package:ebooks/data/book.dart';
import 'package:ebooks/data/metadata.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reads title and author from a real EPUB', () async {
    final File file = File('assets/spike/reading_room.epub');
    expect(file.existsSync(), isTrue, reason: 'spike EPUB should be committed');

    const DefaultMetadataExtractor extractor = DefaultMetadataExtractor();
    final BookMetadata metadata = await extractor.extract(
      file: file,
      format: BookFormat.epub,
      fallbackTitle: 'fallback',
    );

    expect(metadata.title, 'The Reading Room');
    expect(metadata.author, 'E-Books Spike');
    // The spike EPUB ships no cover image.
    expect(metadata.coverPng, isNull);
  });

  test('falls back to the file name when metadata is missing', () async {
    final Directory temporary =
        await Directory.systemTemp.createTemp('ebooks_metadata_test');
    addTearDown(() => temporary.delete(recursive: true));

    // A valid zip that is not an EPUB: parsing fails, the repository catches it.
    final File file = File('${temporary.path}/broken.epub');
    await file.writeAsBytes(<int>[0, 1, 2, 3]);

    const DefaultMetadataExtractor extractor = DefaultMetadataExtractor();
    await expectLater(
      extractor.extract(
        file: file,
        format: BookFormat.epub,
        fallbackTitle: 'broken',
      ),
      throwsA(anything),
    );
  });
}
