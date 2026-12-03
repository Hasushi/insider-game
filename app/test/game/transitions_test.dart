import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:insider_game/game/models.dart';
import 'package:insider_game/game/transitions.dart';

GameState started(int n, {int seed = 1}) =>
    startGame(newGame(GameSettings(playerCount: n)), Random(seed));

/// 開始直後から、全員の登録と最後の受け渡しを終えてクイズ画面になるまで進める。
GameState registerEveryone(GameState s) {
  final n = s.settings.playerCount;
  s = finishHandoff(s);
  s = registerPlayer(s, name: 'GM', voicePath: 'v0.m4a', topic: 'ラーメン');
  for (var seat = 1; seat <= n; seat++) {
    s = finishHandoff(s);
    s = registerPlayer(s, name: 'P$seat', voicePath: 'v$seat.m4a');
    s = finishReveal(s);
  }
  return finishHandoff(s);
}

/// 2 ゲーム目以降。登録は飛ばして、お題の入力、役職の確認、全員の準備までを進める。
/// 通ったフェーズも返す。
({GameState state, List<GamePhase> phases}) playSameMembersRound(
  GameState s, {
  String topic = '寿司',
}) {
  final phases = <GamePhase>[];
  void step(GameState Function(GameState) f) {
    phases.add(s.phase);
    s = f(s);
  }

  step(finishHandoff);
  step((s) => setTopic(s, topic));
  for (var seat = 1; seat <= s.settings.playerCount; seat++) {
    step(finishHandoff);
    step(finishReveal);
  }
  step(finishHandoff);
  return (state: s, phases: phases);
}

/// 1 ゲーム目を終えて結果画面になった状態。
GameState finishedRound(int n, {int seed = 1}) =>
    quizTimedOut(registerEveryone(started(n, seed: seed)));

/// 結果画面から `rounds` 回続けて、同じメンバーで次のゲームをクイズ画面まで進める。
GameState playRounds(GameState s, int rounds, {int seed = 1}) {
  final random = Random(seed);
  for (var i = 0; i < rounds; i++) {
    s = nextRound(s, random);
    s = quizTimedOut(playSameMembersRound(s).state);
  }
  return s;
}

/// 役職ごとの人数。
Map<Role, int> roleCounts(GameState s) {
  final counts = <Role, int>{};
  for (var i = 0; i < s.memberCount; i++) {
    counts.update(s.roleOf(i), (c) => c + 1, ifAbsent: () => 1);
  }
  return counts;
}

