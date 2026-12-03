import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insider_game/game/models.dart';
import 'package:insider_game/game/transcript.dart';
import 'package:insider_game/services/transcription_client.dart';
import 'package:insider_game/services/voice_recorder.dart';

import '../support/fakes.dart';

const players = [
  Player(name: '田中', voicePath: 'v0.m4a'),
  Player(name: '佐藤', voicePath: 'v1.m4a'),
];
const segment = TranscriptSegment(
  speaker: 1,
  offset: Duration(seconds: 2),
  text: 'それは食べ物ですか？',
);

/// ふつうに話した声が入っている録音。
const loud = (path: 'quiz.m4a', peakDbfs: -12.0);

void main() {
  late FakeTranscriptionClient client;
  late ProviderContainer container;

  setUp(() {
    client = FakeTranscriptionClient();
    container = ProviderContainer(
      overrides: [transcriptionClientProvider.overrideWithValue(client)],
    );
    addTearDown(container.dispose);
    container.listen(transcriptProvider, (_, _) {});
  });

  TranscriptState state() => container.read(transcriptProvider);
  TranscriptNotifier notifier() => container.read(transcriptProvider.notifier);

  void start([Recording quiz = loud]) =>
      notifier().start(players: players, master: 1, quiz: quiz);

  test('開始すると読み込み中になり、結果が来たら発言の一覧になる', () async {
    final done = Completer<List<TranscriptSegment>>();
    client.handler = (_) => done.future;

    start();
    expect(state(), isA<TranscriptLoading>());
    expect(client.calls.single.quizPath, 'quiz.m4a');
    expect(client.calls.single.master, 1);

    done.complete([segment]);
    await pumpEventQueue();
    expect((state() as TranscriptLoaded).segments, [segment]);
  });

  test('失敗したあとの再試行は、同じ音声ファイルをもう一度送る', () async {
    client.handler = (_) async =>
        throw const TranscriptionException('サーバーに接続できませんでした');
    start();
    await pumpEventQueue();
    expect(state(), isA<TranscriptFailed>());

    client.handler = (_) async => [segment];
    notifier().retry();
    expect(state(), isA<TranscriptLoading>());
    await pumpEventQueue();

    expect((state() as TranscriptLoaded).segments, [segment]);
    expect(client.calls, hasLength(2));
    expect(
      client.calls[1].players.map((p) => p.voicePath),
      client.calls[0].players.map((p) => p.voicePath),
    );
    expect(client.calls[1].master, client.calls[0].master);
    expect(client.calls[1].quizPath, client.calls[0].quizPath);
  });

  test('読み込み中の再試行は二重に送らない', () async {
    final done = Completer<List<TranscriptSegment>>();
    client.handler = (_) => done.future;
    start();

    notifier().retry();

    expect(client.calls, hasLength(1));
  });

  test('リセットしたあとに届いた前のゲームの結果は捨てる', () async {
    final done = Completer<List<TranscriptSegment>>();
    client.handler = (_) => done.future;
    start();

    notifier().reset();
    done.complete([segment]);
    await pumpEventQueue();

    expect(state(), isA<TranscriptLoading>());
  });

  group('無音の録音', () {
    test('バックエンドを呼ばずに、無音の状態になる', () async {
      start((path: 'quiz.m4a', peakDbfs: -60.0));
      await pumpEventQueue();

      expect(state(), isA<TranscriptSilent>());
      expect(client.calls, isEmpty);
    });

    test('一度も音量が測れなかった録音（-infinity）も無音として扱う', () async {
      start((path: 'quiz.m4a', peakDbfs: double.negativeInfinity));

      expect(state(), isA<TranscriptSilent>());
      expect(client.calls, isEmpty);
    });

    test('境界は -40 dBFS。ちょうど -40 は声が入っているとみなして送る', () async {
      start((path: 'quiz.m4a', peakDbfs: -40.0));
      expect(client.calls, hasLength(1));

      notifier().reset();
      start((path: 'quiz.m4a', peakDbfs: -40.5));
      expect(state(), isA<TranscriptSilent>());
      expect(client.calls, hasLength(1));
    });

    test('無音の状態では再試行しても何も送らない', () async {
      start((path: 'quiz.m4a', peakDbfs: -60.0));

      notifier().retry();
      await pumpEventQueue();

      expect(state(), isA<TranscriptSilent>());
      expect(client.calls, isEmpty);
    });

    test('リセットすると、次のゲームの読み込み中に戻る', () async {
      start((path: 'quiz.m4a', peakDbfs: -60.0));

      notifier().reset();

      expect(state(), isA<TranscriptLoading>());
    });
  });
}
