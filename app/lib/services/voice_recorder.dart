import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// 録音の最大音量（dBFS）がこれより小さいと、声が入っていないものとみなす。
/// 経験則の値なので、点呼音声では警告を出すだけにして、進行は止めない。
const silenceThresholdDbfs = -40.0;

/// 録音ファイルのパスと、録音中の最大音量。0 dBFS が最大で、小さいほど静か。
typedef Recording = ({String path, double peakDbfs});

bool isSilent(Recording recording) => recording.peakDbfs < silenceThresholdDbfs;

/// 点呼音声とクイズ本編の録音。ファイルの置き場は実装が決め、`stop` が返す。
abstract interface class VoiceRecorder {
  /// マイクの許可を確認し、まだなら求める。許可されたら true。
  Future<bool> requestPermission();
  Future<void> start();

  /// 録音を止め、録音ファイルのパスと、録音中の最大音量を返す。
  /// 一時停止をはさんでも、`start` からの全体の最大値になる。
  Future<Recording> stop();
  Future<void> pause();
  Future<void> resume();

  /// 録音中の音量のメーター用。0 から 1。
  Stream<double> levels();
}

class RecordVoiceRecorder implements VoiceRecorder {
  final _recorder = AudioRecorder();
  StreamSubscription<Amplitude>? _peakSub;
  double _peak = double.negativeInfinity;

  static const _amplitudeInterval = Duration(milliseconds: 100);

  static const _config = RecordConfig(
    encoder: AudioEncoder.aacLc,
    sampleRate: 16000,
    numChannels: 1,
    bitRate: 32000,
  );

  @override
  Future<bool> requestPermission() => _recorder.hasPermission();

  @override
  Future<void> start() async {
    final dir = await getTemporaryDirectory();
    final path = '${dir.path}/rec_${DateTime.now().microsecondsSinceEpoch}.m4a';
    await _recorder.start(_config, path: path);
    _peak = double.negativeInfinity;
    unawaited(_peakSub?.cancel());
    _peakSub = _recorder
        .onAmplitudeChanged(_amplitudeInterval)
        .listen((a) => _peak = max(_peak, a.current));
  }

  @override
  Future<Recording> stop() async {
    await _peakSub?.cancel();
    _peakSub = null;
    final path = await _recorder.stop();
    if (path == null) throw StateError('録音ファイルが作られませんでした');
    return (path: path, peakDbfs: _peak);
  }

  @override
  Future<void> pause() => _recorder.pause();

  @override
  Future<void> resume() => _recorder.resume();

  @override
  Stream<double> levels() => _recorder
      .onAmplitudeChanged(_amplitudeInterval)
      // dBFS（0 が最大、小さいほど静か）を、会話の音量が収まる -50..0 で 0..1 にする。
      .map((a) => ((a.current + 50) / 50).clamp(0.0, 1.0));

  Future<void> dispose() async {
    await _peakSub?.cancel();
    await _recorder.dispose();
  }
}

final voiceRecorderProvider = Provider<VoiceRecorder>((ref) {
  final recorder = RecordVoiceRecorder();
  ref.onDispose(recorder.dispose);
  return recorder;
});
