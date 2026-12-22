import 'package:material_ui/material_ui.dart';

import '../audio/tiny_voca/narration_controller.dart';

/// Compact read-aloud player docked under the page: what is being said,
/// sentence skip, play/pause, voice settings and close. The page stays
/// visible above it.
class NarrationBar extends StatelessWidget {
  const NarrationBar({
    super.key,
    required this.status,
    required this.words,
    required this.current,
    required this.onPlayPause,
    required this.onPrevious,
    required this.onNext,
    required this.onSettings,
    required this.onClose,
    this.loading = false,
  });

  /// The voice itself is still loading (before anything can be played).
  final bool loading;

  final NarrationStatus status;
  final List<SpokenWord> words;

  /// Index into [words] of the word being spoken, or -1.
  final int current;

  final VoidCallback onPlayPause;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onSettings;
  final VoidCallback onClose;

  /// Words shown around the spoken one. The window moves in whole steps so
  /// the line holds still while the highlight travels along it.
  static const int _window = 12;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final bool preparing = loading || status == NarrationStatus.preparing;
    final bool playing = status == NarrationStatus.playing;
    final bool ready = !preparing && status == NarrationStatus.idle;
    final bool speaking = playing || status == NarrationStatus.paused;
    final int from = current < 0 ? 0 : current - current % _window;
    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              height: 24,
              child: preparing
                  ? Text(
                      loading ? 'Loading the voice…' : 'Preparing this page…',
                    )
                  : ready
                  ? const Text('Press play to read this page')
                  : Text.rich(
                      TextSpan(
                        children: <InlineSpan>[
                          for (
                            int i = from;
                            i < words.length && i < from + _window;
                            i++
                          )
                            TextSpan(
                              text: '${words[i].text} ',
                              style: i == current
                                  ? TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: theme.colorScheme.primary,
                                    )
                                  : null,
                            ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                IconButton(
                  tooltip: 'Voices and speed',
                  icon: const Icon(Icons.tune_outlined),
                  onPressed: onSettings,
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Previous sentence',
                  icon: const Icon(Icons.skip_previous),
                  onPressed: speaking ? onPrevious : null,
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: playing ? 'Pause' : 'Play',
                  iconSize: 32,
                  icon: preparing
                      ? const SizedBox.square(
                          dimension: 32,
                          child: CircularProgressIndicator(strokeWidth: 3),
                        )
                      : Icon(playing ? Icons.pause : Icons.play_arrow),
                  onPressed: preparing ? null : onPlayPause,
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Next sentence',
                  icon: const Icon(Icons.skip_next),
                  onPressed: speaking ? onNext : null,
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Stop reading',
                  icon: const Icon(Icons.close),
                  onPressed: onClose,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
