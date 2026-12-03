import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insider_game/game/models.dart';
import 'package:insider_game/game/transcript.dart';
import 'package:insider_game/services/transcription_client.dart';

import '../support/fakes.dart';

const players = [
  Player(name: '田中', role: Role.master, voicePath: 'v0.m4a'),
  Player(name: '佐藤', role: Role.insider, voicePath: 'v1.m4a'),
];
const segment = TranscriptSegment(
  speaker: 1,
  offset: Duration(seconds: 2),
  text: 'それは食べ物ですか？',
);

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

  AsyncValue<List<TranscriptSegment>> state() =>
      container.read(transcriptProvider);
  TranscriptNotifier notifier() => container.read(transcriptProvider.notifier);

  test('開始すると読み込み中になり、結果が来たら発言の一覧になる', () async {
    final done = Completer<List<TranscriptSegment>>();
    client.handler = (_) => done.future;

    notifier().start(players: players, quizPath: 'quiz.m4a');
    expect(state().isLoading, isTrue);
    expect(client.calls.single.quizPath, 'quiz.m4a');

    done.complete([segment]);
    await pumpEventQueue();
    expect(state().requireValue, [segment]);
  });

  test('失敗したあとの再試行は、同じ音声ファイルをもう一度送る', () async {
    client.handler = (_) async =>
        throw const TranscriptionException('サーバーに接続できませんでした');
    notifier().start(players: players, quizPath: 'quiz.m4a');
    await pumpEventQueue();
    expect(state(), isA<AsyncError<List<TranscriptSegment>>>());

    client.handler = (_) async => [segment];
    notifier().retry();
    expect(state().isLoading, isTrue);
    await pumpEventQueue();

    expect(state().requireValue, [segment]);
    expect(client.calls, hasLength(2));
    expect(
      client.calls[1].players.map((p) => p.voicePath),
      client.calls[0].players.map((p) => p.voicePath),
    );
    expect(client.calls[1].quizPath, client.calls[0].quizPath);
  });

  test('読み込み中の再試行は二重に送らない', () async {
    final done = Completer<List<TranscriptSegment>>();
    client.handler = (_) => done.future;
    notifier().start(players: players, quizPath: 'quiz.m4a');

    notifier().retry();

    expect(client.calls, hasLength(1));
  });

  test('リセットしたあとに届いた前のゲームの結果は捨てる', () async {
    final done = Completer<List<TranscriptSegment>>();
    client.handler = (_) => done.future;
    notifier().start(players: players, quizPath: 'quiz.m4a');

    notifier().reset();
    done.complete([segment]);
    await pumpEventQueue();

    expect(state().isLoading, isTrue);
    expect(state().hasValue, isFalse);
  });
}
