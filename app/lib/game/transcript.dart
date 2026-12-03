import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/transcription_client.dart';
import '../services/voice_recorder.dart';
import 'models.dart';

/// 議論画面に出す、クイズの録音の文字起こしの状態。
sealed class TranscriptState {
  const TranscriptState();
}

final class TranscriptLoading extends TranscriptState {
  const TranscriptLoading();
}

final class TranscriptLoaded extends TranscriptState {
  const TranscriptLoaded(this.segments);
  final List<TranscriptSegment> segments;
}

/// 再試行できる。`error` が [TranscriptionException] なら、その説明をそのまま出せる。
final class TranscriptFailed extends TranscriptState {
  const TranscriptFailed(this.error);
  final Object error;
}

/// 録音に声が入っていなかったので、バックエンドへは送っていない。再試行しても同じ。
final class TranscriptSilent extends TranscriptState {
  const TranscriptSilent();
}

typedef _Request = ({List<Player> players, int master, String quizPath});

/// クイズの録音の文字起こし。クイズが終わったときに [start] され、
/// 失敗しても [retry] で同じファイルをもう一度送れる。
class TranscriptNotifier extends Notifier<TranscriptState> {
  _Request? _request;

  /// 古いゲームや前回の送信の応答が、いまの状態を上書きしないための世代番号。
  int _generation = 0;

  @override
  TranscriptState build() => const TranscriptLoading();

  /// 録音が無音なら、バックエンドを呼ばずに [TranscriptSilent] にする。
  void start({
    required List<Player> players,
    required int master,
    required Recording quiz,
  }) {
    if (isSilent(quiz)) {
      reset();
      state = const TranscriptSilent();
      return;
    }
    _request = (players: players, master: master, quizPath: quiz.path);
    _run();
  }

  void retry() {
    if (_request == null || state is! TranscriptFailed) return;
    _run();
  }

  void reset() {
    _generation++;
    _request = null;
    state = const TranscriptLoading();
  }

  Future<void> _run() async {
    final request = _request!;
    final generation = ++_generation;
    state = const TranscriptLoading();
    try {
      final segments = await ref
          .read(transcriptionClientProvider)
          .transcribe(
            players: request.players,
            master: request.master,
            quizPath: request.quizPath,
          );
      if (ref.mounted && generation == _generation) {
        state = TranscriptLoaded(segments);
      }
    } on Object catch (error) {
      if (ref.mounted && generation == _generation) {
        state = TranscriptFailed(error);
      }
    }
  }
}

final transcriptProvider =
    NotifierProvider<TranscriptNotifier, TranscriptState>(
      TranscriptNotifier.new,
    );
