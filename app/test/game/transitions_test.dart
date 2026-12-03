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

void main() {
  group('役職', () {
    for (var n = GameSettings.minPlayers; n <= GameSettings.maxPlayers; n++) {
      test('参加者 $n 人のとき、インサイダーはちょうど 1 人で残りは庶民', () {
        for (var seed = 0; seed < 20; seed++) {
          final roles = started(n, seed: seed).roles;
          expect(roles, hasLength(n));
          expect(roles.where((r) => r == Role.insider), hasLength(1));
          expect(roles.where((r) => r == Role.common), hasLength(n - 1));
        }
      });
    }

    test('シードを変えるとインサイダーの席が変わる', () {
      final seats = {
        for (var seed = 0; seed < 40; seed++)
          started(5, seed: seed).roles.indexOf(Role.insider),
      };
      expect(seats, {0, 1, 2, 3, 4});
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

    test('席 i の役職は roles[i - 1] で、ゲームマスターは master', () {
      final s = registerEveryone(started(4, seed: 7));
      expect(s.players.map((p) => p.name), ['GM', 'P1', 'P2', 'P3', 'P4']);
      expect(s.players.first.role, Role.master);
      for (var seat = 1; seat <= 4; seat++) {
        expect(s.players[seat].role, s.roles[seat - 1]);
      }
      expect(s.players.where((p) => p.role == Role.insider), hasLength(1));
      expect(s.insider.role, Role.insider);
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

    test('もう一度遊ぶと、設定はそのままで最初に戻る', () {
      const settings = GameSettings(
        playerCount: 6,
        quizLimit: Duration(minutes: 2),
        discussionLimit: Duration(minutes: 7),
      );
      var s = registerEveryone(startGame(newGame(settings), Random(3)));
      s = playAgain(quizTimedOut(s));
      expect(s.phase, const SettingsPhase());
      expect(s.settings.playerCount, 6);
      expect(s.settings.quizLimit, const Duration(minutes: 2));
      expect(s.settings.discussionLimit, const Duration(minutes: 7));
      expect(s.players, isEmpty);
      expect(s.roles, isEmpty);
      expect(s.topic, isEmpty);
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
      expect(startGame(s, Random(1)), same(s));
    });

    test('ボタンの連打で受け渡しを二度進めても登録画面で止まる', () {
      var s = started(3);
      s = finishHandoff(finishHandoff(s));
      expect(s.phase, const RegisterPhase(0));
    });
  });
}
