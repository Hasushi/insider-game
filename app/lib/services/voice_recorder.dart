import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

/// 点呼音声とクイズ本編の録音。ファイルの置き場は実装が決め、`stop` が返す。
abstract interface class VoiceRecorder {
  /// マイクの許可を確認し、まだなら求める。許可されたら true。
  Future<bool> requestPermission();
  Future<void> start();

  /// 録音を止め、録音ファイルのパスを返す。
  Future<String> stop();
  Future<void> pause();
  Future<void> resume();

  /// 録音中の音量。0 から 1。
  Stream<double> levels();
}

class RecordVoiceRecorder implements VoiceRecorder {
  final _recorder = AudioRecorder();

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
  }

  @override
  Future<String> stop() async {
    final path = await _recorder.stop();
    if (path == null) throw StateError('録音ファイルが作られませんでした');
    return path;
  }

  @override
  Future<void> pause() => _recorder.pause();

  @override
  Future<void> resume() => _recorder.resume();

  @override
  Stream<double> levels() => _recorder
      .onAmplitudeChanged(const Duration(milliseconds: 100))
      // dBFS（0 が最大、小さいほど静か）を、会話の音量が収まる -50..0 で 0..1 にする。
      .map((a) => ((a.current + 50) / 50).clamp(0.0, 1.0));

  Future<void> dispose() => _recorder.dispose();
}

final voiceRecorderProvider = Provider<VoiceRecorder>((ref) {
  final recorder = RecordVoiceRecorder();
  ref.onDispose(recorder.dispose);
  return recorder;
});
