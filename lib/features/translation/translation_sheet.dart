import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'translation_cache.dart';
import 'translation_engines.dart';
import 'translation_settings.dart';
import 'translation_settings_sheet.dart';

/// Source languages offered in the picker. `auto` is Google-only; the rest
/// are codes both engines accept (MyMemory cannot auto-detect).
const List<String> _sourceLanguages = <String>[
  'auto',
  'en',
  'fr',
  'es',
  'it',
  'de',
  'pt',
  'nl',
  'ru',
  'uk',
  'pl',
  'tr',
  'el',
  'ar',
  'he',
  'hi',
  'th',
  'vi',
  'id',
  'tl',
  'ja',
  'ko',
  'zh',
];

/// Bottom sheet that translates text into English.
///
/// Readers pass the current chapter as [source]; paste-only entry points pass
/// an empty string. Successful results are cached per source text, so
/// re-opening the same passage is instant and works offline.
class TranslationSheet extends StatefulWidget {
  const TranslationSheet({
    super.key,
    required this.source,
    required this.cache,
    this.bookLanguage,
    this.onMessage,
  });

  /// Prefill for the source field (empty for paste-only entry points).
  final String source;

  /// Per-book cache; results are stored here on success.
  final TranslationCache cache;

  /// Language of the book, used as the default source language.
  final String? bookLanguage;

  final void Function(String)? onMessage;

  @override
  State<TranslationSheet> createState() => _TranslationSheetState();
}

