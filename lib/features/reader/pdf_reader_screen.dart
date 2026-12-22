import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:pdfx/pdfx.dart';

import '../translation/translation_cache.dart';
import '../translation/translation_sheet.dart';
import '../../data/book.dart';
import '../../data/library_repository.dart';
import 'pdf_page_flip.dart';
import 'reader_settings.dart';
import 'reader_settings_sheet.dart';

/// PDF reader using pdfx (pdfium).
///
/// Two layouts: snapping pages (pinch to zoom) and a continuous vertical strip
/// with iOS-style fling physics so a quick swipe glides instead of stopping
/// dead. `twoPages` renders a landscape spread of two pages at a time.
///
/// In the snapping-pages layout, button-driven page turns play a 3D page flip
/// ([PdfPageFlip]): the turning page rotates around the spine edge with
/// perspective while the next (or previous) page waits underneath. Swipes keep
/// the viewer's native page slide, and pinch-to-zoom is untouched.
class PdfReaderScreen extends StatefulWidget {
  const PdfReaderScreen({
    super.key,
    required this.book,
    required this.repository,
    required this.settings,
  });

  final Book book;
  final LibraryRepository repository;
  final ReaderSettingsStore settings;

  @override
  State<PdfReaderScreen> createState() => _PdfReaderScreenState();
}

class _PdfReaderScreenState extends State<PdfReaderScreen> {
  PdfDocument? _document;
  PdfController? _controller;
  PageController? _spreadController;
  Timer? _saveTimer;
  Object? _error;
  int _page = 1;
  int _pagesCount = 1;
  bool _usingTwoPages = false;

  // Page-flip state for the snapping-pages layout. The overlay shows the
  // page that rotates away (forward) or in (backward); the viewer underneath
  // is jumped so the revealed page is already in place when the turn ends.
  bool _flipActive = false;
  bool _flipForward = true;
  int _flipFrom = 0;
  int _flipTarget = 0;
  MemoryImage? _flipImageProvider;

  /// Rendered page bytes keyed by page number, feeding [PdfPageFlip] and the
  /// neighbour pre-warm. pdfx/pdfium decodes one page at a time on Android, so
  /// renders are chained sequentially like in [PdfSpreadView].
  final Map<int, Future<Uint8List?>> _flipImages = <int, Future<Uint8List?>>{};
  Future<void> _flipChain = Future<void>.value();

  @override
  void initState() {
    super.initState();
    widget.settings.addListener(_onSettingsChanged);
    unawaited(_open());
  }

  Future<void> _open() async {
    _controller?.dispose();
    _controller = null;
    _spreadController?.dispose();
    _spreadController = null;
    if (!mounted) {
      return;
    }
    setState(() {
      _error = null;
      _document = null;
      // A reopened or re-laid-out reader must not keep a stale flip overlay
      // or a flip that references the disposed controller.
      _flipActive = false;
      _flipImageProvider = null;
    });
    final File stored = widget.repository.fileFor(widget.book);
    if (!stored.existsSync()) {
      // An entry whose stored copy is gone would otherwise surface as a raw
      // pdfium access exception.
      setState(() => _error =
          'The stored copy of this book is missing (it was deleted or moved). '
          'Re-import the file, or remove this entry from the library.');
      return;
    }
    try {
      final PdfDocument document = await PdfDocument.openFile(
        widget.repository.fileFor(widget.book).path,
      );
      if (!mounted) {
        await document.close();
        return;
      }
      final int initial = (widget.book.page ?? 1).clamp(1, document.pagesCount);
      final bool twoPages = widget.settings.value.twoPages;
      setState(() {
        _document = document;
        _pagesCount = document.pagesCount;
        _page = initial;
        _usingTwoPages = twoPages;
        if (twoPages) {
          _spreadController = PageController(initialPage: (initial - 1) ~/ 2);
        } else {
          _controller = PdfController(
            document: Future<PdfDocument>.value(document),
            initialPage: initial,
          );
        }
      });
      unawaited(widget.repository.markOpened(widget.book));
    } on Object catch (error) {
      if (mounted) {
        setState(() => _error = error);
      }
    }
  }

