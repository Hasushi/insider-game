import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insider_game/app.dart';
import 'package:insider_game/game/models.dart';
import 'package:insider_game/game/transcript.dart';
import 'package:insider_game/ui/theme.dart';
import 'package:insider_game/services/transcription_client.dart';
import 'package:insider_game/services/voice_recorder.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fakes.dart';

const gmName = '田中';
const playerNames = ['佐藤', '鈴木', '高橋'];
const topic = 'ラーメン';

/// 0 田中（GM）、1 佐藤、2 鈴木、3 高橋。
const segments = [
  TranscriptSegment(
    speaker: 1,
    offset: Duration(seconds: 0),
    text: 'それは食べ物ですか？',
  ),
  TranscriptSegment(speaker: 0, offset: Duration(seconds: 3), text: 'はい。'),
  TranscriptSegment(
    speaker: 2,
    offset: Duration(seconds: 65),
    text: 'それは冷たいですか？',
  ),
  TranscriptSegment(speaker: 0, offset: Duration(seconds: 68), text: 'いいえ。'),
  TranscriptSegment(
    speaker: null,
    offset: Duration(seconds: 72),
    text: '（聞き取れない発言）',
  ),
];

class Harness {
  Harness(this.tester);

  final WidgetTester tester;
  final recorder = FakeVoiceRecorder();
  final client = FakeTranscriptionClient();

  /// 役職カードに表示された、インサイダーの名前。
  String? insider;

  Future<void> pumpApp() async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          voiceRecorderProvider.overrideWithValue(recorder),
          transcriptionClientProvider.overrideWithValue(client),
        ],
        child: const InsiderApp(),
      ),
    );
  }

  Future<void> tapText(String text) async {
    await tester.tap(find.text(text));
    await tester.pump();
  }

  Future<void> tapKey(String key, {int times = 1}) async {
    for (var i = 0; i < times; i++) {
      await tester.tap(find.byKey(Key(key)));
      await tester.pump();
    }
  }

  /// 参加 3 人、クイズ 1 分、議論 1 分で始める。
  Future<void> configureAndStart() async {
    await tapKey('playerCount-minus');
    await tapKey('quizLimit-minus', times: 4);
    await tapKey('discussionLimit-minus', times: 2);
    await tapText('はじめる');
  }

  Future<void> record(Duration length) async {
    await tapKey('record-button');
    await tester.pump(length);
    await tapKey('record-button');
  }

  Future<void> enterName(String name) async {
    await tester.enterText(find.byKey(const Key('name-field')), name);
    await tester.pump();
  }

  bool get canSubmit =>
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '次へ'))
          .onPressed !=
      null;

  Future<void> registerGameMaster() async {
    await tapText('準備OK');
    await enterName(gmName);
    await tester.enterText(find.byKey(const Key('topic-field')), topic);
    await tester.pump();
    await record(const Duration(seconds: 2));
    await tapText('次へ');
  }

  /// 受け渡し、登録、役職の確認を 1 人分進める。
  Future<void> registerPlayer(int seat) async {
    expect(find.text('$seat人目のプレイヤーに\nスマホを渡してください'), findsOneWidget);
    await tapText('準備OK');
    await enterName(playerNames[seat - 1]);
    await record(const Duration(seconds: 2));
    await tapText('次へ');

    await tapText('タップして役職を確認');
    if (find.text('あなたはインサイダーです').evaluate().isNotEmpty) {
      expect(find.text('お題: $topic'), findsOneWidget);
      insider = playerNames[seat - 1];
    } else {
      expect(find.text('あなたは庶民です'), findsOneWidget);
      expect(find.textContaining(topic), findsNothing);
    }
    await tapText('確認した');
    expectNoRoleOnScreen();
  }

  /// 結果画面から「同じメンバーで次のゲーム」を選び、受け渡し、お題の入力、
  /// 役職の確認、全員の準備までを、登録画面が一度も出ないことを確かめながら進める。
  /// `master` が今回のゲームマスターで、`others` はその次の人から順番に。
  Future<void> playNextRound({
    required String master,
    required List<String> others,
    String nextTopic = '寿司',
  }) async {
    await tapText('同じメンバーで次のゲーム');
    insider = null;
    var insiders = 0;

    expect(find.text('$masterさん（ゲームマスター）に\nスマホを渡してください'), findsOneWidget);
    await tapText('準備OK');
    expectNoRegisterScreen();
    expect(find.byKey(const Key('topic-field')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('topic-field')), nextTopic);
    await tester.pump();
    await tapText('次へ');

    for (final name in others) {
      expect(find.text('$nameさんに\nスマホを渡してください'), findsOneWidget);
      await tapText('準備OK');
      expectNoRegisterScreen();
      expect(find.text('$nameさんの役職'), findsOneWidget);
      await tapText('タップして役職を確認');
      if (find.text('あなたはインサイダーです').evaluate().isNotEmpty) {
        expect(find.text('お題: $nextTopic'), findsOneWidget);
        insider = name;
        insiders++;
      } else {
        expect(find.text('あなたは庶民です'), findsOneWidget);
        expect(find.textContaining(nextTopic), findsNothing);
      }
      await tapText('確認した');
      expect(find.textContaining('あなたは'), findsNothing);
    }
    expect(insiders, 1, reason: 'インサイダーはゲームマスター以外にちょうど 1 人');
    expect(find.text('全員の準備ができました。\nスマホをテーブルの\n真ん中に置いてください'), findsOneWidget);
    await tapText('準備OK');
  }

  void expectNoRegisterScreen() {
    expect(find.byKey(const Key('name-field')), findsNothing);
    expect(find.byKey(const Key('record-button')), findsNothing);
  }

  Future<void> reachQuiz() async {
    await pumpApp();
    await configureAndStart();
    await registerGameMaster();
    for (var seat = 1; seat <= 3; seat++) {
      await registerPlayer(seat);
    }
    await tapText('準備OK');
  }

  Future<void> startQuiz() async {
    await tapText('スタート');
  }

  Future<void> tapChip(String label) async {
    await tester.tap(find.widgetWithText(FilterChip, label));
    await tester.pump();
  }

  /// クイズを始め、10 秒たったところで正解が出て議論になる。
  Future<void> reachDiscussion() async {
    await reachQuiz();
    await startQuiz();
    await tester.pump(const Duration(seconds: 10));
    await tapText('正解が出た！');
  }

  String text(String key) => tester.widget<Text>(find.byKey(Key(key))).data!;

  void expectNoRoleOnScreen() {
    expect(find.textContaining('あなたは'), findsNothing);
    expect(find.textContaining(topic), findsNothing);
  }
}