class _TranslationSheetState extends State<TranslationSheet> {
  late final TextEditingController _source;
  TranslationSettingsStore? _store;
  String _sourceLanguage = 'auto';
  String? _result;
  String? _resultEngine;
  bool _cached = false;
  bool _busy = false;
  bool _sideBySide = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _source = TextEditingController(text: widget.source);
    _sourceLanguage = _pickDefaultSourceLanguage();
    unawaited(_openStore());
  }

  String _pickDefaultSourceLanguage() {
    final String? book = widget.bookLanguage?.toLowerCase();
    if (book != null && book.isNotEmpty && book != 'und') {
      return book;
    }
    return 'auto';
  }

  Future<void> _openStore() async {
    final TranslationSettingsStore store =
        await TranslationSettingsStore.open();
    if (!mounted) {
      return;
    }
    setState(() => _store = store);
    store.addListener(_onStoreChanged);
  }

  void _onStoreChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _store?.removeListener(_onStoreChanged);
    _source.dispose();
    super.dispose();
  }

  Future<void> _translate() async {
    final String text = _source.text.trim();
    if (text.isEmpty) {
      setState(() => _error = 'Nothing to translate — type or paste text.');
      return;
    }
    final TranslationSettings? settings = _store?.value;
    if (settings == null) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final TranslationEngine engine = engineFor(settings);
      final String result = await engine.translate(
        text: text,
        targetLanguage: 'en',
        sourceLanguage: _sourceLanguage == 'auto' ? null : _sourceLanguage,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _result = result;
        _resultEngine = engine.id;
        _cached = false;
        _busy = false;
      });
      await widget.cache.store(text, result, engine.id);
    } on TranslationException catch (error) {
      if (mounted) {
        setState(() {
          _error = error.message;
          _busy = false;
        });
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _error = 'Translation failed: $error';
          _busy = false;
        });
      }
    }
  }

  /// Show a previously cached result for the current source text, if any.
  void _lookupCache() {
    final CachedTranslation? hit = widget.cache.lookup(_source.text.trim());
    if (hit != null && hit.text.isNotEmpty && mounted) {
      setState(() {
        _result = hit.text;
        _resultEngine = hit.engine;
        _cached = true;
        _error = null;
      });
    }
  }

  List<String> _availableSourceLanguages() {
    final List<String> languages = <String>[..._sourceLanguages];
    final String? book = widget.bookLanguage?.toLowerCase();
    if (book != null &&
        book.isNotEmpty &&
        book != 'und' &&
        !languages.contains(book)) {
      languages.insert(0, book);
    }
    return languages;
  }

  @override
  Widget build(BuildContext context) {
    final TranslationSettings? settings = _store?.value;
    final TranslationEngineChoice effective =
        settings?.effectiveEngine() ?? TranslationEngineChoice.mymemory;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: DraggableScrollableSheet(
        initialChildSize: 0.75,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        expand: false,
        builder: (BuildContext context, ScrollController controller) =>
            _buildSheet(context, settings, effective, controller),
      ),
    );
  }

  Widget _buildSheet(
    BuildContext context,
    TranslationSettings? settings,
    TranslationEngineChoice effective,
    ScrollController controller,
  ) {
    final List<String> languages = _availableSourceLanguages();
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
          child: Row(
            children: <Widget>[
              const Icon(Icons.translate),
              const SizedBox(width: 8),
              Text(
                'Translate to English',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Spacer(),
              IconButton(
                tooltip: 'Translation settings',
                icon: const Icon(Icons.settings_outlined),
                onPressed: settings == null
                    ? null
                    : () => showModalBottomSheet<void>(
                        context: context,
                        isScrollControlled: true,
                        builder: (BuildContext context) =>
                            TranslationSettingsSheet(store: _store!),
                      ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: <Widget>[
              _EngineRow(effective: effective),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  const Text('Source:'),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButton<String>(
                      value: _sourceLanguage,
                      isExpanded: true,
                      isDense: true,
                      underline: const SizedBox.shrink(),
                      items: languages
                          .map(
                            (String code) => DropdownMenuItem<String>(
                              value: code,
                              child: Text(
                                code == 'auto'
                                    ? 'Auto-detect (Google only)'
                                    : code,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (String? value) =>
                          setState(() => _sourceLanguage = value ?? 'auto'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Chip(label: Text('English')),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _source,
                minLines: 3,
                maxLines: 8,
                decoration: const InputDecoration(
                  labelText: 'Text to translate',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (_) => _lookupCache(),
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: _busy ? null : _translate,
                    icon: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.play_arrow),
                    label: const Text('Translate'),
                  ),
                  const SizedBox(width: 8),
                  TextButton(
                    onPressed: _result == null
                        ? null
                        : () {
                            unawaited(
                              Clipboard.setData(ClipboardData(text: _result!)),
                            );
                            widget.onMessage?.call('Translation copied.');
                          },
                    child: const Text('Copy'),
                  ),
                  const Spacer(),
                  const Text('Side by side'),
                  Switch(
                    value: _sideBySide,
                    onChanged: (bool value) =>
                        setState(() => _sideBySide = value),
                  ),
                ],
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 8),
              if (_result != null)
                _buildResult(context)
              else
                Text(
                  widget.source.isEmpty
                      ? 'Paste text from a PDF or any source. Results are '
                            'cached per book, so re-opening is instant and '
                            'offline.'
                      : 'Press Translate. The result is cached for this '
                            'book.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildResult(BuildContext context) {
    final Widget header = Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        '${_cached ? 'cached' : 'engine'}: ${_resultEngine ?? ''}',
        style: Theme.of(context).textTheme.labelSmall,
      ),
    );
    final Widget translated = SelectableText(
      _result!,
      style: Theme.of(context).textTheme.bodyMedium,
    );
    if (!_sideBySide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[header, translated],
      );
    }
    final Widget original = SelectableText(
      _source.text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        header,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(child: original),
            const VerticalDivider(width: 16),
            Expanded(child: translated),
          ],
        ),
      ],
    );
  }
}

/// Row showing which engine will serve the request.
class _EngineRow extends StatelessWidget {
  const _EngineRow({required this.effective});

  final TranslationEngineChoice effective;

  @override
  Widget build(BuildContext context) {
    final (String label, IconData icon) = switch (effective) {
      TranslationEngineChoice.google =>
        ('Google Cloud (your key)', Icons.cloud_outlined),
      TranslationEngineChoice.mymemory =>
        ('Free engine (MyMemory, daily quota)', Icons.wifi_outlined),
      TranslationEngineChoice.auto => ('Auto', Icons.help_outline),
    };
    return Row(
      children: <Widget>[
        Icon(icon, size: 16),
        const SizedBox(width: 6),
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }
}
