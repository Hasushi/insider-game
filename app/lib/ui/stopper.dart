import 'dart:async';

/// 一時停止できる経過時間の計測。`Timer.tick` から経過を求めるので、
/// 画面が重くてタイマーが遅れても時間が遅れない。
class Stopper {
  Stopper({
    required this.onTick,
    this.interval = const Duration(milliseconds: 100),
  });

  final void Function() onTick;
  final Duration interval;

  Duration _banked = Duration.zero;
  Timer? _timer;

  bool get running => _timer != null;

  Duration get elapsed =>
      _timer == null ? _banked : _banked + interval * _timer!.tick;

  void start() {
    if (_timer != null) return;
    _timer = Timer.periodic(interval, (_) => onTick());
  }

  void pause() {
    _banked = elapsed;
    _timer?.cancel();
    _timer = null;
  }

  void reset() {
    pause();
    _banked = Duration.zero;
  }

  void dispose() => _timer?.cancel();
}

/// カウントダウン用の `mm:ss`。端数は切り上げる（残り 4.2 秒は「00:05」）。
String formatCountdown(Duration remaining) {
  final seconds = (remaining.inMilliseconds / 1000).ceil().clamp(
    0,
    99 * 60 + 59,
  );
  return formatClock(Duration(seconds: seconds));
}

/// `mm:ss`（経過時間用。端数は切り捨て）。
String formatClock(Duration d) {
  final minutes = d.inMinutes.toString().padLeft(2, '0');
  final seconds = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$minutes:$seconds';
}
