enum Role { master, insider, common }

class GameSettings {
  const GameSettings({
    this.playerCount = 4,
    this.quizLimit = const Duration(minutes: 5),
    this.discussionLimit = const Duration(minutes: 3),
  });

  static const minPlayers = 3;
  static const maxPlayers = 9;
  static const minMinutes = 1;
  static const maxMinutes = 10;

  /// ゲームマスターを除いた参加人数。
  final int playerCount;
  final Duration quizLimit;
  final Duration discussionLimit;

  GameSettings copyWith({
    int? playerCount,
    Duration? quizLimit,
    Duration? discussionLimit,
  }) => GameSettings(
    playerCount: playerCount ?? this.playerCount,
    quizLimit: quizLimit ?? this.quizLimit,
    discussionLimit: discussionLimit ?? this.discussionLimit,
  );
}

class Player {
  const Player({
    required this.name,
    required this.role,
    required this.voicePath,
  });

  final String name;
  final Role role;
  final String voicePath;
}

class TranscriptSegment {
  const TranscriptSegment({
    required this.speaker,
    required this.offset,
    required this.text,
  });

  /// `GameState.players` の添字。判別できなかった発言は null。
  final int? speaker;
  final Duration offset;
  final String text;
}

/// 席 0 がゲームマスター、席 1..N が参加者。
sealed class GamePhase {
  const GamePhase();
}

final class SettingsPhase extends GamePhase {
  const SettingsPhase();
}

/// `seat` が `playerCount + 1` のときは、全員の登録が終わったあとの
/// 「テーブルの真ん中に置く」受け渡し。
final class HandoffPhase extends GamePhase {
  const HandoffPhase(this.seat);
  final int seat;

  bool isAllReady(GameSettings settings) => seat > settings.playerCount;

  @override
  bool operator ==(Object other) => other is HandoffPhase && other.seat == seat;

  @override
  int get hashCode => Object.hash(HandoffPhase, seat);
}

final class RegisterPhase extends GamePhase {
  const RegisterPhase(this.seat);
  final int seat;

  @override
  bool operator ==(Object other) =>
      other is RegisterPhase && other.seat == seat;

  @override
  int get hashCode => Object.hash(RegisterPhase, seat);
}

final class RevealPhase extends GamePhase {
  const RevealPhase(this.seat);
  final int seat;

  @override
  bool operator ==(Object other) => other is RevealPhase && other.seat == seat;

  @override
  int get hashCode => Object.hash(RevealPhase, seat);
}

final class QuizPhase extends GamePhase {
  const QuizPhase();
}

final class DiscussionPhase extends GamePhase {
  const DiscussionPhase();
}

final class ResultPhase extends GamePhase {
  const ResultPhase({required this.solved});
  final bool solved;

  @override
  bool operator ==(Object other) =>
      other is ResultPhase && other.solved == solved;

  @override
  int get hashCode => Object.hash(ResultPhase, solved);
}

class GameState {
  const GameState({
    required this.settings,
    this.roles = const [],
    this.topic = '',
    this.players = const [],
    this.phase = const SettingsPhase(),
    this.quizAudioPath,
  });

  final GameSettings settings;

  /// ゲーム開始時に一度だけシャッフルした、ゲームマスターを除く N 人分の役職。
  /// 席 i の役職は `roles[i - 1]`。
  final List<Role> roles;
  final String topic;

  /// 添字 0 がゲームマスターで、そのあとは席順。
  final List<Player> players;
  final GamePhase phase;
  final String? quizAudioPath;

  Player get insider => players.firstWhere((p) => p.role == Role.insider);

  GameState copyWith({
    GameSettings? settings,
    List<Role>? roles,
    String? topic,
    List<Player>? players,
    GamePhase? phase,
    String? quizAudioPath,
  }) => GameState(
    settings: settings ?? this.settings,
    roles: roles ?? this.roles,
    topic: topic ?? this.topic,
    players: players ?? this.players,
    phase: phase ?? this.phase,
    quizAudioPath: quizAudioPath ?? this.quizAudioPath,
  );
}

/// 受け渡し画面で使う、席の呼び名。
String seatLabel(int seat) => seat == 0 ? 'ゲームマスター' : '$seat人目のプレイヤー';
