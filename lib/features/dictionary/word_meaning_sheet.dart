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

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final DictionaryEntry? entry = await widget.service.lookup(
        widget.word,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _entry = entry;
        _loading = false;
        _error = entry == null ? 'No definition found for "${widget.word}".' : null;
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Lookup failed: $error';
        });
      }
    }
  }

  Future<void> _speak() async {
    try {
      await _narration.speak(widget.word, voice: TinyVocaVoice.f2, speed: 0.9);
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pronounce: $error')),
        );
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
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        widget.word,
                        style: theme.textTheme.titleLarge,
                      ),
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
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(
                                            color: theme.colorScheme.primary,
                                          ),
                                    ),
                                  ),
                                for (final String definition
                                    in meaning.definitions)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      '• $definition',
                                      style: theme.textTheme.bodyMedium,
                                    ),
                                  ),
                                for (final String example
                                    in meaning.examples.take(1))
                                  Padding(
                                    padding: const EdgeInsets.only(
                                      left: 16,
                                      top: 2,
                                    ),
                                    child: Text(
                                      '“$example”',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontStyle: FontStyle.italic,
                                            color: theme.colorScheme
                                                .onSurfaceVariant,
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
