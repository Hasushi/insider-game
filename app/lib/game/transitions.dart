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

/// インサイダー 1 人と庶民 N-1 人の役職を、ここで一度だけシャッフルする。
GameState startGame(GameState s, Random random) {
  if (s.phase is! SettingsPhase) return s;
  final roles = <Role>[
    Role.insider,
    for (var i = 1; i < s.settings.playerCount; i++) Role.common,
  ]..shuffle(random);
  return GameState(
    settings: s.settings,
    roles: roles,
    phase: const HandoffPhase(0),
  );
}

GameState finishHandoff(GameState s) {
  final phase = s.phase;
  if (phase is! HandoffPhase) return s;
  if (phase.isAllReady(s.settings)) {
    return s.copyWith(phase: const QuizPhase());
  }
  return s.copyWith(phase: RegisterPhase(phase.seat));
}

/// 席 0 ではお題も受け取る。ゲームマスターは役職を確認しないので受け渡しへ、
/// 参加者は役職の確認へ進む。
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
  final player = Player(
    name: trimmed,
    role: isMaster ? Role.master : s.roles[phase.seat - 1],
    voicePath: voicePath,
  );
  return s.copyWith(
    players: [...s.players, player],
    topic: isMaster ? cleanTopic : s.topic,
    phase: isMaster ? const HandoffPhase(1) : RevealPhase(phase.seat),
  );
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

GameState playAgain(GameState s) => newGame(s.settings);