void main() {
  group('役職', () {
    for (var n = GameSettings.minPlayers; n <= GameSettings.maxPlayers; n++) {
      test('参加者 $n 人のとき、ゲームマスターとインサイダーは 1 人ずつで残りは庶民', () {
        for (var seed = 0; seed < 20; seed++) {
          final s = started(n, seed: seed);
          expect(s.masterIndex, 0, reason: '1 ゲーム目は最初に登録する人がゲームマスター');
          expect(s.insiderIndex, inInclusiveRange(1, n));
          expect(roleCounts(s), {
            Role.master: 1,
            Role.insider: 1,
            Role.common: n - 1,
          });
        }
      });
    }

    test('シードを変えるとインサイダーの席が変わる', () {
      final seats = {
        for (var seed = 0; seed < 40; seed++)
          started(5, seed: seed).insiderIndex,
      };
      expect(seats, {1, 2, 3, 4, 5});
    });

    test('ゲームマスターとインサイダーが同じ人になる状態は作れない', () {
      expect(
        () => GameState(
          settings: const GameSettings(),
          masterIndex: 2,
          insiderIndex: 2,
        ),
        throwsA(isA<AssertionError>()),
      );
    });
  });

  group('ゲームの進行', () {
    test('開始すると、ゲームマスターへの受け渡しから始まる', () {
      expect(started(3).phase, const HandoffPhase(0));
    });

    test('全員分の登録を、設定、受け渡し、登録、確認の順に進む', () {
      final phases = <GamePhase>[];
      var s = started(3);
      void step(GameState Function(GameState) f) {
        phases.add(s.phase);
        s = f(s);
      }

      step(finishHandoff);
      step((s) => registerPlayer(s, name: 'GM', voicePath: 'v0', topic: '猫'));
      for (var seat = 1; seat <= 3; seat++) {
        step(finishHandoff);
        step((s) => registerPlayer(s, name: 'P$seat', voicePath: 'v$seat'));
        step(finishReveal);
      }
      step(finishHandoff);

      expect(phases, [
        const HandoffPhase(0),
        const RegisterPhase(0),
        const HandoffPhase(1),
        const RegisterPhase(1),
        const RevealPhase(1),
        const HandoffPhase(2),
        const RegisterPhase(2),
        const RevealPhase(2),
        const HandoffPhase(3),
        const RegisterPhase(3),
        const RevealPhase(3),
        const HandoffPhase(4),
      ]);
      expect(s.phase, const QuizPhase());
    });

    test('1 ゲーム目は登録順がそのまま席順で、役職は添字から決まる', () {
      final s = registerEveryone(started(4, seed: 7));
      expect(s.players.map((p) => p.name), ['GM', 'P1', 'P2', 'P3', 'P4']);
      expect(s.roleOf(0), Role.master);
      expect(s.roleOf(s.insiderIndex), Role.insider);
      for (var seat = 0; seat <= 4; seat++) {
        expect(s.playerAt(seat), same(s.players[seat]));
      }
    });

    test('お題と点呼音声のパスは登録のときに保存される', () {
      final s = registerEveryone(started(3));
      expect(s.topic, 'ラーメン');
      expect(s.players.map((p) => p.voicePath), [
        'v0.m4a',
        'v1.m4a',
        'v2.m4a',
        'v3.m4a',
      ]);
    });

    test('正解が出ると議論へ進み、録音のパスを持つ', () {
      final s = quizSolved(registerEveryone(started(3)), 'quiz.m4a');
      expect(s.phase, const DiscussionPhase());
      expect(s.quizAudioPath, 'quiz.m4a');
    });

    test('時間切れになると、全員の負けで結果へ進む', () {
      final s = quizTimedOut(registerEveryone(started(3)));
      expect(s.phase, const ResultPhase(solved: false));
    });

    test('議論のあと結果を見ると、正解ありの結果へ進む', () {
      var s = quizSolved(registerEveryone(started(3)), 'quiz.m4a');
      s = showResult(s);
      expect(s.phase, const ResultPhase(solved: true));
    });

    test('メンバーを変えると、設定はそのままで最初に戻る', () {
      const settings = GameSettings(
        playerCount: 6,
        quizLimit: Duration(minutes: 2),
        discussionLimit: Duration(minutes: 7),
      );
      var s = registerEveryone(startGame(newGame(settings), Random(3)));
      s = changeMembers(quizTimedOut(s));
      expect(s.phase, const SettingsPhase());
      expect(s.settings.playerCount, 6);
      expect(s.settings.quizLimit, const Duration(minutes: 2));
      expect(s.settings.discussionLimit, const Duration(minutes: 7));
      expect(s.players, isEmpty);
      expect(s.masterIndex, 0);
      expect(s.topic, isEmpty);
    });
  });

  group('同じメンバーで次のゲーム', () {
    test('ゲームマスターは登録順で次の人に移り、最後の人の次は最初の人に戻る', () {
      var s = finishedRound(3);
      final random = Random(1);
      final masters = <String>[];
      for (var round = 0; round < 9; round++) {
        masters.add(s.players[s.masterIndex].name);
        s = nextRound(s, random);
        s = quizTimedOut(playSameMembersRound(s).state);
      }
      expect(masters, ['GM', 'P1', 'P2', 'P3', 'GM', 'P1', 'P2', 'P3', 'GM']);
    });

    for (var n = GameSettings.minPlayers; n <= GameSettings.maxPlayers; n++) {
      test('参加者 $n 人のとき、どのゲームもゲームマスター 1 人、インサイダー 1 人で、'
          'インサイダーはゲームマスター以外', () {
        for (var seed = 0; seed < 10; seed++) {
          var s = finishedRound(n, seed: seed);
          final random = Random(seed);
          for (var round = 0; round < n + 2; round++) {
            s = nextRound(s, random);
            expect(roleCounts(s), {
              Role.master: 1,
              Role.insider: 1,
              Role.common: n - 1,
            });
            expect(s.insiderIndex, isNot(s.masterIndex));
            s = quizTimedOut(playSameMembersRound(s).state);
          }
        }
      });
    }

    test('インサイダーはゲームのたびに選び直す（毎回同じ人には決まらない）', () {
      final insiders = <int>{};
      for (var seed = 0; seed < 40; seed++) {
        insiders.add(nextRound(finishedRound(4), Random(seed)).insiderIndex);
      }
      // 次のゲームマスターは添字 1 なので、選ばれうるのは 0, 2, 3, 4。
      expect(insiders, {0, 2, 3, 4});
    });

    test('登録画面を通らずに、お題、受け渡しと役職の確認の順で進む', () {
      final s = nextRound(finishedRound(3), Random(1));
      expect(s.phase, const HandoffPhase(0));

      final round = playSameMembersRound(s);

      expect(round.phases, [
        const HandoffPhase(0),
        const TopicPhase(),
        const HandoffPhase(1),
        const RevealPhase(1),
        const HandoffPhase(2),
        const RevealPhase(2),
        const HandoffPhase(3),
        const RevealPhase(3),
        const HandoffPhase(4),
      ]);
      expect(round.phases.whereType<RegisterPhase>(), isEmpty);
      expect(round.state.phase, const QuizPhase());
      expect(round.state.topic, '寿司');
    });

    test('名前、点呼音声、並び順は、何ゲーム遊んでも同じ', () {
      final first = finishedRound(4, seed: 5);
      final later = playRounds(first, 7, seed: 5);

      expect(later.players, hasLength(5));
      for (var i = 0; i < 5; i++) {
        expect(later.players[i], same(first.players[i]));
      }
      expect(later.players.map((p) => (p.name, p.voicePath)), [
        for (var i = 0; i < 5; i++) (i == 0 ? 'GM' : 'P$i', 'v$i.m4a'),
      ]);
    });

    test('席は、ゲームマスターから登録順に回る', () {
      final s = nextRound(finishedRound(3), Random(1));
      expect(s.masterIndex, 1);
      expect(
        [for (var seat = 0; seat <= 3; seat++) s.playerAt(seat)!.name],
        ['P1', 'P2', 'P3', 'GM'],
      );
    });

    test('前のゲームのお題と録音は引き継がない', () {
      final solved = quizSolved(
        registerEveryone(started(3)),
        'quiz.m4a',
      ).copyWith(phase: const ResultPhase(solved: true));
      expect(solved.topic, 'ラーメン');
      expect(solved.quizAudioPath, 'quiz.m4a');

      final s = nextRound(solved, Random(1));

      expect(s.topic, isEmpty);
      expect(s.quizAudioPath, isNull);
      expect(s.settings, solved.settings);
    });

    test('結果画面でだけ進み、ボタンの連打でゲームマスターが二度進むことはない', () {
      final result = finishedRound(3);
      final once = nextRound(result, Random(1));
      expect(once.masterIndex, 1);

      expect(nextRound(once, Random(2)), same(once));
      expect(changeMembers(once), same(once));
      final quiz = registerEveryone(started(3));
      expect(nextRound(quiz, Random(1)), same(quiz));
      expect(changeMembers(quiz), same(quiz));
    });

    test('お題が空だと進めず、お題の入力でないときは何も起きない', () {
      var s = finishHandoff(nextRound(finishedRound(3), Random(1)));
      expect(s.phase, const TopicPhase());

      expect(setTopic(s, '   '), same(s));
      s = setTopic(s, ' 寿司 ');
      expect(s.topic, '寿司');
      expect(s.phase, const HandoffPhase(1));
      expect(setTopic(s, '天ぷら'), same(s));
    });
  });

  group('名前', () {
    test('前後の空白を除いて 1 文字以上 20 文字以下を通す', () {
      expect(validateName('  田中  ', const []), isNull);
      expect(validateName('あ' * 20, const []), isNull);
      expect(validateName('あ' * 21, const []), NameError.tooLong);
      expect(validateName('   ', const []), NameError.empty);
      expect(validateName('', const []), NameError.empty);
    });

    test('文字数はコードポイントで数える', () {
      expect(validateName('𠮷' * 20, const []), isNull);
      expect(validateName('𠮷' * 21, const []), NameError.tooLong);
    });

    test('登録済みの名前とは重複できない（空白を除いて比べる）', () {
      expect(validateName(' 田中 ', ['田中', '佐藤']), NameError.duplicate);
      expect(validateName('鈴木', ['田中', '佐藤']), isNull);
    });

    test('重複した名前では登録が進まない', () {
      var s = started(3);
      s = finishHandoff(s);
      s = registerPlayer(s, name: ' 田中 ', voicePath: 'v0', topic: '猫');
      expect(s.players.single.name, '田中');
      s = finishHandoff(s);
      final dup = registerPlayer(s, name: '田中', voicePath: 'v1');
      expect(dup.phase, const RegisterPhase(1));
      expect(dup.players, hasLength(1));
    });

    test('ゲームマスターはお題が空だと登録できない', () {
      var s = finishHandoff(started(3));
      s = registerPlayer(s, name: '田中', voicePath: 'v0', topic: '  ');
      expect(s.phase, const RegisterPhase(0));
      expect(s.players, isEmpty);
    });
  });

  group('順番を飛ばせない', () {
    test('いまのフェーズに合わない遷移は状態を変えない', () {
      final s = started(3);
      expect(finishReveal(s), same(s));
      expect(quizSolved(s, 'quiz.m4a'), same(s));
      expect(quizTimedOut(s), same(s));
      expect(showResult(s), same(s));
      expect(registerPlayer(s, name: 'a', voicePath: 'v'), same(s));
      expect(setTopic(s, '猫'), same(s));
      expect(nextRound(s, Random(1)), same(s));
      expect(changeMembers(s), same(s));
      expect(startGame(s, Random(1)), same(s));
    });

    test('ボタンの連打で受け渡しを二度進めても登録画面で止まる', () {
      var s = started(3);
      s = finishHandoff(finishHandoff(s));
      expect(s.phase, const RegisterPhase(0));
    });
  });
}
