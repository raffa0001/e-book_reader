import 'dart:async';

// Readium defines its own EpubLayout; ours is a UI preference with the same
// name, so hide the plugin type in this file.
import 'package:flutter_readium/flutter_readium.dart' hide EpubLayout;
import 'package:material_ui/material_ui.dart';

import '../audio/tiny_voca/narration_controller.dart';
import '../audio/tiny_voca/synthesis.dart';
import 'language_names.dart';
import 'tiny_voca_sheet.dart';

/// The two speech engines offered by the reader. They are deliberately kept
/// behind one button: the phone's engine covers every book language, while
/// tiny-voca provides genuinely distinct voices in English.
enum ReadAloudEngine { system, onDevice }

/// Single "Read aloud" sheet. Switching engines stops the previous one so two
/// narrations can never run at once.
class ReadAloudSheet extends StatefulWidget {
  const ReadAloudSheet({
    super.key,
    required this.initialVoices,
    required this.loadVoices,
    required this.bookLanguage,
    required this.voiceId,
    required this.systemSpeed,
    required this.follow,
    required this.systemEnabled,
    required this.systemState,
    required this.stateStream,
    required this.onPlay,
    required this.onPause,
    required this.onResume,
    required this.onStopSystem,
    required this.onPrevious,
    required this.onNext,
    required this.onSelectVoice,
    required this.onSystemSpeedChanged,
    required this.onFollowChanged,
    required this.autoAdvance,
    required this.onAutoAdvanceChanged,
    required this.narration,
    required this.text,
    required this.tinyVoice,
    required this.tinySpeed,
    required this.onTinyVoiceChanged,
    required this.onTinySpeedChanged,
    required this.onError,
  });

  final List<ReaderTTSVoice> initialVoices;
  final Future<List<ReaderTTSVoice>> Function() loadVoices;
  final String? bookLanguage;
  final String? voiceId;
  final double systemSpeed;
  final bool follow;
  final bool systemEnabled;
  final TimebasedState systemState;
  final Stream<ReadiumTimebasedState> stateStream;
  final Future<void> Function() onPlay;
  final Future<void> Function() onPause;
  final Future<void> Function() onResume;
  final Future<void> Function() onStopSystem;
  final Future<void> Function() onPrevious;
  final Future<void> Function() onNext;
  final Future<void> Function(ReaderTTSVoice voice) onSelectVoice;
  final Future<void> Function(double speed) onSystemSpeedChanged;
  final Future<void> Function(bool follow) onFollowChanged;

  /// On-device narration finishing a page turns to the next and keeps
  /// reading; persisted in [ReaderSettings.narrationAutoAdvance].
  final bool autoAdvance;
  final void Function(bool) onAutoAdvanceChanged;

  final NarrationController narration;
  final String text;
  final TinyVocaVoice tinyVoice;
  final double tinySpeed;
  final Future<void> Function(TinyVocaVoice voice) onTinyVoiceChanged;
  final Future<void> Function(double speed) onTinySpeedChanged;
  final void Function(String message) onError;

  @override
  State<ReadAloudSheet> createState() => _ReadAloudSheetState();
}

class _ReadAloudSheetState extends State<ReadAloudSheet> {
  // On-device (tiny-voca) voices are the default engine and the left segment;
  // phone voices are the fallback on the right.
  ReadAloudEngine _engine = ReadAloudEngine.onDevice;

