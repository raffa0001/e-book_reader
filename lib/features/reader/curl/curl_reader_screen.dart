import 'dart:async';

import 'package:epub_pro/epub_pro.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/book.dart';
import '../../../data/library_repository.dart';
import '../../settings/appearance.dart';
import '../reader_settings.dart';
import '../reader_settings_sheet.dart';
import 'book_text.dart';
import '../page_drag_curl.dart';
import 'curl_pager.dart';
import 'paginator.dart';

/// Experimental EPUB reader that draws the text itself, so a page turn can
/// fold the real current page over the real next page.
///
/// Trade-offs against the Readium reader: plain text only (no images or
/// inline styling), and no text selection, dictionary or read-aloud yet.
class CurlReaderScreen extends StatefulWidget {
  const CurlReaderScreen({
    super.key,
    required this.book,
    required this.repository,
    required this.settings,
  });

  final Book book;
  final LibraryRepository repository;
  final ReaderSettingsStore settings;

  @override
  State<CurlReaderScreen> createState() => _CurlReaderScreenState();
}

class _CurlReaderScreenState extends State<CurlReaderScreen> {
  static const EdgeInsets _margin = EdgeInsets.fromLTRB(28, 32, 28, 28);

  final CurlPagerController _pager = CurlPagerController();
  final List<String> _titles = <String>[];
  final List<List<TextBlock>> _chapters = <List<TextBlock>>[];
  final Map<int, List<BookPage>> _pages = <int, List<BookPage>>{};
  PageStyle? _pageStyle;
  Object? _error;
  bool _loaded = false;
  int _chapter = 0;
  int _page = 0;
  int? _resumeChar;
  Timer? _saveTimer;
  int _generation = 0;
  bool _countReady = false;

  @override
  void initState() {
    super.initState();
    final Map<String, dynamic>? saved = widget.book.locator;
    if (saved != null && saved['engine'] == 'curl') {
      _chapter = (saved['chapter'] as num?)?.toInt() ?? 0;
      _resumeChar = (saved['char'] as num?)?.toInt();
    }
    widget.settings.addListener(_onSettings);
    unawaited(_open());
  }

  @override
  void dispose() {
    widget.settings.removeListener(_onSettings);
    _saveTimer?.cancel();
    _persist();
    super.dispose();
  }

