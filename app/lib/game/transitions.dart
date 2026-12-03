import 'dart:math';

import 'models.dart';

const maxNameLength = 20;

enum NameError { empty, tooLong, duplicate }

/// 名前の検証。前後の空白は除いてから、1 文字以上 20 文字以下で、
/// `taken` にない名前だけを通す。
NameError? validateName(String raw, Iterable<String> taken) {
  final name = raw.trim();
  if (name.isEmpty) return NameError.empty;
  if (name.runes.length > maxNameLength) return NameError.tooLong;
  if (taken.contains(name)) return NameError.duplicate;
  return null;
}

// 以下の遷移は、いまのフェーズに合わない呼び出しや不正な入力では
// 状態をそのまま返す。ボタンの連打で二度呼ばれても進みすぎない。

GameState newGame(GameSettings settings) => GameState(settings: settings);

GameState updateSettings(GameState s, GameSettings settings) {
  if (s.phase is! SettingsPhase) return s;
  return s.copyWith(settings: settings);
}

/// インサイダーを、ゲームマスター以外の全員から同じ確率で 1 人選ぶ。
int _pickInsider(int masterIndex, int memberCount, Random random) {
  final pick = random.nextInt(memberCount - 1);
  return pick < masterIndex ? pick : pick + 1;
}

/// 1 ゲーム目。最初に登録する人（添字 0）がゲームマスターで、
/// インサイダーはここで一度だけ決める。
GameState startGame(GameState s, Random random) {
  if (s.phase is! SettingsPhase) return s;
  return GameState(
    settings: s.settings,
    insiderIndex: _pickInsider(0, s.settings.playerCount + 1, random),
    phase: const HandoffPhase(0),
  );
}

/// 次に画面に出す人が登録済みかどうかで、登録（1 ゲーム目）か、
/// 役職の確認（同じメンバーの 2 ゲーム目以降は、ゲームマスターならお題だけ）に進む。
GameState finishHandoff(GameState s) {
  final phase = s.phase;
  if (phase is! HandoffPhase) return s;
  if (phase.isAllReady(s.settings)) {
    return s.copyWith(phase: const QuizPhase());
  }
  if (s.playerAt(phase.seat) == null) {
    return s.copyWith(phase: RegisterPhase(phase.seat));
  }
  return s.copyWith(
    phase: phase.seat == 0 ? const TopicPhase() : RevealPhase(phase.seat),
  );
}

/// 席 0 ではお題も受け取る。ゲームマスターは役職を確認しないので受け渡しへ、
/// 参加者は役職の確認へ進む。1 ゲーム目だけの遷移で、席 0 から順に登録される。
GameState registerPlayer(
  GameState s, {
  required String name,
  required String voicePath,
  String? topic,
}) {
  final phase = s.phase;
  if (phase is! RegisterPhase) return s;
  final trimmed = name.trim();
  if (validateName(trimmed, s.players.map((p) => p.name)) != null) return s;
  final isMaster = phase.seat == 0;
  final cleanTopic = topic?.trim() ?? '';
  if (isMaster && cleanTopic.isEmpty) return s;
  return s.copyWith(
    players: [
      ...s.players,
      Player(name: trimmed, voicePath: voicePath),
    ],
    topic: isMaster ? cleanTopic : s.topic,
    phase: isMaster ? const HandoffPhase(1) : RevealPhase(phase.seat),
  );
}

/// 2 ゲーム目以降、登録済みのゲームマスターが今回のお題を決める。
GameState setTopic(GameState s, String topic) {
  if (s.phase is! TopicPhase) return s;
  final clean = topic.trim();
  if (clean.isEmpty) return s;
  return s.copyWith(topic: clean, phase: const HandoffPhase(1));
}

GameState finishReveal(GameState s) {
  final phase = s.phase;
  if (phase is! RevealPhase) return s;
  return s.copyWith(phase: HandoffPhase(phase.seat + 1));
}

GameState quizSolved(GameState s, String quizAudioPath) {
  if (s.phase is! QuizPhase) return s;
  return s.copyWith(
    phase: const DiscussionPhase(),
    quizAudioPath: quizAudioPath,
  );
}

GameState quizTimedOut(GameState s) {
  if (s.phase is! QuizPhase) return s;
  return s.copyWith(phase: const ResultPhase(solved: false));
}

GameState showResult(GameState s) {
  if (s.phase is! DiscussionPhase) return s;
  return s.copyWith(phase: const ResultPhase(solved: true));
}

/// 同じメンバーで次のゲーム。ゲームマスターは登録順で次の人（最後の人の次は最初の人）、
/// インサイダーは新しく選び直す。名前、点呼音声、並び順はそのまま。
/// お題と前のゲームの録音は引き継がない。
GameState nextRound(GameState s, Random random) {
  if (s.phase is! ResultPhase) return s;
  final master = (s.masterIndex + 1) % s.memberCount;
  return GameState(
    settings: s.settings,
    players: s.players,
    masterIndex: master,
    insiderIndex: _pickInsider(master, s.memberCount, random),
    phase: const HandoffPhase(0),
  );
}

/// メンバーを変える。設定だけ残して、登録をすべてやり直す。
GameState changeMembers(GameState s) {
  if (s.phase is! ResultPhase) return s;
  return newGame(s.settings);
}
