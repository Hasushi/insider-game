import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/transcription_client.dart';
import 'models.dart';

typedef _Request = ({List<Player> players, String quizPath});

/// クイズの録音の文字起こし。クイズが終わったときに [start] され、
/// 失敗しても [retry] で同じファイルをもう一度送れる。
class TranscriptNotifier extends Notifier<AsyncValue<List<TranscriptSegment>>> {
  _Request? _request;

  /// 古いゲームや前回の送信の応答が、いまの状態を上書きしないための世代番号。
  int _generation = 0;

  @override
  AsyncValue<List<TranscriptSegment>> build() => const AsyncLoading();

  void start({required List<Player> players, required String quizPath}) {
    _request = (players: players, quizPath: quizPath);
    _run();
  }

  void retry() {
    if (_request == null || state.isLoading) return;
    _run();
  }

  void reset() {
    _generation++;
    _request = null;
    state = const AsyncLoading();
  }

  Future<void> _run() async {
    final request = _request!;
    final generation = ++_generation;
    state = const AsyncLoading();
    try {
      final segments = await ref
          .read(transcriptionClientProvider)
          .transcribe(players: request.players, quizPath: request.quizPath);
      if (ref.mounted && generation == _generation) {
        state = AsyncData(segments);
      }
    } on Object catch (error, stackTrace) {
      if (ref.mounted && generation == _generation) {
        state = AsyncError(error, stackTrace);
      }
    }
  }
}

final transcriptProvider =
    NotifierProvider<TranscriptNotifier, AsyncValue<List<TranscriptSegment>>>(
      TranscriptNotifier.new,
    );
