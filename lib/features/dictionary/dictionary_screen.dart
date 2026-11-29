import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../audio/tiny_voca/narration_controller.dart';
import '../audio/tiny_voca/synthesis.dart';
import 'dictionary_entry.dart';
import 'dictionary_service.dart';
import 'saved_words_store.dart';

/// English dictionary with saved words. Lookups use the free keyless API;
/// pronunciation uses the app's own tiny-voca voice, not the device TTS.
class DictionaryScreen extends StatefulWidget {
  const DictionaryScreen({
    super.key,
    required this.service,
    required this.saved,
  });

  final DictionaryService service;
  final SavedWordsStore saved;

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends State<DictionaryScreen> {
  final TextEditingController _query = TextEditingController();
  final NarrationController _narration = NarrationController();
  DictionaryEntry? _entry;
  Object? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    widget.saved.addListener(_onSavedChanged);
  }

  @override
  void dispose() {
    widget.saved.removeListener(_onSavedChanged);
    _query.dispose();
    _narration.dispose();
    super.dispose();
  }

  void _onSavedChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _lookup([String? word]) async {
    final String query = (word ?? _query.text).trim();
    if (query.isEmpty) return;
    if (word != null) _query.text = word;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final DictionaryEntry? entry = await widget.service.lookup(query);
      if (!mounted) return;
      setState(() {
        _entry = entry;
        _loading = false;
        if (entry == null) _error = 'No entry found for "$query".';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not look up "$query": $error';
      });
    }
  }

  Future<void> _speak(String word) async {
    try {
      await _narration.speak(word, voice: TinyVocaVoice.f2, speed: 0.9);
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not pronounce: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Dictionary')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          TextField(
            controller: _query,
            textInputAction: TextInputAction.search,
            onSubmitted: _lookup,
            decoration: InputDecoration(
              hintText: 'Look up a word',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: IconButton(
                tooltip: 'Look up',
                icon: const Icon(Icons.arrow_forward),
                onPressed: () => unawaited(_lookup()),
              ),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_error != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text('$_error', style: TextStyle(color: theme.colorScheme.error)),
              ),
            )
          else if (_entry != null)
            _EntryCard(
              entry: _entry!,
              saved: widget.saved.contains(_entry!.word),
              onSave: () => unawaited(widget.saved.toggle(_entry!.word)),
              onSpeak: () => unawaited(_speak(_entry!.word)),
            ),
          const SizedBox(height: 20),
          Text('Saved words', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (widget.saved.words.isEmpty)
            Text(
              'Tap the bookmark on a word to keep it here.',
              style: theme.textTheme.bodySmall,
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                for (final String word in widget.saved.words)
                  InputChip(
                    label: Text(word),
                    onPressed: () => unawaited(_lookup(word)),
                    onDeleted: () => unawaited(widget.saved.toggle(word)),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.entry,
    required this.saved,
    required this.onSave,
    required this.onSpeak,
  });

  final DictionaryEntry entry;
  final bool saved;
  final VoidCallback onSave;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(entry.word, style: theme.textTheme.headlineSmall),
                ),
                IconButton(
                  tooltip: 'Pronounce',
                  icon: const Icon(Icons.volume_up_outlined),
                  onPressed: onSpeak,
                ),
                IconButton(
                  tooltip: saved ? 'Remove saved word' : 'Save word',
                  icon: Icon(saved ? Icons.bookmark : Icons.bookmark_border),
                  onPressed: onSave,
                ),
              ],
            ),
            if (entry.phonetic != null && entry.phonetic!.isNotEmpty)
              Text(entry.phonetic!, style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            for (final DictionaryMeaning meaning in entry.meanings) ...<Widget>[
              if (meaning.partOfSpeech.isNotEmpty)
                Text(
                  meaning.partOfSpeech,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              for (final String definition in meaning.definitions)
                Padding(
                  padding: const EdgeInsets.only(top: 4, left: 8),
                  child: Text('• $definition'),
                ),
              for (final String example in meaning.examples.take(2))
                Padding(
                  padding: const EdgeInsets.only(top: 2, left: 16),
                  child: Text(
                    '“$example”',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}
