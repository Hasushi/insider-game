import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../game/controller.dart';
import '../game/models.dart';
import '../game/transcript.dart';
import '../services/transcription_client.dart';
import '../ui/layout.dart';
import '../ui/stopper.dart';
import '../ui/theme.dart';

/// 議論。文字起こしを待たずに、すぐカウントダウンが始まる。
class DiscussionScreen extends ConsumerStatefulWidget {
  const DiscussionScreen({super.key});

  @override
  ConsumerState<DiscussionScreen> createState() => _DiscussionScreenState();
}

class _DiscussionScreenState extends ConsumerState<DiscussionScreen> {
  late final Duration _limit = ref.read(gameProvider).settings.discussionLimit;
  late final Stopper _stopper = Stopper(onTick: _onTick);
  bool _timeUp = false;

  @override
  void initState() {
    super.initState();
    _stopper.start();
  }

  @override
  void dispose() {
    _stopper.dispose();
    super.dispose();
  }

  Duration get _remaining {
    final left = _limit - _stopper.elapsed;
    return left.isNegative ? Duration.zero : left;
  }

  void _onTick() {
    if (_remaining == Duration.zero) {
      _stopper.pause();
      setState(() => _timeUp = true);
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final low = _remaining <= const Duration(seconds: 30);

    return ScreenScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '議論：インサイダーはだれ？',
            textAlign: TextAlign.center,
            style: textTheme.titleLarge?.copyWith(
              color: accent,
              fontWeight: FontWeight.bold,
            ),
          ),
          Text(
            formatCountdown(_remaining),
            key: const Key('discussion-countdown'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 72,
              fontWeight: FontWeight.w900,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: low ? scheme.error : Colors.white,
            ),
          ),
          if (_timeUp)
            Card(
              color: scheme.errorContainer,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  '時間です。\nインサイダーだと思う人を\n一斉に指差してください',
                  key: const Key('time-up'),
                  textAlign: TextAlign.center,
                  style: textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: scheme.onErrorContainer,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          const Expanded(child: _TranscriptSection()),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: ref.read(gameProvider.notifier).showResult,
            child: const Text('結果を見る'),
          ),
        ],
      ),
    );
  }
}

class _TranscriptSection extends ConsumerStatefulWidget {
  const _TranscriptSection();

  @override
  ConsumerState<_TranscriptSection> createState() => _TranscriptSectionState();
}

class _TranscriptSectionState extends ConsumerState<_TranscriptSection> {
  /// 絞り込み中の話者（`players` の添字）。null はすべて。
  int? _filter;

  @override
  Widget build(BuildContext context) {
    final transcript = ref.watch(transcriptProvider);
    final textTheme = Theme.of(context).textTheme;

    return switch (transcript) {
      TranscriptLoaded(:final segments) => _loaded(context, segments),
      TranscriptFailed(:final error) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              error is TranscriptionException ? error.message : '文字起こしに失敗しました',
              key: const Key('transcript-error'),
              textAlign: TextAlign.center,
              style: textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: ref.read(transcriptProvider.notifier).retry,
              child: const Text('再試行'),
            ),
          ],
        ),
      ),
      // 送っていないので、再試行しても結果は変わらない。ボタンは出さない。
      TranscriptSilent() => Center(
        child: Text(
          '録音に声が入っていませんでした',
          key: const Key('transcript-silent'),
          textAlign: TextAlign.center,
          style: textTheme.titleMedium,
        ),
      ),
      TranscriptLoading() => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              '文字起こし中…（1〜2分かかります）',
              textAlign: TextAlign.center,
              style: textTheme.titleMedium,
            ),
          ],
        ),
      ),
    };
  }

  Widget _loaded(BuildContext context, List<TranscriptSegment> segments) {
    final players = ref.watch(gameProvider.select((s) => s.players));
    final shown = _filter == null
        ? segments
        : segments.where((s) => s.speaker == _filter).toList();

    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 最大 10 人でも全員のチップが見えるよう、横にスクロールさせずに折り返す。
          // 画面が小さく、名前が長いときだけは、チップが場所を取りすぎて
          // 発言の一覧が消えないよう、高さを半分までにして縦にスクロールさせる。
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: box.maxHeight / 2),
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilterChip(
                    label: const Text('すべて'),
                    selected: _filter == null,
                    onSelected: (_) => setState(() => _filter = null),
                  ),
                  for (var i = 0; i < players.length; i++)
                    FilterChip(
                      label: Text(players[i].name),
                      selected: _filter == i,
                      selectedColor: playerColor(i),
                      labelStyle: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: _filter == i ? Colors.black : playerColor(i),
                      ),
                      onSelected: (_) => setState(() => _filter = i),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: shown.isEmpty
                ? Center(
                    child: Text(
                      '発言が見つかりませんでした',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  )
                : ListView.separated(
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) =>
                        _SegmentRow(segment: shown[i], players: players),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SegmentRow extends StatelessWidget {
  const _SegmentRow({required this.segment, required this.players});

  final TranscriptSegment segment;
  final List<Player> players;

  @override
  Widget build(BuildContext context) {
    final speaker = segment.speaker;
    final name = speaker == null ? '不明' : players[speaker].name;
    final color = speaker == null ? Colors.white54 : playerColor(speaker);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 64,
            child: Text(
              formatClock(segment.offset),
              style: const TextStyle(
                fontSize: 18,
                color: Colors.white70,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
                Text(segment.text, style: const TextStyle(fontSize: 22)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