  void _onSettingsChanged() {
    if (widget.settings.value.twoPages != _usingTwoPages) {
      unawaited(_open());
      return;
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _onPageChanged(int page) {
    _page = page;
    if (mounted) {
      setState(() {});
    }
    _saveTimer?.cancel();
    _saveTimer = Timer(const Duration(milliseconds: 600), _persist);
    _prewarmFlipPages(page);
  }

  /// Renders the pages around [page] in the background so a button-driven
  /// flip usually finds its image ready instead of waiting on pdfium.
  void _prewarmFlipPages(int page) {
    if (_usingTwoPages) {
      return;
    }
    if (widget.settings.value.pdfLayout != PdfLayout.pages) {
      return;
    }
    if (page + 1 <= _pagesCount) {
      unawaited(_flipImageFor(page + 1));
    }
    if (page - 1 >= 1) {
      unawaited(_flipImageFor(page - 1));
    }
  }

  /// Cached, sequentially rendered JPEG bytes of [number], matching the
  /// resolution pdfx's own viewer draws so the overlay blends in seamlessly.
  Future<Uint8List?> _flipImageFor(int number) {
    final Future<Uint8List?>? cached = _flipImages[number];
    if (cached != null) {
      return cached;
    }
    final Future<Uint8List?> future = _flipChain.then(
      (_) => _flipRenderNow(number),
    );
    _flipChain = future.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _flipImages[number] = future;
    _evictFlipImages();
    return future;
  }

  Future<Uint8List?> _flipRenderNow(int number) async {
    final PdfDocument? document = _document;
    if (document == null) {
      return null;
    }
    PdfPage? page;
    try {
      page = await document.getPage(number);
      final PdfPageImage? image = await page.render(
        width: page.width * 2,
        height: page.height * 2,
        format: PdfPageImageFormat.jpeg,
        backgroundColor: '#ffffff',
      );
      return image?.bytes;
    } on Object catch (error) {
      debugPrint('Could not render PDF page $number for flip: $error');
      return null;
    } finally {
      if (page != null) {
        try {
          await page.close();
        } on Object {
          // Already closed by the native side.
        }
      }
    }
  }

  /// Keeps only the pages near the current one so the flip cache stays small.
  void _evictFlipImages() {
    if (_flipImages.length <= 6) {
      return;
    }
    _flipImages.removeWhere(
      (int key, Future<Uint8List?> value) => (key - _page).abs() > 2,
    );
  }

  void _persist() {
    if (_pagesCount <= 0) {
      return;
    }
    unawaited(
      widget.repository.saveProgress(
        widget.book,
        page: _page,
        progression: _page / _pagesCount,
      ),
    );
  }

  void _turnPage(bool forward) {
    try {
      if (_usingTwoPages) {
        final PageController? controller = _spreadController;
        if (controller == null || !controller.hasClients) {
          return;
        }
        final int spread = (controller.page?.round() ?? 0) + (forward ? 1 : -1);
        final int max = (_pagesCount / 2).ceil() - 1;
        controller.jumpToPage(spread.clamp(0, max));
      } else if (widget.settings.value.pdfLayout == PdfLayout.continuous) {
        // Continuous mode is a vertical strip; no flip, just jump.
        final PdfController? controller = _controller;
        if (controller == null) {
          return;
        }
        controller.jumpToPage(
          (_page + (forward ? 1 : -1)).clamp(1, _pagesCount),
        );
      } else {
        unawaited(_startFlip(forward));
      }
    } on Object catch (error) {
      _message('$error');
    }
  }

  /// Plays a [PdfPageFlip] turn from the current page to its neighbour.
  ///
  /// Forward: the viewer is jumped underneath first (hidden by the opaque
  /// overlay) and the outgoing page rotates away around the left spine edge.
  /// Backward: the viewer stays put while the incoming page unfolds in around
  /// the right edge, and the jump happens once the overlay fully covers the
  /// screen. If the page cannot be rendered, falls back to a plain jump.
  Future<void> _startFlip(bool forward) async {
    if (_flipActive) {
      return;
    }
    final PdfController? controller = _controller;
    if (controller == null) {
      return;
    }
    final int from = _page;
    final int to = (from + (forward ? 1 : -1)).clamp(1, _pagesCount);
    if (to == from) {
      return;
    }
    _flipActive = true;
    _flipFrom = from;
    _flipTarget = to;
    final Uint8List? bytes = await _flipImageFor(forward ? from : to);
    if (!mounted || _controller != controller) {
      return;
    }
    if (bytes == null) {
      _flipActive = false;
      controller.jumpToPage(to);
      return;
    }
    final MemoryImage provider = MemoryImage(bytes);
    try {
      // Decode before the overlay mounts so the first animated frame already
      // shows the page instead of a blank flash.
      await precacheImage(provider, context);
    } on Object {
      // Decoding failed; the Image widget will report it, keep going.
    }
    if (!mounted || _controller != controller) {
      return;
    }
    if (forward) {
      controller.jumpToPage(to);
    }
    setState(() {
      _flipImageProvider = provider;
      _flipForward = forward;
    });
  }

  /// Ends a flip: for backward turns the viewer jumps to the incoming page
  /// only if the reader has not been swiped elsewhere meanwhile.
  void _onFlipFinished() {
    if (!mounted) {
      return;
    }
    final bool forward = _flipForward;
    final int from = _flipFrom;
    final int target = _flipTarget;
    final PdfController? controller = _controller;
    if (controller != null && !forward && _page == from) {
      try {
        controller.jumpToPage(target);
      } on Object catch (error) {
        _message('$error');
      }
    }
    setState(() {
      _flipImageProvider = null;
    });
    _flipActive = false;
  }

  void _showSettings() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) =>
          ReaderSettingsSheet(store: widget.settings, isEpub: false),
    );
  }

  Future<void> _addBookmark() async {
    await widget.repository.addBookmark(
      widget.book,
      label: 'Page $_page',
      page: _page,
      progression: _pagesCount == 0 ? null : _page / _pagesCount,
    );
    _message('Bookmark saved.');
  }

  /// pdfx renders pages but exposes no page text, so the sheet starts empty
  /// and the user pastes the text they want translated.
  Future<void> _showTranslate() async {
    final TranslationCache cache = await TranslationCache.open(widget.book.id);
    if (!mounted) {
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext context) => TranslationSheet(
        source: '',
        cache: cache,
        onMessage: _message,
      ),
    );
  }

  void _message(String text) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  void dispose() {
    _saveTimer?.cancel();
    _persist();
    widget.settings.removeListener(_onSettingsChanged);
    _controller?.dispose();
    _spreadController?.dispose();
    unawaited(_document?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.book.title, overflow: TextOverflow.ellipsis),
        actions: <Widget>[
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text('$_page / $_pagesCount'),
            ),
          ),
          IconButton(
            tooltip: 'Add bookmark',
            icon: const Icon(Icons.bookmark_add_outlined),
            onPressed: () => unawaited(_addBookmark()),
          ),
          IconButton(
            tooltip: 'Translate',
            icon: const Icon(Icons.translate),
            onPressed: () => unawaited(_showTranslate()),
          ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Expanded(
            child: Stack(
              children: <Widget>[
                _buildBody(),
                if (_flipImageProvider != null)
                  Positioned.fill(
                    child: PdfPageFlip(
                      image: _flipImageProvider!,
                      forwardTurn: _flipForward,
                      background: _surfaceColor,
                      onFinished: _onFlipFinished,
                    ),
                  ),
              ],
            ),
          ),
          _buildControls(),
        ],
      ),
    );
  }

  /// Page background for the current theme, shared by the viewer and the
  /// flip overlay so they blend at the start and end of a turn.
  Color get _surfaceColor {
    final ReaderSettings settings = widget.settings.value;
    return settings.theme == ReaderTheme.dark
        ? const Color(0xFF121212)
        : settings.theme == ReaderTheme.sepia
        ? const Color(0xFFF4ECD8)
        : const Color(0xFFFAFAFA);
  }

  Widget _buildBody() {
    final Object? error = _error;
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.error_outline, size: 48),
              const SizedBox(height: 12),
              Text(
                'Could not open this PDF.\n\n$error',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => unawaited(_open()),
                child: const Text('Try again'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () async {
                  await widget.repository.delete(widget.book);
                  if (mounted) {
                    Navigator.of(context).pop();
                  }
                },
                child: const Text('Remove entry'),
              ),
            ],
          ),
        ),
      );
    }
    final PdfDocument? document = _document;
    if (document == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final ReaderSettings settings = widget.settings.value;
    if (_usingTwoPages && _spreadController != null) {
      return PdfSpreadView(
        document: document,
        controller: _spreadController!,
        onPageChanged: _onPageChanged,
      );
    }
    final PdfController? controller = _controller;
    if (controller == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final bool continuous = settings.pdfLayout == PdfLayout.continuous;
    return PdfView(
      controller: controller,
      onPageChanged: _onPageChanged,
      scrollDirection: Axis.vertical,
      pageSnapping: !continuous,
      // The old pinch viewer hardcoded a high-friction fling. Continuous mode
      // uses BouncingScrollPhysics so a fast swipe carries across pages.
      physics: continuous
          ? const BouncingScrollPhysics()
          : const PageScrollPhysics(),
      backgroundDecoration: BoxDecoration(color: _surfaceColor),
    );
  }

  Widget _buildControls() {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
        ),
      ),
      child: SafeArea(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: <Widget>[
            IconButton(
              tooltip: 'Previous page',
              icon: const Icon(Icons.arrow_back),
              onPressed: () => _turnPage(false),
            ),
            if (_pagesCount > 0)
              Text(
                '${((_page * 100) / _pagesCount).round().clamp(0, 100)}%',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            IconButton(
              tooltip: 'Next page',
              icon: const Icon(Icons.arrow_forward),
              onPressed: () => _turnPage(true),
            ),
            IconButton(
              tooltip: 'Reading settings',
              icon: const Icon(Icons.tune_outlined),
              onPressed: _showSettings,
            ),
          ],
        ),
      ),
    );
  }
}