  Future<void> _open() async {
    try {
      final EpubBook epub = await EpubReader.readBook(
        widget.repository.fileFor(widget.book).readAsBytes(),
      );
      void add(EpubChapter chapter) {
        final String? source = chapter.htmlContent;
        if (source != null) {
          final List<TextBlock> blocks = extractBlocks(source);
          if (blocks.isNotEmpty) {
            _chapters.add(blocks);
            _titles.add(chapter.title ?? '');
          }
        }
        chapter.subChapters.forEach(add);
      }

      epub.chapters.forEach(add);
      if (_chapters.isEmpty) {
        throw StateError('No readable text found in this EPUB.');
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _chapter = _chapter.clamp(0, _chapters.length - 1);
        _loaded = true;
      });
      unawaited(widget.repository.markOpened(widget.book));
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    }
  }

  void _onSettings() {
    if (!mounted) {
      return;
    }
    // Re-flow around the same character after a text-size or theme change.
    _resumeChar = _pageList(_chapter).isEmpty
        ? null
        : _pageList(_chapter)[_page].charStart;
    _pages.clear();
    _pageStyle = null;
    _countReady = false;
    setState(() {});
  }

  ({Color background, Color text}) _colors(BuildContext context) =>
      widget.settings.value.colorsFor(Theme.of(context).brightness);

  PageStyle _styleFor(Size area, Color text) {
    final double scale = widget.settings.value.fontScale;
    final TextStyle body = TextStyle(
      fontSize: 18 * scale,
      height: 1.5,
      color: text,
      fontFamily: 'serif',
    );
    return PageStyle(
      size: area,
      body: body,
      heading: body.copyWith(
        fontSize: 26 * scale,
        fontWeight: FontWeight.w700,
        height: 1.3,
      ),
      paragraphGap: 10 * scale,
    );
  }

  /// Lays out every chapter in the background, one per turn of the event
  /// loop, so the whole-book page count appears without freezing the UI.
  Future<void> _paginateAll() async {
    final int generation = ++_generation;
    for (int i = 0; i < _chapters.length; i++) {
      await Future<void>.delayed(Duration.zero);
      if (!mounted || generation != _generation) {
        return;
      }
      _pageList(i);
    }
    if (mounted && generation == _generation) {
      setState(() => _countReady = true);
    }
  }

  List<BookPage> _pageList(int chapter) {
    final PageStyle? style = _pageStyle;
    if (style == null || chapter < 0 || chapter >= _chapters.length) {
      return const <BookPage>[];
    }
    return _pages[chapter] ??= paginate(_chapters[chapter], style);
  }

  /// Position of the page after / before the current one, or null.
  ({int chapter, int page})? _neighbour(bool forward) {
    final int count = _pageList(_chapter).length;
    if (forward) {
      if (_page + 1 < count) {
        return (chapter: _chapter, page: _page + 1);
      }
      return _chapter + 1 < _chapters.length
          ? (chapter: _chapter + 1, page: 0)
          : null;
    }
    if (_page > 0) {
      return (chapter: _chapter, page: _page - 1);
    }
    if (_chapter > 0) {
      return (chapter: _chapter - 1, page: _pageList(_chapter - 1).length - 1);
    }
    return null;
  }

  Widget? _pageAt(({int chapter, int page})? at, _PageColors colors) {
    if (at == null) {
      return null;
    }
    final List<BookPage> pages = _pageList(at.chapter);
    return _PageView(
      page: pages[at.page],
      style: _pageStyle!,
      margin: _margin,
      background: colors.background,
    );
  }

  /// "Page 12 of 87" once every chapter is laid out; until then the page
  /// within the chapter.
  Widget _pageCounter(_PageColors colors, int chapterPages) {
    String label = 'Page ${_page + 1} of $chapterPages in this chapter';
    if (_countReady) {
      int before = 0;
      int total = 0;
      for (int i = 0; i < _chapters.length; i++) {
        final int n = _pageList(i).length;
        if (i < _chapter) {
          before += n;
        }
        total += n;
      }
      label = 'Page ${before + _page + 1} of $total';
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 8),
      color: colors.background,
      child: Text(
        '$label  ·  Chapter ${_chapter + 1} of ${_chapters.length}',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 13,
          color: colors.text.withValues(alpha: 0.65),
        ),
      ),
    );
  }

  void _turned(bool forward) {
    final ({int chapter, int page})? to = _neighbour(forward);
    if (to == null) {
      return;
    }
    setState(() {
      _chapter = to.chapter;
      _page = to.page;
    });
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 800), _persist);
  }

  void _persist() {
    final List<BookPage> pages = _pageList(_chapter);
    if (!_loaded || pages.isEmpty) {
      return;
    }
    final double progress =
        (_chapter + (_page + 1) / pages.length) / _chapters.length;
    unawaited(
      widget.repository.saveProgress(
        widget.book,
        locator: <String, dynamic>{
          'engine': 'curl',
          'chapter': _chapter,
          'char': pages[_page].charStart,
        },
        progression: progress,
      ),
    );
  }

  void _showSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) =>
          ReaderSettingsSheet(store: widget.settings, isEpub: true),
    );
  }

  @override
  Widget build(BuildContext context) {
    final _PageColors colors = _PageColors(_colors(context));
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.book.title, overflow: TextOverflow.ellipsis),
        actions: <Widget>[
          const BrightnessToggle(),
          IconButton(
            tooltip: 'Reading settings',
            icon: const Icon(Icons.tune_outlined),
            onPressed: _showSettings,
          ),
        ],
      ),
      backgroundColor: colors.background,
      // Keeps the page counter above the system navigation bar.
      body: SafeArea(top: false, child: _body(colors)),
    );
  }

  Widget _body(_PageColors colors) {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Could not open this EPUB.\n\n$_error'),
        ),
      );
    }
    if (!_loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size area = Size(
          constraints.maxWidth - _margin.horizontal,
          constraints.maxHeight - _margin.vertical,
        );
        final PageStyle style = _styleFor(area, colors.text);
        if (_pageStyle != style) {
          _pageStyle = style;
          _pages.clear();
          _countReady = false;
          unawaited(_paginateAll());
        }
        final List<BookPage> pages = _pageList(_chapter);
        final int? resume = _resumeChar;
        if (resume != null) {
          _resumeChar = null;
          _page = pages.lastIndexWhere((BookPage p) => p.charStart <= resume);
        }
        _page = _page.clamp(0, pages.length - 1);
        return Column(
          children: <Widget>[
            Expanded(
              child: CurlPager(
                controller: _pager,
                paper: pageBackFor(colors.background),
                current: _pageAt((chapter: _chapter, page: _page), colors)!,
                next: _pageAt(_neighbour(true), colors),
                previous: _pageAt(_neighbour(false), colors),
                onTurned: _turned,
              ),
            ),
            _pageCounter(colors, pages.length),
          ],
        );
      },
    );
  }
}

class _PageColors {
  const _PageColors(this.value);

  final ({Color background, Color text}) value;

  Color get background => value.background;
  Color get text => value.text;
}

/// One drawn page: text fragments inside the margins plus a quiet footer.
class _PageView extends StatelessWidget {
  const _PageView({
    required this.page,
    required this.style,
    required this.margin,
    required this.background,
  });

  final BookPage page;
  final PageStyle style;
  final EdgeInsets margin;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: background,
      child: Stack(
        children: <Widget>[
          Padding(
            padding: margin,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (final PageFragment f in page.fragments)
                  Padding(
                    padding: EdgeInsets.only(top: f.gapAbove),
                    child: Text(f.text, style: style.styleOf(f.kind)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
