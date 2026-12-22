import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../audio/tiny_voca/narration_controller.dart';
import '../audio/tiny_voca/synthesis.dart';
import 'dictionary_entry.dart';
import 'dictionary_service.dart';

/// Bottom sheet with the meaning of a word selected inside the reader:
/// part-of-speech blocks, definitions, examples and pronunciation through
/// tiny-voca. Mirrors the dictionary screen's lookup + speak path so both
/// entry points stay consistent.
class WordMeaningSheet extends StatefulWidget {
  const WordMeaningSheet({
    super.key,
    required this.word,
    required this.service,
  });

  final String word;
  final DictionaryService service;

  @override
  State<WordMeaningSheet> createState() => _WordMeaningSheetState();
}

class _WordMeaningSheetState extends State<WordMeaningSheet> {
  final NarrationController _narration = NarrationController();
  DictionaryEntry? _entry;
  String? _error;
  bool _loading = true;

  /// The distinct words of the selection; more than one shows a picker.
  late final List<String> _words;
  late String _word;

  @override
  void initState() {
    super.initState();
    final Set<String> seen = <String>{};
    _words = <String>[
      for (final String part in widget.word.split(RegExp(r'[\s\u2014]+')))
        if (DictionaryService.clean(part).isNotEmpty &&
            seen.add(DictionaryService.clean(part)))
          DictionaryService.clean(part),
    ];
    _word = _words.isEmpty ? widget.word : _words.first;
    unawaited(_load());
  }

  void _pick(String word) {
    if (word == _word) {
      return;
    }
    setState(() {
      _word = word;
      _entry = null;
      _error = null;
      _loading = true;
    });
    unawaited(_load());
  }

  Future<void> _load() async {
    final String word = _word;
    try {
      final DictionaryEntry? entry = await widget.service.lookup(word);
      // A slow answer for a word no longer picked is dropped.
      if (!mounted || word != _word) {
        return;
      }
      setState(() {
        _entry = entry;
        _loading = false;
        _error = entry == null
            ? 'No definition found for "$word".'
            : null;
      });
    } on Object {
      if (mounted && word == _word) {
        setState(() {
          _loading = false;
          _error =
              'Could not reach the dictionary. Check the internet connection '
              'and try again.';
        });
      }
    }
  }

  Future<void> _speak() async {
    try {
      await _narration.speak(_word, voice: TinyVocaVoice.f2, speed: 0.9);
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not pronounce: $error')));
      }
    }
  }

  @override
  void dispose() {
    _narration.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (_words.length > 1)
              // Capped and scrollable, so a long selection leaves room for
              // the definition.
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 96),
                child: SingleChildScrollView(
                  child: Wrap(
                    spacing: 6,
                    children: <Widget>[
                      for (final String word in _words)
                        ChoiceChip(
                          label: Text(word),
                          selected: word == _word,
                          onSelected: (_) => _pick(word),
                        ),
                    ],
                  ),
                ),
              ),
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(_word, style: theme.textTheme.titleLarge),
                      if (_entry?.phonetic?.isNotEmpty ?? false)
                        Text(
                          _entry!.phonetic!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Pronounce',
                  icon: const Icon(Icons.volume_up_outlined),
                  onPressed: () => unawaited(_speak()),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Flexible(
              child: _loading
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  : _error != null
                  ? Text(_error!, style: theme.textTheme.bodyMedium)
                  : SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          for (final DictionaryMeaning meaning
                              in _entry!.meanings) ...<Widget>[
                            if (meaning.partOfSpeech.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  meaning.partOfSpeech,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ),
                            for (final String definition in meaning.definitions)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  '• $definition',
                                  style: theme.textTheme.bodyMedium,
                                ),
                              ),
                            for (final String example in meaning.examples.take(
                              1,
                            ))
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 16,
                                  top: 2,
                                ),
                                child: Text(
                                  '“$example”',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontStyle: FontStyle.italic,
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
