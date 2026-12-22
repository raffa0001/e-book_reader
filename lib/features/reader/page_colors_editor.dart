import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'reader_settings.dart';

/// Picks the page colors for light mode and for dark mode: a preset, or any
/// paper and ink mixed with sliders. Each mode can be put back to its default.
class PageColorsEditor extends StatelessWidget {
  const PageColorsEditor({super.key, required this.store});

  final ReaderSettingsStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (BuildContext context, Widget? _) {
        final ReaderSettings settings = store.value;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _ModeColors(
              title: 'Page in light mode',
              value: settings.lightPage,
              fallback: ReaderSettings.defaults.lightPage,
              onChanged: (PageColors c) =>
                  unawaited(store.update(store.value.copyWith(lightPage: c))),
            ),
            const SizedBox(height: 12),
            _ModeColors(
              title: 'Page in dark mode',
              value: settings.darkPage,
              fallback: ReaderSettings.defaults.darkPage,
              onChanged: (PageColors c) =>
                  unawaited(store.update(store.value.copyWith(darkPage: c))),
            ),
          ],
        );
      },
    );
  }
}

class _ModeColors extends StatelessWidget {
  const _ModeColors({
    required this.title,
    required this.value,
    required this.fallback,
    required this.onChanged,
  });

  final String title;
  final PageColors value;
  final PageColors fallback;
  final ValueChanged<PageColors> onChanged;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(child: Text(title, style: theme.textTheme.titleSmall)),
            TextButton(
              onPressed: value == fallback ? null : () => onChanged(fallback),
              child: const Text('Reset to default'),
            ),
          ],
        ),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: <Widget>[
            for (final MapEntry<String, PageColors> preset
                in PageColors.presets.entries)
              _Swatch(
                name: preset.key,
                colors: preset.value,
                selected: preset.value == value,
                onTap: () => onChanged(preset.value),
              ),
          ],
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Mix your own'),
          children: <Widget>[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              color: value.background,
              child: Text(
                'The quick brown fox jumps over the lazy dog.',
                style: TextStyle(color: value.text, fontSize: 16),
              ),
            ),
            if (value.contrast < 4.5)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Low contrast: this text may be hard to read.',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            _ColorSliders(
              label: 'Paper',
              color: value.background,
              onChanged: (Color c) => onChanged(PageColors(c, value.text)),
            ),
            _ColorSliders(
              label: 'Text',
              color: value.text,
              onChanged: (Color c) =>
                  onChanged(PageColors(value.background, c)),
            ),
          ],
        ),
      ],
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.name,
    required this.colors,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final PageColors colors;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 56,
              height: 56,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: selected ? scheme.primary : scheme.outlineVariant,
                  width: selected ? 3 : 1,
                ),
              ),
              child: Text(
                'Aa',
                style: TextStyle(color: colors.text, fontSize: 18),
              ),
            ),
            Text(name, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

/// Hue, strength and brightness of one color.
class _ColorSliders extends StatefulWidget {
  const _ColorSliders({
    required this.label,
    required this.color,
    required this.onChanged,
  });

  final String label;
  final Color color;
  final ValueChanged<Color> onChanged;

  @override
  State<_ColorSliders> createState() => _ColorSlidersState();
}

class _ColorSlidersState extends State<_ColorSliders> {
  // Kept here because a grey or black color forgets its hue.
  late HSLColor _hsl = HSLColor.fromColor(widget.color);

  @override
  void didUpdateWidget(_ColorSliders old) {
    super.didUpdateWidget(old);
    if (widget.color != _hsl.toColor()) {
      _hsl = HSLColor.fromColor(widget.color);
    }
  }

  void _set(HSLColor value) {
    setState(() => _hsl = value);
    widget.onChanged(value.toColor());
  }

  Widget _row(
    String name,
    double value,
    double max,
    HSLColor Function(double) to,
  ) {
    return Row(
      children: <Widget>[
        SizedBox(width: 90, child: Text(name)),
        Expanded(
          child: Slider(value: value, max: max, onChanged: (v) => _set(to(v))),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        const SizedBox(height: 8),
        Text(widget.label, style: Theme.of(context).textTheme.labelLarge),
        _row('Hue', _hsl.hue, 360, _hsl.withHue),
        _row('Strength', _hsl.saturation, 1, _hsl.withSaturation),
        _row('Brightness', _hsl.lightness, 1, _hsl.withLightness),
      ],
    );
  }
}
