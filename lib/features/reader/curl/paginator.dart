import 'package:material_ui/material_ui.dart';

import 'book_text.dart';

/// Typography and page box used both to paginate and to draw a page, so the
/// two always agree on where lines break.
class PageStyle {
  const PageStyle({
    required this.size,
    required this.body,
    required this.heading,
    required this.paragraphGap,
  });

  /// Space the text may occupy (page minus margins).
  final Size size;
  final TextStyle body;
  final TextStyle heading;
  final double paragraphGap;

  TextStyle styleOf(BlockKind kind) =>
      kind == BlockKind.heading ? heading : body;

  @override
  bool operator ==(Object other) =>
      other is PageStyle &&
      other.size == size &&
      other.body == body &&
      other.heading == heading &&
      other.paragraphGap == paragraphGap;

  @override
  int get hashCode => Object.hash(size, body, heading, paragraphGap);
}

/// A run of one block's text that fits on a page.
class PageFragment {
  const PageFragment(this.kind, this.text, {required this.gapAbove});

  final BlockKind kind;
  final String text;

  /// Space above: the paragraph gap, or 0 for the first fragment on a page
  /// and for a paragraph continued from the previous page.
  final double gapAbove;
}

/// One laid-out page of a chapter.
class BookPage {
  const BookPage(this.fragments, this.charStart);

  final List<PageFragment> fragments;

  /// Offset of the page's first character within the chapter's text, used to
  /// resume at the same spot after a text-size change.
  final int charStart;
}

/// Splits [blocks] into pages of [style].size, breaking paragraphs between
/// lines. Always returns at least one page.
List<BookPage> paginate(List<TextBlock> blocks, PageStyle style) {
  final List<BookPage> pages = <BookPage>[];
  List<PageFragment> fragments = <PageFragment>[];
  double used = 0;
  int pageStart = 0;
  int consumed = 0;

  void flush() {
    if (fragments.isNotEmpty) {
      pages.add(BookPage(fragments, pageStart));
    }
    fragments = <PageFragment>[];
    used = 0;
  }

  for (final TextBlock block in blocks) {
    final TextStyle textStyle = style.styleOf(block.kind);
    final TextPainter painter = TextPainter(
      text: TextSpan(text: block.text, style: textStyle),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: style.size.width);
    final List<LineMetrics> lines = painter.computeLineMetrics();
    int lineStart = 0; // first character of the fragment being collected
    int offset = 0;
    double fragmentHeight = 0;
    bool continued = false;

    void closeFragment(int end) {
      final String text = block.text.substring(lineStart, end).trim();
      if (text.isEmpty) {
        return;
      }
      final double gap = fragments.isEmpty || continued
          ? 0
          : style.paragraphGap;
      if (fragments.isEmpty) {
        pageStart = consumed + lineStart;
      }
      fragments.add(PageFragment(block.kind, text, gapAbove: gap));
      used += gap + fragmentHeight;
    }

    for (final LineMetrics line in lines) {
      final TextRange range = painter.getLineBoundary(
        TextPosition(offset: offset),
      );
      final int lineEnd = range.end <= offset ? block.text.length : range.end;
      final double gap = fragments.isEmpty || continued
          ? 0
          : style.paragraphGap;
      final bool overflows =
          used + gap + fragmentHeight + line.height > style.size.height;
      if (overflows && (fragments.isNotEmpty || fragmentHeight > 0)) {
        closeFragment(offset);
        flush();
        lineStart = offset;
        fragmentHeight = 0;
        continued = true;
      }
      fragmentHeight += line.height;
      offset = lineEnd;
    }
    closeFragment(block.text.length);
    consumed += block.text.length + 1;
  }
  flush();
  if (pages.isEmpty) {
    pages.add(const BookPage(<PageFragment>[], 0));
  }
  return pages;
}
