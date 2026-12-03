import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../game/controller.dart';
import '../services/voice_recorder.dart';
import '../ui/layout.dart';
import '../ui/stopper.dart';
import '../ui/theme.dart';

/// 一時停止と 正解が出た！ の間の余白。誤って押さないための間隔で、32 を下回らない。
const _buttonGap = 40.0;

/// クイズ。お題はここには出さない（全員に見える画面なので）。
/// カウントダウンと録音は、スタート・一時停止・再開を同時に行う。
class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({super.key});

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  late final VoiceRecorder _recorder = ref.read(voiceRecorderProvider);
  late final Duration _limit = ref.read(gameProvider).settings.quizLimit;
  late final Stopper _stopper = Stopper(onTick: _onTick);

  bool _started = false;
  bool _paused = false;
  bool _busy = false;
  String? _notice;

  @override
  void dispose() {
    _stopper.dispose();
    super.dispose();
  }

  Duration get _remaining {
    final left = _limit - _stopper.elapsed;
    return left.isNegative ? Duration.zero : left;
  }

  Future<void> _start() async {
    if (_busy) return;
    _busy = true;
    try {
      if (!await _recorder.requestPermission()) {
        _setNotice('マイクの許可が必要です。許可ダイアログで「許可」を選ぶか、端末の設定からこのアプリのマイクを許可してください');
        return;
      }
      await _recorder.start();
    } on Object {
      _setNotice('録音を始められませんでした。もう一度試してください');
      return;
    } finally {
      _busy = false;
    }
    if (!mounted) return;
    _stopper.start();
    setState(() {
      _started = true;
      _notice = null;
    });
  }

  void _onTick() {
    if (_remaining == Duration.zero) {
      _finish(solved: false);
    } else {
      setState(() {});
    }
  }

  Future<void> _togglePause() async {
    if (_busy) return;
    _busy = true;
    try {
      if (_paused) {
        await _recorder.resume();
        _stopper.start();
      } else {
        _stopper.pause();
        await _recorder.pause();
      }
      if (mounted) setState(() => _paused = !_paused);
    } on Object {
      _setNotice('録音の一時停止と再開に失敗しました');
    } finally {
      _busy = false;
    }
  }

  Future<void> _finish({required bool solved}) async {
    if (_busy) return;
    _busy = true;
    _stopper.pause();
    final controller = ref.read(gameProvider.notifier);
    try {
      final recording = await _recorder.stop();
      if (solved) {
        controller.quizSolved(recording);
      } else {
        controller.quizTimedOut();
      }
    } on Object {
      if (!solved) {
        // 負けが決まっているので、録音を保存できなくても結果へ進む。
        controller.quizTimedOut();
      } else {
        _busy = false;
        _setNotice('録音を保存できませんでした。もう一度「正解が出た！」を押してください');
      }
    }
  }

  void _setNotice(String message) {
    if (mounted) setState(() => _notice = message);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final low = _started && _remaining <= const Duration(seconds: 30);

    return ScreenScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'クイズ',
            textAlign: TextAlign.center,
            style: textTheme.headlineMedium?.copyWith(
              color: accent,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'ゲームマスターに「はい」「いいえ」で\n答えられる質問をして、お題を当てよう',
            textAlign: TextAlign.center,
            style: textTheme.titleMedium,
          ),
          Expanded(
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  formatCountdown(_remaining),
                  key: const Key('quiz-countdown'),
                  style: TextStyle(
                    fontSize: 120,
                    fontWeight: FontWeight.w900,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: low ? scheme.error : Colors.white,
                  ),
                ),
              ),
            ),
          ),
          // スタート前も同じ高さを空けておき、押した瞬間にカウントダウンが動かないようにする。
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: SizedBox(
              height: 32,
              child: _started
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _paused
                              ? Icons.pause_circle
                              : Icons.fiber_manual_record,
                          color: _paused ? Colors.white70 : scheme.error,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _paused ? '一時停止中（録音も止まっています）' : '録音中',
                          style: textTheme.titleMedium,
                        ),
                      ],
                    )
                  : null,
            ),
          ),
          if (_notice case final notice?)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                notice,
                key: const Key('notice'),
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.error, fontSize: 18),
              ),
            ),
          if (!_started)
            FilledButton(onPressed: _start, child: const Text('スタート'))
          else ...[
            OutlinedButton(
              onPressed: _togglePause,
              child: Text(_paused ? '再開' : '一時停止'),
            ),
            // 一時停止のつもりで 正解が出た！ を押してクイズを終えてしまわないよう、広く空ける。
            const SizedBox(height: _buttonGap),
            FilledButton(
              onPressed: () => _finish(solved: true),
              child: const Text('正解が出た！'),
            ),
          ],
        ],
      ),
    );
  }
}
