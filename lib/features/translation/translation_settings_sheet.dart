import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'translation_engines.dart';
import 'translation_settings.dart';

/// Settings for the translation engines: which one serves requests and the
/// Google Cloud API key (with instructions, because getting one is a
/// five-minute console visit, not a five-second paste).
class TranslationSettingsSheet extends StatefulWidget {
  const TranslationSettingsSheet({super.key, required this.store});

  final TranslationSettingsStore store;

  @override
  State<TranslationSettingsSheet> createState() =>
      _TranslationSettingsSheetState();
}

class _TranslationSettingsSheetState extends State<TranslationSettingsSheet> {
  late final TextEditingController _key;
  late TranslationEngineChoice _choice;
  bool _obscure = true;
  bool _busy = false;
  String? _testResult;
  String? _testError;

  @override
  void initState() {
    super.initState();
    _key = TextEditingController(
      text: widget.store.value.googleApiKey ?? '',
    );
    _choice = widget.store.value.engine;
  }

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _update({TranslationEngineChoice? engine, String? apiKey}) async {
    await widget.store.update(
      widget.store.value.copyWith(engine: engine, googleApiKey: apiKey),
    );
  }

  Future<void> _test() async {
    final String apiKey = _key.text.trim();
    if (apiKey.isEmpty) {
      setState(() => _testError = 'Add a key first.');
      return;
    }
    setState(() {
      _busy = true;
      _testResult = null;
      _testError = null;
    });
    try {
      final String result = await GoogleCloudEngine(
        apiKey,
      ).translate(text: 'This is a test.', targetLanguage: 'en');
      if (mounted) {
        setState(() => _testResult = result);
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _testError = '$error');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.settings_outlined),
                  const SizedBox(width: 8),
                  Text(
                    'Translation settings',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            RadioGroup<TranslationEngineChoice>(
              groupValue: _choice,
              onChanged: (TranslationEngineChoice? value) {
                if (value == null) {
                  return;
                }
                setState(() => _choice = value);
                unawaited(_update(engine: value));
              },
              child: Column(
                children: <Widget>[
                  RadioListTile<TranslationEngineChoice>(
                    value: TranslationEngineChoice.auto,
                    title: const Text('Auto'),
                    subtitle: const Text(
                      'Google Cloud when a key is configured, otherwise the '
                      'free engine.',
                    ),
                  ),
                  RadioListTile<TranslationEngineChoice>(
                    value: TranslationEngineChoice.google,
                    title: const Text('Google Cloud'),
                    subtitle: const Text(
                      'Best quality, auto-detect, 500k characters/month free.',
                    ),
                  ),
                  RadioListTile<TranslationEngineChoice>(
                    value: TranslationEngineChoice.mymemory,
                    title: const Text('Free engine (MyMemory)'),
                    subtitle: const Text(
                      'No key, small daily quota, no auto-detect.',
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                controller: _key,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: 'Google Cloud API key',
                  border: const OutlineInputBorder(),
                  isDense: true,
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                    ),
                    onPressed: () => setState(() => _obscure = !_obscure),
                  ),
                ),
                onChanged: (String value) =>
                    unawaited(_update(apiKey: value.trim())),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: ExpansionTile(
                title: const Text('How to get a Google Cloud key'),
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.only(left: 16, bottom: 8),
                    child: Text(
                      '1. Open console.cloud.google.com and create a project '
                      '(any name).\n'
                      '2. APIs & Services → Enable APIs and Services → '
                      'search "Cloud Translation API" → Enable.\n'
                      '3. APIs & Services → Credentials → Create '
                      'Credentials → API key.\n'
                      '4. Copy the key and paste it above. Keep it private; '
                      'it is stored only on this device.\n'
                      'Free tier: 500,000 characters per month.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Row(
                children: <Widget>[
                  FilledButton(
                    onPressed: _busy ? null : _test,
                    child: const Text('Test key'),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _testError != null
                        ? Text(
                            _testError!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          )
                        : _testResult != null
                            ? Text('Test result: $_testResult')
                            : const Text(
                                'Translates "This is a test." to check the '
                                'key.',
                              ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