  void _switchEngine(ReadAloudEngine engine) {
    if (engine == _engine) {
      return;
    }
    setState(() => _engine = engine);
    if (engine == ReadAloudEngine.system) {
      unawaited(widget.narration.stop());
    } else {
      unawaited(widget.onStopSystem());
    }
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.86,
          child: Column(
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
              Text('Read aloud', style: theme.textTheme.titleLarge),
              const SizedBox(height: 6),
              Text(
                'Choose a voice, then press Play. Reading starts at your '
                'current position.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              SegmentedButton<ReadAloudEngine>(
                segments: const <ButtonSegment<ReadAloudEngine>>[
                  ButtonSegment<ReadAloudEngine>(
                    value: ReadAloudEngine.onDevice,
                    icon: Icon(Icons.auto_awesome_outlined),
                    label: Text('On-device voices'),
                  ),
                  ButtonSegment<ReadAloudEngine>(
                    value: ReadAloudEngine.system,
                    icon: Icon(Icons.volume_up_outlined),
                    label: Text('Phone voices'),
                  ),
                ],
                selected: <ReadAloudEngine>{_engine},
                onSelectionChanged: (Set<ReadAloudEngine> selection) {
                  if (selection.isNotEmpty) {
                    _switchEngine(selection.first);
                  }
                },
              ),
              if (_engine != ReadAloudEngine.system)
                SwitchListTile(
                  value: widget.autoAdvance,
                  onChanged: widget.onAutoAdvanceChanged,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Auto-advance page'),
                  subtitle: const Text(
                    'When the voice finishes a page, turn to the next one '
                    'and keep reading.',
                  ),
                ),
              const SizedBox(height: 12),
              Expanded(
                child: _engine == ReadAloudEngine.system
                    ? _SystemVoiceControls(
                        initialVoices: widget.initialVoices,
                        loadVoices: widget.loadVoices,
                        bookLanguage: widget.bookLanguage,
                        voiceId: widget.voiceId,
                        speed: widget.systemSpeed,
                        follow: widget.follow,
                        enabled: widget.systemEnabled,
                        state: widget.systemState,
                        stateStream: widget.stateStream,
                        onPlay: widget.onPlay,
                        onPause: widget.onPause,
                        onResume: widget.onResume,
                        onStop: widget.onStopSystem,
                        onPrevious: widget.onPrevious,
                        onNext: widget.onNext,
                        onSelectVoice: widget.onSelectVoice,
                        onSpeedChanged: widget.onSystemSpeedChanged,
                        onFollowChanged: widget.onFollowChanged,
                        onError: widget.onError,
                      )
                    : OnDeviceVoiceControls(
                        controller: widget.narration,
                        text: widget.text,
                        voice: widget.tinyVoice,
                        speed: widget.tinySpeed,
                        onVoiceChanged: widget.onTinyVoiceChanged,
                        onSpeedChanged: widget.onTinySpeedChanged,
                        onError: widget.onError,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SystemVoiceControls extends StatefulWidget {
  const _SystemVoiceControls({
    required this.initialVoices,
    required this.loadVoices,
    required this.bookLanguage,
    required this.voiceId,
    required this.speed,
    required this.follow,
    required this.enabled,
    required this.state,
    required this.stateStream,
    required this.onPlay,
    required this.onPause,
    required this.onResume,
    required this.onStop,
    required this.onPrevious,
    required this.onNext,
    required this.onSelectVoice,
    required this.onSpeedChanged,
    required this.onFollowChanged,
    required this.onError,
  });

  final List<ReaderTTSVoice> initialVoices;
  final Future<List<ReaderTTSVoice>> Function() loadVoices;
  final String? bookLanguage;
  final String? voiceId;
  final double speed;
  final bool follow;
  final bool enabled;
  final TimebasedState state;
  final Stream<ReadiumTimebasedState> stateStream;
  final Future<void> Function() onPlay;
  final Future<void> Function() onPause;
  final Future<void> Function() onResume;
  final Future<void> Function() onStop;
  final Future<void> Function() onPrevious;
  final Future<void> Function() onNext;
  final Future<void> Function(ReaderTTSVoice voice) onSelectVoice;
  final Future<void> Function(double speed) onSpeedChanged;
  final Future<void> Function(bool follow) onFollowChanged;
  final void Function(String message) onError;

  @override
  State<_SystemVoiceControls> createState() => _SystemVoiceControlsState();
}

class _SystemVoiceControlsState extends State<_SystemVoiceControls> {
  late TimebasedState _state = widget.state;
  late bool _enabled = widget.enabled;
  late String? _voiceId = widget.voiceId;
  late double _speed = widget.speed;
  late bool _follow = widget.follow;
  late List<ReaderTTSVoice> _voices = widget.initialVoices;
  late bool _loadingVoices = widget.initialVoices.isEmpty;
  bool _busy = false;
  StreamSubscription<ReadiumTimebasedState>? _subscription;

  @override
  void initState() {
    super.initState();
    if (_loadingVoices) {
      unawaited(_refreshVoices());
    }
    _subscription = widget.stateStream.listen((ReadiumTimebasedState event) {
      // Ignore loading so it does not override the optimistic playing state,
      // and skip duplicates to avoid rebuilding the voice list on every event.
      if (!mounted ||
          event.state == TimebasedState.loading ||
          event.state == _state) {
        return;
      }
      setState(() => _state = event.state);
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _refreshVoices() async {
    final List<ReaderTTSVoice> voices = await widget.loadVoices();
    if (!mounted) {
      return;
    }
    setState(() {
      _voices = voices;
      _loadingVoices = false;
    });
  }

  Future<void> _run(
    Future<void> Function() action, {
    TimebasedState? state,
    bool? enabled,
  }) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        if (state != null) {
          _state = state;
        }
        if (enabled != null) {
          _enabled = enabled;
        }
      });
    } on Object catch (error) {
      if (mounted) {
        setState(() => _busy = false);
      }
      widget.onError('$error');
    }
  }

  Future<void> _playPause() async {
    if (_state == TimebasedState.playing) {
      await _run(widget.onPause, state: TimebasedState.paused);
    } else if (_state == TimebasedState.paused && _enabled) {
      await _run(widget.onResume, state: TimebasedState.playing);
    } else {
      await _run(widget.onPlay, state: TimebasedState.playing, enabled: true);
    }
  }

  Future<void> _changeSpeed(double value) async {
    setState(() => _speed = value);
    try {
      await widget.onSpeedChanged(value);
    } on Object catch (error) {
      widget.onError('$error');
    }
  }

  Future<void> _changeFollow(bool value) async {
    setState(() => _follow = value);
    try {
      await widget.onFollowChanged(value);
    } on Object catch (error) {
      widget.onError('$error');
    }
  }

  Future<void> _pickVoice(ReaderTTSVoice voice) => _run(() async {
    await widget.onSelectVoice(voice);
    if (mounted) {
      setState(() => _voiceId = voice.identifier);
    }
  });

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool playing = _state == TimebasedState.playing;
    final bool paused = _state == TimebasedState.paused && _enabled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: <Widget>[
            IconButton(
              tooltip: 'Previous sentence',
              icon: const Icon(Icons.skip_previous),
              onPressed: _busy ? null : () => unawaited(_run(widget.onPrevious)),
            ),
            FilledButton.icon(
              onPressed: _busy ? null : () => unawaited(_playPause()),
              icon: Icon(playing ? Icons.pause : Icons.play_arrow),
              label: Text(playing ? 'Pause' : (paused ? 'Resume' : 'Play')),
            ),
            IconButton(
              tooltip: 'Next sentence',
              icon: const Icon(Icons.skip_next),
              onPressed: _busy ? null : () => unawaited(_run(widget.onNext)),
            ),
            IconButton(
              tooltip: 'Stop speech',
              icon: const Icon(Icons.stop_circle_outlined),
              onPressed: _busy || !_enabled
                  ? null
                  : () => unawaited(
                      _run(widget.onStop,
                          state: TimebasedState.none, enabled: false),
                    ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Speech speed: ${_speed.toStringAsFixed(1)}×',
          style: theme.textTheme.labelLarge,
        ),
        Slider(
          value: _speed,
          min: 0.5,
          max: 1.5,
          divisions: 10,
          label: '${_speed.toStringAsFixed(1)}×',
          onChanged: _changeSpeed,
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Follow narration'),
          subtitle: const Text('Scroll the page along with the voice'),
          value: _follow,
          onChanged: (bool value) => unawaited(_changeFollow(value)),
        ),
        const SizedBox(height: 8),
        Text('Voice and language', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        if (widget.bookLanguage != null)
          Text(
            'Book language: ${languageDisplayName(widget.bookLanguage!)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        const SizedBox(height: 8),
        Expanded(
          child: _loadingVoices
              ? const Center(child: CircularProgressIndicator())
              : _voices.isEmpty
              ? const Center(
                  child: Text(
                    'No speech voices found. Playback will use the system '
                    'default voice.',
                    textAlign: TextAlign.center,
                  ),
                )
              // Lazy list: only visible rows are built, so scrolling many
              // voices does not stall speech playback.
              : ListView.builder(
                  itemCount: _voices.length,
                  itemBuilder: (BuildContext context, int index) {
                    final ReaderTTSVoice voice = _voices[index];
                    return ListTile(
                      title: Text(languageDisplayName(voice.language)),
                      subtitle: Text(
                        '${voice.name} · '
                        '${voice.networkRequired ? 'needs internet' : 'offline'}',
                      ),
                      trailing: _voiceId == voice.identifier
                          ? Icon(
                              Icons.check,
                              color: theme.colorScheme.primary,
                            )
                          : null,
                      onTap: _busy
                          ? null
                          : () => unawaited(_pickVoice(voice)),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
