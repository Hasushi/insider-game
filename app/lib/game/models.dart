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

/// 登録済みの参加者。名前と点呼音声は、何ゲーム遊んでも変わらない。
/// 役職はゲームごとに変わるので持たない（`GameState.roleOf`）。
class Player {
  const Player({required this.name, required this.voicePath});

  final String name;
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

/// 席は、このゲームでスマホが回る順番。席 0 がゲームマスターで、席 1..N は
/// ゲームマスターの次の人から登録順に並ぶ（`GameState.playerAt`）。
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

/// 登録済みのゲームマスターがお題だけを決める画面。同じメンバーで続けるときに使う。
final class TopicPhase extends GamePhase {
  const TopicPhase();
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
    this.players = const [],
    this.masterIndex = 0,
    this.insiderIndex = 1,
    this.topic = '',
    this.phase = const SettingsPhase(),
    this.quizAudioPath,
  }) : assert(masterIndex != insiderIndex, 'ゲームマスターはインサイダーにならない');

  final GameSettings settings;

  /// 登録順。1 ゲーム目はゲームマスター、次に席順に並び、そのあとは
  /// 何ゲーム遊んでも並びも内容も変わらない。登録が終わるまでは短い。
  final List<Player> players;

  /// このゲームのゲームマスターとインサイダー（`players` の添字）。
  /// 役職は 2 つの添字から決まるので、ゲームマスターが 2 人いたり
  /// 役職のない人がいたりする状態は作れない。
  final int masterIndex;
  final int insiderIndex;
  final String topic;
  final GamePhase phase;
  final String? quizAudioPath;

  /// ゲームマスターを含む全員の人数。
  int get memberCount => settings.playerCount + 1;

  Role roleOf(int index) => index == masterIndex
      ? Role.master
      : index == insiderIndex
      ? Role.insider
      : Role.common;

  /// 席 `seat` の人の `players` の添字。席 0 はゲームマスター。
  int playerIndexAt(int seat) => (masterIndex + seat) % memberCount;

  /// 席 `seat` の人。登録がまだなら null。
  Player? playerAt(int seat) {
    final index = playerIndexAt(seat);
    return index < players.length ? players[index] : null;
  }

  GameState copyWith({
    GameSettings? settings,
    List<Player>? players,
    String? topic,
    GamePhase? phase,
    String? quizAudioPath,
  }) => GameState(
    settings: settings ?? this.settings,
    players: players ?? this.players,
    masterIndex: masterIndex,
    insiderIndex: insiderIndex,
    topic: topic ?? this.topic,
    phase: phase ?? this.phase,
    quizAudioPath: quizAudioPath ?? this.quizAudioPath,
  );
}

/// 受け渡し画面で使う、席の呼び名。
String seatLabel(int seat) => seat == 0 ? 'ゲームマスター' : '$seat人目のプレイヤー';
