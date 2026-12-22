import 'package:material_ui/material_ui.dart';

import 'reader_settings.dart';

/// Bottom sheet shared by both readers. `isEpub` picks the relevant controls.
class ReaderSettingsSheet extends StatelessWidget {
  const ReaderSettingsSheet({
    super.key,
    required this.store,
    required this.isEpub,
  });

  final ReaderSettingsStore store;
  final bool isEpub;

  Future<void> _set(ReaderSettings value) => store.update(value);

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ReaderSettings settings = store.value;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.4,
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text('Reading settings', style: theme.textTheme.titleLarge),
            const SizedBox(height: 20),
            if (isEpub) ...<Widget>[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Page-fold reader (experimental)'),
                subtitle: const Text(
                  'Real page turning with the next page visible. '
                  'No selection or read-aloud yet. Reopen the book to apply.',
                ),
                value: settings.curlReader,
                onChanged: (bool v) => _set(settings.copyWith(curlReader: v)),
              ),
              _Label('Layout'),
              SegmentedButton<EpubLayout>(
                segments: const <ButtonSegment<EpubLayout>>[
                  ButtonSegment(
                    value: EpubLayout.paginated,
                    label: Text('Pages'),
                    icon: Icon(Icons.auto_stories_outlined),
                  ),
                  ButtonSegment(
                    value: EpubLayout.scroll,
                    label: Text('Scroll'),
                    icon: Icon(Icons.swipe_vertical),
                  ),
                ],
                selected: <EpubLayout>{settings.epubLayout},
                onSelectionChanged: (Set<EpubLayout> selected) =>
                    _set(settings.copyWith(epubLayout: selected.first)),
              ),
              const SizedBox(height: 12),
              _Label('Page columns'),
              SegmentedButton<PageColumns>(
                segments: const <ButtonSegment<PageColumns>>[
                  ButtonSegment(value: PageColumns.one, label: Text('1 page')),
                  ButtonSegment(value: PageColumns.two, label: Text('2 pages')),
                ],
                selected: <PageColumns>{settings.columns},
                onSelectionChanged: (Set<PageColumns> selected) =>
                    _set(settings.copyWith(columns: selected.first)),
              ),
              const SizedBox(height: 12),
              _Label('Text size: ${settings.fontScale.toStringAsFixed(1)}×'),
              Slider(
                value: settings.fontScale,
                min: 0.7,
                max: 2.0,
                divisions: 13,
                label: '${settings.fontScale.toStringAsFixed(1)}×',
                onChanged: (double value) =>
                    _set(settings.copyWith(fontScale: value)),
              ),
              const SizedBox(height: 4),
              _Label('Speech speed: ${settings.ttsSpeed.toStringAsFixed(1)}×'),
              Slider(
                value: settings.ttsSpeed,
                min: 0.5,
                max: 1.5,
                divisions: 10,
                label: '${settings.ttsSpeed.toStringAsFixed(1)}×',
                onChanged: (double value) =>
                    _set(settings.copyWith(ttsSpeed: value)),
              ),
              const SizedBox(height: 12),
            ] else ...<Widget>[
              _Label('PDF view'),
              SegmentedButton<PdfLayout>(
                segments: const <ButtonSegment<PdfLayout>>[
                  ButtonSegment(
                    value: PdfLayout.pages,
                    label: Text('Pages'),
                    icon: Icon(Icons.description_outlined),
                  ),
                  ButtonSegment(
                    value: PdfLayout.continuous,
                    label: Text('Continuous'),
                    icon: Icon(Icons.swipe_vertical),
                  ),
                ],
                selected: <PdfLayout>{settings.pdfLayout},
                onSelectionChanged: (Set<PdfLayout> selected) =>
                    _set(settings.copyWith(pdfLayout: selected.first)),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                title: const Text('Two pages side by side'),
                subtitle: const Text('Landscape spread; swipe to turn both'),
                value: settings.twoPages,
                onChanged: (bool value) =>
                    _set(settings.copyWith(twoPages: value)),
              ),
              const SizedBox(height: 8),
            ],
            _Label('Theme'),
            SegmentedButton<ReaderTheme>(
              segments: const <ButtonSegment<ReaderTheme>>[
                ButtonSegment(value: ReaderTheme.system, label: Text('Auto')),
                ButtonSegment(value: ReaderTheme.light, label: Text('Light')),
                ButtonSegment(value: ReaderTheme.sepia, label: Text('Sepia')),
                ButtonSegment(value: ReaderTheme.dark, label: Text('Dark')),
              ],
              selected: <ReaderTheme>{settings.theme},
              onSelectionChanged: (Set<ReaderTheme> selected) =>
                  _set(settings.copyWith(theme: selected.first)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }
}
