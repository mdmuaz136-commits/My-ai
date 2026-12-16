import 'package:flutter/material.dart';

import '../../../domain/audio/tts_service.dart';

/// ভাসমান মিনি-প্লেয়ার: Play/Pause/Stop, স্পিড (0.75x/1x/1.25x/1.5x),
/// আর সেনটেন্স-প্রগ্রেস (উদাহরণ: "3/24")। TtsService-এর state stream চালায়।
class TtsPlayerBar extends StatefulWidget {
  const TtsPlayerBar({
    super.key,
    required this.service,
    this.onDismiss,
  });

  final TtsService service;
  final VoidCallback? onDismiss;

  static const List<double> speeds = [0.75, 1.0, 1.25, 1.5];

  @override
  State<TtsPlayerBar> createState() => _TtsPlayerBarState();
}

class _TtsPlayerBarState extends State<TtsPlayerBar> {
  TtsPlaybackState _state =
      const TtsPlaybackState(totalSegments: 0, currentSegment: 0, speed: 1.0, playing: false);

  @override
  void initState() {
    super.initState();
    widget.service.stateStream.listen((s) {
      if (mounted) setState(() => _state = s);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final playing = _state.playing;
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: theme.colorScheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: playing ? 'Pause' : 'Play',
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Icon(
                playing ? Icons.pause_circle_filled : Icons.play_circle_fill,
                key: ValueKey(playing),
                size: 34,
                color: theme.colorScheme.primary,
              ),
            ),
            onPressed: () {
              if (playing) {
                widget.service.pause();
              } else {
                widget.service.resume();
              }
            },
          ),
          IconButton(
            tooltip: 'Stop & close',
            icon: const Icon(Icons.stop_circle_outlined, size: 26),
            onPressed: () async {
              await widget.service.stop();
              widget.onDismiss?.call();
            },
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Read aloud',
                  style: theme.textTheme.labelMedium,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  _state.totalSegments == 0
                      ? 'Ready'
                      : 'Sentence ${_state.currentSegment + 1} of ${_state.totalSegments}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.outline,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () {
              final i = TtsPlayerBar.speeds.indexOf(_state.speed);
              final next = TtsPlayerBar.speeds[
                  (i + 1) % TtsPlayerBar.speeds.length];
              widget.service.setSpeed(next);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Text(
                '${_state.speed}x',
                style: theme.textTheme.labelLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