void main() {
  testWidgets('参加 3 人で、設定から結果まで一通り遊べる', (tester) async {
    final h = Harness(tester);
    final transcript = Completer<List<TranscriptSegment>>();
    h.client.handler = (_) => transcript.future;
    await h.pumpApp();

    // 設定
    expect(h.text('playerCount-value'), '4人');
    expect(h.text('quizLimit-value'), '5分');
    expect(h.text('discussionLimit-value'), '3分');
    await h.tapKey('playerCount-minus');
    await h.tapKey('quizLimit-minus', times: 4);
    await h.tapKey('discussionLimit-minus', times: 2);
    expect(h.text('playerCount-value'), '3人');
    expect(h.text('quizLimit-value'), '1分');
    expect(h.text('discussionLimit-value'), '1分');
    await h.tapText('はじめる');

    // ゲームマスターの登録
    expect(find.text('ゲームマスターに\nスマホを渡してください'), findsOneWidget);
    await h.tapText('準備OK');
    expect(h.canSubmit, isFalse);
    await h.enterName(gmName);
    expect(h.text('read-aloud-line'), '「田中です。ゲームマスターをやります。」');
    await h.tester.enterText(find.byKey(const Key('topic-field')), topic);
    await tester.pump();
    expect(h.canSubmit, isFalse, reason: '点呼音声がまだ');
    await h.record(const Duration(seconds: 1));
    expect(h.text('notice'), contains('短すぎます'));
    expect(h.canSubmit, isFalse);
    await h.record(const Duration(seconds: 2));
    expect(h.text('sample-ok'), '録音できました（2.0秒）');
    expect(find.byKey(const Key('notice')), findsNothing);
    expect(h.canSubmit, isTrue);
    await h.tapText('次へ');

    // 参加者 3 人の登録と役職の確認
    for (var seat = 1; seat <= 3; seat++) {
      await h.registerPlayer(seat);
    }
    expect(h.insider, isNotNull);

    // 全員の準備ができたら、スマホを真ん中に置く
    expect(find.text('全員の準備ができました。\nスマホをテーブルの\n真ん中に置いてください'), findsOneWidget);
    await h.tapText('準備OK');

    // クイズ。お題は出さず、スタートするまで正解ボタンもない
    expect(h.text('quiz-countdown'), '01:00');
    expect(find.textContaining(topic), findsNothing);
    expect(find.text('正解が出た！'), findsNothing);
    h.recorder.events.clear();
    await h.tapText('スタート');
    await tester.pump(const Duration(seconds: 10));
    expect(h.text('quiz-countdown'), '00:50');
    await h.tapText('一時停止');
    await tester.pump(const Duration(seconds: 5));
    expect(h.text('quiz-countdown'), '00:50', reason: '一時停止中は進まない');
    await h.tapText('再開');
    await tester.pump(const Duration(seconds: 5));
    expect(h.text('quiz-countdown'), '00:45');
    expect(h.recorder.events, ['start', 'pause', 'resume']);
    await h.tapText('正解が出た！');
    expect(h.recorder.events.last, 'stop');

    // 議論は文字起こしを待たずに始まり、録音を送っている
    expect(h.text('discussion-countdown'), '01:00');
    expect(find.text('文字起こし中…（1〜2分かかります）'), findsOneWidget);
    final call = h.client.calls.single;
    expect(call.players.map((p) => p.name), [gmName, ...playerNames]);
    expect(call.master, 0);
    expect(call.players.map((p) => p.voicePath).toSet(), hasLength(4));
    expect(call.quizPath, h.recorder.paths.last);
    expect(
      call.players.map((p) => p.voicePath),
      isNot(contains(call.quizPath)),
    );

    // 文字起こしが届くと、行と絞り込みのチップが出る
    transcript.complete(segments);
    await tester.pump();
    for (final segment in segments) {
      expect(find.text(segment.text), findsOneWidget);
    }
    expect(find.text('01:05'), findsOneWidget);
    expect(find.text('不明'), findsOneWidget);
    for (final label in ['すべて', gmName, ...playerNames]) {
      expect(find.widgetWithText(FilterChip, label), findsOneWidget);
    }

    await h.tapChip('佐藤');
    expect(find.text('それは食べ物ですか？'), findsOneWidget);
    expect(find.text('それは冷たいですか？'), findsNothing);
    expect(find.text('はい。'), findsNothing);
    await h.tapChip(gmName);
    expect(find.text('はい。'), findsOneWidget);
    expect(find.text('いいえ。'), findsOneWidget);
    expect(find.text('それは食べ物ですか？'), findsNothing);
    await h.tapChip('すべて');
    for (final segment in segments) {
      expect(find.text(segment.text), findsOneWidget);
    }

    // 議論の時間が終わると指差しの案内が出る。結果はその前でも見られる
    expect(find.byKey(const Key('time-up')), findsNothing);
    await tester.pump(const Duration(seconds: 60));
    expect(h.text('discussion-countdown'), '00:00');
    expect(h.text('time-up'), '時間です。\nインサイダーだと思う人を\n一斉に指差してください');
    await h.tapText('結果を見る');

    // 結果
    expect(h.text('insider-name'), h.insider);
    expect(h.text('topic'), topic);
    expect(find.text('時間切れ。全員の負けです'), findsNothing);

    // メンバーを変えると、同じ設定の設定画面に戻り、登録はやり直しになる
    expect(find.text('同じメンバーで次のゲーム'), findsOneWidget);
    await h.tapText('メンバーを変える');
    expect(h.text('playerCount-value'), '3人');
    expect(h.text('quizLimit-value'), '1分');
    expect(h.text('discussionLimit-value'), '1分');
    await h.tapText('はじめる');
    await h.tapText('準備OK');
    expect(find.byKey(const Key('name-field')), findsOneWidget);
    expect(h.text('read-aloud-line'), '「（名前）です。ゲームマスターをやります。」');
  });

  testWidgets('クイズの時間切れで録音を止め、全員の負けで結果へ進む', (tester) async {
    final h = Harness(tester);
    await h.reachQuiz();
    h.recorder.events.clear();

    await h.startQuiz();
    await tester.pump(const Duration(seconds: 59));
    expect(h.text('quiz-countdown'), '00:01');
    expect(find.byKey(const Key('time-over')), findsNothing);
    await tester.pump(const Duration(seconds: 1));

    expect(h.recorder.events, ['start', 'stop']);
    expect(h.text('time-over'), '時間切れ。全員の負けです');
    expect(h.text('insider-name'), h.insider);
    expect(h.text('topic'), topic);
    expect(h.client.calls, isEmpty, reason: '負けた回は文字起こししない');
  });

  testWidgets('文字起こしに失敗したら、メッセージと再試行が出て、同じファイルを再送する', (tester) async {
    final h = Harness(tester);
    h.client.handler = (_) async =>
        throw const TranscriptionException('サーバーに接続できませんでした。通信状況を確認してください');
    await h.reachDiscussion();
    await tester.pump();

    expect(h.text('transcript-error'), 'サーバーに接続できませんでした。通信状況を確認してください');
    expect(find.byType(CircularProgressIndicator), findsNothing);
    // 議論のカウントダウンは文字起こしの失敗と関係なく進んでいる
    expect(h.text('discussion-countdown'), '01:00');

    h.client.handler = (_) async => segments;
    await h.tapText('再試行');
    await tester.pump();

    expect(find.byKey(const Key('transcript-error')), findsNothing);
    expect(find.text('それは食べ物ですか？'), findsOneWidget);
    expect(h.client.calls, hasLength(2));
    expect(
      h.client.calls[1].players.map((p) => p.voicePath),
      h.client.calls[0].players.map((p) => p.voicePath),
    );
    expect(h.client.calls[1].quizPath, h.client.calls[0].quizPath);
  });

  testWidgets('文字起こしが空のときは、見つからなかったと伝える', (tester) async {
    final h = Harness(tester);
    h.client.handler = (_) async => const [];
    await h.reachDiscussion();
    await tester.pump();

    expect(find.text('発言が見つかりませんでした'), findsOneWidget);
  });

  group('同じメンバーで次のゲーム', () {
    testWidgets('登録なしで、ゲームマスターが次の人に代わって 2 ゲーム目が遊べる', (tester) async {
      final h = Harness(tester);
      final second = Completer<List<TranscriptSegment>>();
      h.client.handler = (call) =>
          h.client.calls.length == 1 ? Future.value(segments) : second.future;
      await h.reachDiscussion();
      await tester.pump();
      await h.tapText('結果を見る');
      final firstInsider = h.text('insider-name');
      expect(firstInsider, h.insider);

      // 2 ゲーム目: ゲームマスターは登録順で次の佐藤。席は佐藤の次から回る
      await h.playNextRound(master: '佐藤', others: ['鈴木', '高橋', gmName]);
      expect(h.text('quiz-countdown'), '01:00');
      expect(find.textContaining('寿司'), findsNothing);
      await h.startQuiz();
      await tester.pump(const Duration(seconds: 10));
      await h.tapText('正解が出た！');

      // 前のゲームの文字起こしは残らず、新しい録音を、同じ登録順で送り直す
      expect(find.text('文字起こし中…（1〜2分かかります）'), findsOneWidget);
      expect(find.text('それは食べ物ですか？'), findsNothing);
      expect(h.client.calls, hasLength(2));
      final first = h.client.calls[0];
      final next = h.client.calls[1];
      expect(next.players.map((p) => p.name), [gmName, ...playerNames]);
      expect(next.players.map((p) => p.voicePath), [
        for (final p in first.players) p.voicePath,
      ]);
      expect(first.master, 0);
      expect(next.master, 1, reason: 'master は今回のゲームマスターの添字');
      expect(next.quizPath, isNot(first.quizPath));

      second.complete(segments);
      await tester.pump();

      // チップの並びと色は 1 ゲーム目と同じ
      final chips = tester.widgetList<FilterChip>(find.byType(FilterChip));
      expect(chips.map((c) => (c.label as Text).data), [
        'すべて',
        gmName,
        ...playerNames,
      ]);
      for (var i = 0; i < 4; i++) {
        expect(chips.elementAt(i + 1).labelStyle?.color, playerColor(i));
      }

      await h.tapText('結果を見る');
      expect(h.text('insider-name'), h.insider);
      expect(h.insider, isNot('佐藤'), reason: 'ゲームマスターはインサイダーにならない');
      expect(h.text('topic'), '寿司');
    });

    testWidgets('3 ゲーム続けると、ゲームマスターは登録順に回る', (tester) async {
      final h = Harness(tester);
      await h.reachQuiz();
      await h.startQuiz();
      await tester.pump(const Duration(seconds: 60));
      expect(h.text('time-over'), '時間切れ。全員の負けです');

      await h.playNextRound(master: '佐藤', others: ['鈴木', '高橋', gmName]);
      await h.startQuiz();
      await tester.pump(const Duration(seconds: 60));
      expect(h.text('topic'), '寿司');

      await h.playNextRound(master: '鈴木', others: ['高橋', gmName, '佐藤']);
      await h.startQuiz();
      await tester.pump(const Duration(seconds: 60));
      expect(h.text('time-over'), '時間切れ。全員の負けです');
      expect(h.client.calls, isEmpty, reason: '負けた回は文字起こししない');
    });

    for (final button in ['同じメンバーで次のゲーム', 'メンバーを変える']) {
      testWidgets('「$button」を選んだあとに前のゲームの文字起こしが届いても、捨てる', (tester) async {
        final h = Harness(tester);
        final late = Completer<List<TranscriptSegment>>();
        h.client.handler = (_) => late.future;
        await h.reachDiscussion();
        await h.tapText('結果を見る');
        await h.tapText(button);

        late.complete(segments);
        await tester.pump();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(InsiderApp)),
        );
        expect(container.read(transcriptProvider), isA<TranscriptLoading>());
      });
    }

    testWidgets('お題が空のままでは次へ進めない', (tester) async {
      final h = Harness(tester);
      await h.reachQuiz();
      await h.startQuiz();
      await tester.pump(const Duration(seconds: 60));
      await h.tapText('同じメンバーで次のゲーム');
      await h.tapText('準備OK');

      bool nextEnabled() =>
          tester
              .widget<FilledButton>(find.widgetWithText(FilledButton, '次へ'))
              .onPressed !=
          null;
      expect(nextEnabled(), isFalse);
      await tester.enterText(find.byKey(const Key('topic-field')), '   ');
      await tester.pump();
      expect(nextEnabled(), isFalse);
      await tester.enterText(find.byKey(const Key('topic-field')), '寿司');
      await tester.pump();
      expect(nextEnabled(), isTrue);
    });
  });

  group('無音の録音', () {
    testWidgets('声が小さい点呼音声には警告を出すが、次へは押せる', (tester) async {
      final h = Harness(tester);
      await h.pumpApp();
      await h.configureAndStart();
      await h.tapText('準備OK');
      await h.enterName(gmName);
      await tester.enterText(find.byKey(const Key('topic-field')), topic);
      await tester.pump();

      h.recorder.peakDbfs = -60;
      await h.record(const Duration(seconds: 2));
      expect(h.text('quiet-warning'), '声がほとんど録音できていません。マイクに近づいて録音し直してください');
      expect(h.canSubmit, isTrue, reason: '-40 dBFS は目安なので、進行は止めない');

      // 近づいて録音し直すと、警告は消える
      h.recorder.peakDbfs = -12;
      await h.tapText('録音し直す');
      expect(
        find.byKey(const Key('quiet-warning')),
        findsNothing,
        reason: '録音中は警告を出さない',
      );
      await tester.pump(const Duration(seconds: 2));
      await h.tapText('録音を止める');
      expect(find.byKey(const Key('quiet-warning')), findsNothing);
      expect(find.byKey(const Key('sample-ok')), findsOneWidget);
    });

    testWidgets('-40 dBFS ちょうどは声が入っているとみなし、警告しない', (tester) async {
      final h = Harness(tester);
      await h.pumpApp();
      await h.configureAndStart();
      await h.tapText('準備OK');

      h.recorder.peakDbfs = -40;
      await h.record(const Duration(seconds: 2));
      expect(find.byKey(const Key('quiet-warning')), findsNothing);

      h.recorder.peakDbfs = -40.1;
      await h.tapText('録音し直す');
      await tester.pump(const Duration(seconds: 2));
      await h.tapText('録音を止める');
      expect(find.byKey(const Key('quiet-warning')), findsOneWidget);
    });

    testWidgets('クイズの録音に声が入っていないと、バックエンドへは送らず再試行も出さない', (tester) async {
      final h = Harness(tester);
      await h.reachQuiz();
      await h.startQuiz();
      await tester.pump(const Duration(seconds: 10));
      h.recorder.peakDbfs = -60;
      await h.tapText('正解が出た！');
      await tester.pump();

      expect(h.text('transcript-silent'), '録音に声が入っていませんでした');
      expect(h.client.calls, isEmpty);
      expect(find.text('再試行'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      // 議論と結果へは、そのまま進める
      expect(h.text('discussion-countdown'), '01:00');
      await h.tapText('結果を見る');
      expect(h.text('insider-name'), h.insider);
    });

    testWidgets('無音だった回のあと、次のゲームの文字起こしは通常どおり送る', (tester) async {
      final h = Harness(tester);
      await h.reachQuiz();
      await h.startQuiz();
      h.recorder.peakDbfs = -60;
      await h.tapText('正解が出た！');
      await tester.pump();
      expect(find.byKey(const Key('transcript-silent')), findsOneWidget);
      await h.tapText('結果を見る');

      h.recorder.peakDbfs = -12;
      await h.playNextRound(master: '佐藤', others: ['鈴木', '高橋', gmName]);
      expect(find.byKey(const Key('transcript-silent')), findsNothing);
      await h.startQuiz();
      await h.tapText('正解が出た！');
      await tester.pump();

      expect(h.client.calls, hasLength(1));
      expect(find.byKey(const Key('transcript-silent')), findsNothing);
    });
  });

  testWidgets('一時停止と 正解が出た！ は 32dp 以上離れ、正解が出た！ が一番下にある', (tester) async {
    final h = Harness(tester);
    await h.reachQuiz();
    await h.startQuiz();

    final pause = tester.getRect(find.widgetWithText(OutlinedButton, '一時停止'));
    final solved = tester.getRect(find.widgetWithText(FilledButton, '正解が出た！'));
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;

    expect(solved.top - pause.bottom, greaterThanOrEqualTo(32));
    expect(solved.bottom, closeTo(screen.height - 24, 1), reason: '画面の余白のすぐ上');
  });

  group('登録', () {
    testWidgets('名前は前後の空白を除いて、20 文字以内でほかの人と重ならないものだけ通る', (tester) async {
      final h = Harness(tester);
      await h.pumpApp();
      await h.configureAndStart();
      await h.registerGameMaster();

      await h.tapText('準備OK');
      await h.record(const Duration(seconds: 2));

      await h.enterName(' $gmName ');
      expect(find.text('ほかの人と同じ名前は使えません'), findsOneWidget);
      expect(h.canSubmit, isFalse);

      await h.enterName('あ' * 21);
      expect(find.text('20文字以内で入力してください'), findsOneWidget);
      expect(h.canSubmit, isFalse);

      await h.enterName('   ');
      expect(h.canSubmit, isFalse);

      await h.enterName('あ' * 20);
      expect(h.canSubmit, isTrue);

      await h.enterName(' 佐藤 ');
      expect(find.text('ほかの人と同じ名前は使えません'), findsNothing);
      expect(h.canSubmit, isTrue);
      expect(h.text('read-aloud-line'), '「佐藤です。よろしくお願いします。」');
    });

    testWidgets('ゲームマスターはお題がないと進めない', (tester) async {
      final h = Harness(tester);
      await h.pumpApp();
      await h.configureAndStart();
      await h.tapText('準備OK');
      await h.enterName(gmName);
      await h.record(const Duration(seconds: 2));
      expect(h.canSubmit, isFalse);

      await tester.enterText(find.byKey(const Key('topic-field')), '   ');
      await tester.pump();
      expect(h.canSubmit, isFalse);

      await tester.enterText(find.byKey(const Key('topic-field')), topic);
      await tester.pump();
      expect(h.canSubmit, isTrue);
    });

    testWidgets('マイクが許可されないときは理由を出し、許可されたら録音できる', (tester) async {
      final h = Harness(tester);
      h.recorder.permissionGranted = false;
      await h.pumpApp();
      await h.configureAndStart();
      await h.tapText('準備OK');

      await h.tapKey('record-button');
      expect(h.text('notice'), contains('マイクの許可が必要です'));
      expect(h.recorder.events, isEmpty);

      h.recorder.permissionGranted = true;
      await h.record(const Duration(seconds: 2));
      expect(find.byKey(const Key('notice')), findsNothing);
      expect(find.byKey(const Key('sample-ok')), findsOneWidget);
    });

    testWidgets('録音中は音量メーターが動き、6 秒で自動的に止まる', (tester) async {
      final h = Harness(tester);
      await h.pumpApp();
      await h.configureAndStart();
      await h.tapText('準備OK');

      await h.tapKey('record-button');
      await tester.pump(const Duration(seconds: 2));
      h.recorder.emitLevel(0.5);
      await tester.pump(); // ストリームの通知を届ける
      await tester.pump(); // 届いた値で描き直す
      final meter = tester.widget<LinearProgressIndicator>(
        find.byKey(const Key('level-meter')),
      );
      expect(meter.value, 0.5);
      expect(find.text('録音中 2.0秒 / 6.0秒'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      expect(h.recorder.events, ['start', 'stop']);
      expect(h.text('sample-ok'), '録音できました（6.0秒）');
      expect(find.byKey(const Key('level-meter')), findsNothing);
    });

    testWidgets('録音し直すと、新しい録音が使われる', (tester) async {
      final h = Harness(tester);
      await h.pumpApp();
      await h.configureAndStart();
      await h.registerGameMaster();
      await h.tapText('準備OK');
      await h.enterName('佐藤');
      await h.record(const Duration(seconds: 2));
      final first = h.recorder.paths.last;
      await h.tapText('録音し直す');
      await tester.pump(const Duration(seconds: 3));
      await h.tapText('録音を止める');
      expect(h.text('sample-ok'), '録音できました（3.0秒）');
      expect(h.recorder.paths.last, isNot(first));
    });
  });

  testWidgets('戻る操作では役職の画面から離れず、アプリも閉じない', (tester) async {
    final h = Harness(tester);
    final platformCalls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        platformCalls.add(call.method);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await h.pumpApp();
    await h.configureAndStart();
    await h.registerGameMaster();
    await h.tapText('準備OK');
    await h.enterName('佐藤');
    await h.record(const Duration(seconds: 2));
    await h.tapText('次へ');
    await h.tapText('タップして役職を確認');
    expect(find.textContaining('あなたは'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(platformCalls, isNot(contains('SystemNavigator.pop')));
    expect(find.textContaining('あなたは'), findsOneWidget);
    expect(find.text('確認した'), findsOneWidget);
  });

  testWidgets('設定は 参加 3〜9 人、各制限時間 1〜10 分の範囲に収まる', (tester) async {
    final h = Harness(tester);
    await h.pumpApp();

    bool enabled(String key) =>
        tester
            .widget<IconButton>(
              find.descendant(
                of: find.byKey(Key(key)),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed !=
        null;

    await h.tapKey('playerCount-minus', times: 5);
    expect(h.text('playerCount-value'), '3人');
    expect(enabled('playerCount-minus'), isFalse);
    await h.tapKey('playerCount-plus', times: 8);
    expect(h.text('playerCount-value'), '9人');
    expect(enabled('playerCount-plus'), isFalse);

    await h.tapKey('quizLimit-minus', times: 6);
    expect(h.text('quizLimit-value'), '1分');
    expect(enabled('quizLimit-minus'), isFalse);
    await h.tapKey('quizLimit-plus', times: 12);
    expect(h.text('quizLimit-value'), '10分');
    expect(enabled('quizLimit-plus'), isFalse);

    await h.tapKey('discussionLimit-minus', times: 5);
    expect(h.text('discussionLimit-value'), '1分');
    await h.tapKey('discussionLimit-plus', times: 12);
    expect(h.text('discussionLimit-value'), '10分');
  });
}
