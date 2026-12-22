import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../audio/tiny_voca/narration_controller.dart';
import '../audio/tiny_voca/synthesis.dart';

/// Controls for the app's own tiny-voca voices. Embedded in the unified read
/// aloud sheet; speech starts only when the user presses Play.
class OnDeviceVoiceControls extends StatefulWidget {
  const OnDeviceVoiceControls({
    super.key,
    required this.controller,
    required this.text,
    required this.voice,
    required this.speed,
    required this.onVoiceChanged,
    required this.onSpeedChanged,
    required this.onError,
  });

  final NarrationController controller;
  final String text;
  final TinyVocaVoice voice;
  final double speed;
  final Future<void> Function(TinyVocaVoice voice) onVoiceChanged;
  final Future<void> Function(double speed) onSpeedChanged;
  final void Function(String message) onError;

  @override
  State<OnDeviceVoiceControls> createState() => _OnDeviceVoiceControlsState();
}

class _OnDeviceVoiceControlsState extends State<OnDeviceVoiceControls> {
  final ScrollController _highlightScroll = ScrollController();
  late TinyVocaVoice _voice = widget.voice;
  late double _speed = widget.speed;

  @override
  void dispose() {
    _highlightScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    // Scrollable: the sheet's on-device area is height-bounded and the
    // controls + highlight strip must never overflow on small surfaces.
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
        Text(
          'tiny-voca runs entirely on this device, with two real voices '
          'independent of the phone\'s speech packs.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            widget.text.isEmpty ? 'No text at the current page.' : widget.text,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: 12),
        Text('Voice', style: theme.textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: <Widget>[
            for (final TinyVocaVoice voice in TinyVocaVoice.values)
              ChoiceChip(
                label: Text('${voice.label} · ${voice.code}'),
                selected: voice == _voice,
                onSelected: (_) async {
                  final bool wasPlaying =
                      widget.controller.state.value.status ==
                      NarrationStatus.playing;
                  setState(() => _voice = voice);
                  await widget.onVoiceChanged(voice);
                  if (wasPlaying && mounted) {
                    await _play();
                  }
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text('Speed', style: theme.textTheme.labelLarge),
        Slider(
          value: _speed,
          min: 0.7,
          max: 1.5,
          divisions: 8,
          label: '${_speed.toStringAsFixed(1)}×',
          onChanged: (double value) async {
            setState(() => _speed = value);
            await widget.onSpeedChanged(value);
          },
        ),
        ValueListenableBuilder<NarrationSnapshot>(
          valueListenable: widget.controller.state,
          builder: (
            BuildContext context,
            NarrationSnapshot snapshot,
            Widget? child,
          ) {
            if (snapshot.error != null) {
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  '${snapshot.error}',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              );
            }
            return const SizedBox(height: 4);
          },
        ),
        ValueListenableBuilder<NarrationSnapshot>(
          valueListenable: widget.controller.state,
          builder: (
            BuildContext context,
            NarrationSnapshot snapshot,
            Widget? child,
          ) {
            final bool playing = snapshot.status == NarrationStatus.playing;
            final bool paused = snapshot.status == NarrationStatus.paused;
            final bool busy = snapshot.status == NarrationStatus.preparing;
            final bool canSkip = !busy && snapshot.words.isNotEmpty;
            return Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: <Widget>[
                IconButton(
                  tooltip: 'Previous sentence',
                  icon: const Icon(Icons.skip_previous),
                  onPressed: canSkip
                      ? () => unawaited(widget.controller.skipSentence(-1))
                      : null,
                ),
                IconButton(
                  tooltip: 'Play from the current page',
                  icon: const Icon(Icons.play_arrow),
                  onPressed: widget.text.isEmpty || busy
                      ? null
                      : () => unawaited(_play()),
                ),
                IconButton(
                  tooltip: 'Pause',
                  icon: const Icon(Icons.pause),
                  onPressed: !playing
                      ? null
                      : () => unawaited(widget.controller.pause()),
                ),
                IconButton(
                  tooltip: 'Resume',
                  icon: const Icon(Icons.play_arrow_rounded),
                  onPressed: !paused
                      ? null
                      : () => unawaited(widget.controller.resume()),
                ),
                IconButton(
                  tooltip: 'Stop',
                  icon: const Icon(Icons.stop),
                  onPressed: snapshot.status == NarrationStatus.idle
                      ? null
                      : () => unawaited(widget.controller.stop()),
                ),
                IconButton(
                  tooltip: 'Next sentence',
                  icon: const Icon(Icons.skip_next),
                  onPressed: canSkip
                      ? () => unawaited(widget.controller.skipSentence(1))
                      : null,
                ),
              ],
            );
          },
        ),
        ValueListenableBuilder<NarrationSnapshot>(
          valueListenable: widget.controller.state,
          builder: (
            BuildContext context,
            NarrationSnapshot snapshot,
            Widget? child,
          ) {
            if (snapshot.words.isEmpty) {
              return const SizedBox.shrink();
            }
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (_highlightScroll.hasClients &&
                  snapshot.current >= 0 &&
                  snapshot.current < snapshot.words.length) {
                final double target = (snapshot.current * 56.0) -
                    (_highlightScroll.position.viewportDimension / 2) +
                    28;
                _highlightScroll.animateTo(
                  target.clamp(
                    0.0,
                    _highlightScroll.position.maxScrollExtent,
                  ),
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                );
              }
            });
            return SizedBox(
              height: 112,
              child: ListView.builder(
                controller: _highlightScroll,
                scrollDirection: Axis.horizontal,
                itemCount: snapshot.words.length,
                itemBuilder: (BuildContext context, int index) {
                  final SpokenWord word = snapshot.words[index];
                  final bool current = index == snapshot.current;
                  return SizedBox(
                    width: 112,
                    child: Card(
                      color: current
                          ? theme.colorScheme.primaryContainer
                          : theme.colorScheme.surfaceContainerLowest,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            word.text,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: current
                                ? theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onPrimaryContainer,
                                    fontWeight: FontWeight.bold,
                                  )
                                : theme.textTheme.bodyMedium,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
        ],
      ),
    );
  }

  Future<void> _play() async {
    try {
      await widget.controller.speak(
        widget.text,
        voice: _voice,
        speed: _speed,
      );
    } on Object catch (error) {
      widget.onError('$error');
    }
  }
}