/// Renders two PDF pages side by side, one spread per PageView item.
///
/// Decodes pages lazily and caches the rendered bytes, so flipping back does
/// not re-render. This is intentionally separate from pdfx's viewers, which
/// have no two-up mode.
class PdfSpreadView extends StatefulWidget {
  const PdfSpreadView({
    super.key,
    required this.document,
    required this.controller,
    required this.onPageChanged,
  });

  final PdfDocument document;
  final PageController controller;
  final ValueChanged<int> onPageChanged;

  @override
  State<PdfSpreadView> createState() => _PdfSpreadViewState();
}

class _PdfSpreadViewState extends State<PdfSpreadView> {
  final Map<int, Future<Uint8List?>> _rendered = <int, Future<Uint8List?>>{};

  /// pdfx/pdfium renders one page at a time on Android, so spread pages must
  /// be decoded sequentially even though both are requested in the same build.
  Future<void> _renderChain = Future<void>.value();

  Future<Uint8List?> _render(int number) {
    final Future<Uint8List?>? cached = _rendered[number];
    if (cached != null) {
      return cached;
    }
    final Future<Uint8List?> future = _renderChain.then(
      (_) => _renderNow(number),
    );
    _renderChain = future.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _rendered[number] = future;
    return future;
  }

  Future<Uint8List?> _renderNow(int number) async {
    PdfPage? page;
    try {
      page = await widget.document.getPage(number);
      final double width = 900;
      final double height = page.width > 0 && page.height > 0
          ? width * page.height / page.width
          : 1200;
      final PdfPageImage? image = await page.render(
        width: width,
        height: height,
        format: PdfPageImageFormat.jpeg,
        backgroundColor: '#ffffff',
      );
      return image?.bytes;
    } on Object catch (error) {
      debugPrint('Could not render PDF page $number: $error');
      return null;
    } finally {
      if (page != null) {
        try {
          await page.close();
        } on Object {
          // Already closed by the native side.
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final int count = (widget.document.pagesCount / 2).ceil();
    return PageView.builder(
      controller: widget.controller,
      itemCount: count,
      onPageChanged: (int index) => widget.onPageChanged(index * 2 + 1),
      itemBuilder: (BuildContext context, int index) {
        final int left = index * 2 + 1;
        final int? right = left + 1 <= widget.document.pagesCount
            ? left + 1
            : null;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Expanded(child: _PageImage(future: _render(left))),
            if (right != null)
              Expanded(child: _PageImage(future: _render(right))),
          ],
        );
      },
    );
  }
}

class _PageImage extends StatelessWidget {
  const _PageImage({required this.future});

  final Future<Uint8List?> future;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List?>(
      future: future,
      builder: (BuildContext context, AsyncSnapshot<Uint8List?> snapshot) {
        final Uint8List? bytes = snapshot.data;
        if (bytes == null) {
          return const Center(child: Icon(Icons.broken_image_outlined));
        }
        return Padding(
          padding: const EdgeInsets.all(6),
          child: Image.memory(bytes, fit: BoxFit.contain),
        );
      },
    );
  }
}
