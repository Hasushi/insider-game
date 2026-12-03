import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/voice_recorder.dart';
import 'models.dart';
import 'transcript.dart';
import 'transitions.dart' as t;

/// 画面がゲームの状態を変える唯一の入口。遷移そのものは `transitions.dart` の純関数。
class GameController extends Notifier<GameState> {
  final _random = Random();

  @override
  GameState build() => t.newGame(const GameSettings());

  void updateSettings(GameSettings settings) =>
      state = t.updateSettings(state, settings);

  void start() => state = t.startGame(state, _random);

  void finishHandoff() => state = t.finishHandoff(state);

  void register({
    required String name,
    required String voicePath,
    String? topic,
  }) => state = t.registerPlayer(
    state,
    name: name,
    voicePath: voicePath,
    topic: topic,
  );

  void setTopic(String topic) => state = t.setTopic(state, topic);

  void finishReveal() => state = t.finishReveal(state);

  /// 正解が出たら議論へ進み、同時に録音の文字起こしを始める。
  void quizSolved(Recording quiz) {
    final next = t.quizSolved(state, quiz.path);
    if (identical(next, state)) return;
    state = next;
    ref
        .read(transcriptProvider.notifier)
        .start(players: next.players, master: next.masterIndex, quiz: quiz);
  }

  void quizTimedOut() => state = t.quizTimedOut(state);

  void showResult() => state = t.showResult(state);

  /// 同じメンバーで次のゲーム。
  void nextRound() => _startOver(t.nextRound(state, _random));

  void changeMembers() => _startOver(t.changeMembers(state));

  /// 結果のあとの 2 通りの始め直しは、どちらも前のゲームの文字起こしを捨てる。
  void _startOver(GameState next) {
    if (identical(next, state)) return;
    state = next;
    ref.read(transcriptProvider.notifier).reset();
  }
}

final gameProvider = NotifierProvider<GameController, GameState>(
  GameController.new,
);
