import 'dart:async';

import 'package:insider_game/game/models.dart';
import 'package:insider_game/services/transcription_client.dart';
import 'package:insider_game/services/voice_recorder.dart';

/// 録音の操作を記録するだけの録音機。ファイルは作らない。
class FakeVoiceRecorder implements VoiceRecorder {
  bool permissionGranted = true;

  /// `start` `stop` `pause` `resume` を呼ばれた順に残す。
  final events = <String>[];

  /// `stop` が返したパス。録音ごとに別のパスになる。
  final paths = <String>[];

  /// `stop` が返す、録音中の最大音量（dBFS）。既定は、ふつうに話した声の大きさ。
  double peakDbfs = -12;

  final _levels = StreamController<double>.broadcast();

  void emitLevel(double level) => _levels.add(level);

  @override
  Future<bool> requestPermission() async => permissionGranted;

  @override
  Future<void> start() async => events.add('start');

  @override
  Future<Recording> stop() async {
    events.add('stop');
    final path = '/fake/rec_${paths.length}.m4a';
    paths.add(path);
    return (path: path, peakDbfs: peakDbfs);
  }

  @override
  Future<void> pause() async => events.add('pause');

  @override
  Future<void> resume() async => events.add('resume');

  @override
  Stream<double> levels() => _levels.stream;
}

typedef TranscribeCall = ({List<Player> players, int master, String quizPath});

/// 呼び出しを記録し、`handler` が返した結果（または例外）をそのまま返す。
class FakeTranscriptionClient implements TranscriptionClient {
  FakeTranscriptionClient([this.handler]);

  Future<List<TranscriptSegment>> Function(TranscribeCall call)? handler;
  final calls = <TranscribeCall>[];

  @override
  Future<List<TranscriptSegment>> transcribe({
    required List<Player> players,
    required int master,
    required String quizPath,
  }) {
    final call = (players: players, master: master, quizPath: quizPath);
    calls.add(call);
    return (handler ?? (_) async => const <TranscriptSegment>[])(call);
  }
}
