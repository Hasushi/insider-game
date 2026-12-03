import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:insider_game/game/models.dart';
import 'package:insider_game/services/transcription_client.dart';

void main() {
  late Directory dir;
  late List<Player> players;
  late String quizPath;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('transcription_client_test');
    String write(String name, String content) {
      final f = File('${dir.path}/$name')..writeAsStringSync(content);
      return f.path;
    }

    players = [
      Player(name: '田中', voicePath: write('v0.m4a', 'AUDIO-0')),
      Player(name: '佐藤', voicePath: write('v1.m4a', 'AUDIO-1')),
      Player(name: '鈴木', voicePath: write('v2.m4a', 'AUDIO-2')),
      Player(name: '高橋', voicePath: write('v3.m4a', 'AUDIO-3')),
    ];
    quizPath = write('quiz.m4a', 'AUDIO-QUIZ');
  });

  tearDown(() => dir.deleteSync(recursive: true));

  HttpTranscriptionClient clientFor(
    FutureOr<http.Response> Function(http.Request) handler, {
    Duration timeout = const Duration(minutes: 10),
  }) => HttpTranscriptionClient(
    baseUrl: 'https://example.test',
    client: MockClient((request) async => handler(request)),
    timeout: timeout,
  );

  http.Response json(int status, Object body) => http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: {'content-type': 'application/json'},
  );

  test('契約どおりに multipart を組み立て、応答を発言に直す', () async {
    http.Request? sent;
    final client = clientFor((request) {
      sent = request;
      return json(200, {
        'segments': [
          {'speaker': 1, 'offsetSec': 0, 'text': 'それは食べ物ですか？'},
          {'speaker': 0, 'offsetSec': 3, 'text': 'はい。'},
          {'speaker': null, 'offsetSec': 5, 'text': '（聞き取れない発言）'},
        ],
      });
    });

    final segments = await client.transcribe(
      players: players,
      master: 0,
      quizPath: quizPath,
    );

    expect(sent!.method, 'POST');
    expect(sent!.url.toString(), 'https://example.test/v1/transcriptions');
    expect(sent!.headers['content-type'], startsWith('multipart/form-data'));
    final body = utf8.decode(sent!.bodyBytes);
    expect(
      body,
      contains(
        jsonEncode([
          {'name': '田中', 'master': true},
          {'name': '佐藤', 'master': false},
          {'name': '鈴木', 'master': false},
          {'name': '高橋', 'master': false},
        ]),
      ),
    );
    for (final field in ['voice_0', 'voice_1', 'voice_2', 'voice_3', 'quiz']) {
      expect(body, contains('name="$field"; filename="$field.m4a"'));
    }
    expect(RegExp('content-type: audio/mp4').allMatches(body), hasLength(5));
    for (final content in [
      'AUDIO-0',
      'AUDIO-1',
      'AUDIO-2',
      'AUDIO-3',
      'AUDIO-QUIZ',
    ]) {
      expect(body, contains(content));
    }
    // インサイダーが誰かは送らない。
    expect(body, isNot(contains('insider')));

    expect(segments.map((s) => s.speaker), [1, 0, null]);
    expect(segments.map((s) => s.offset), [
      Duration.zero,
      const Duration(seconds: 3),
      const Duration(seconds: 5),
    ]);
    expect(segments.first.text, 'それは食べ物ですか？');
  });

  test('ゲームマスターが先頭でなくても、順番を変えずに master だけを付け替える', () async {
    http.Request? sent;
    final client = clientFor((request) {
      sent = request;
      return json(200, {'segments': <Object>[]});
    });

    await client.transcribe(players: players, master: 2, quizPath: quizPath);

    final body = utf8.decode(sent!.bodyBytes);
    expect(
      body,
      contains(
        jsonEncode([
          {'name': '田中', 'master': false},
          {'name': '佐藤', 'master': false},
          {'name': '鈴木', 'master': true},
          {'name': '高橋', 'master': false},
        ]),
      ),
    );
    // 点呼音声も、登録順のままの番号で送る。
    expect(body, contains('name="voice_2"; filename="voice_2.m4a"'));
    expect(body.indexOf('AUDIO-0'), lessThan(body.indexOf('AUDIO-1')));
  });

  test('範囲外の話者番号は、判別できなかった発言として扱う', () async {
    final client = clientFor(
      (_) => json(200, {
        'segments': [
          {'speaker': 4, 'offsetSec': 1, 'text': 'a'},
          {'speaker': -1, 'offsetSec': 2, 'text': 'b'},
          {'offsetSec': 3, 'text': 'c'},
        ],
      }),
    );
    final segments = await client.transcribe(
      players: players,
      master: 0,
      quizPath: quizPath,
    );
    expect(segments.map((s) => s.speaker), [null, null, null]);
  });

  test('エラー応答は本文の error をそのまま説明にする', () async {
    final client = clientFor(
      (_) => json(400, {'error': 'プレイヤーは 4 人から 10 人です'}),
    );
    await expectLater(
      client.transcribe(players: players, master: 0, quizPath: quizPath),
      throwsA(
        isA<TranscriptionException>().having(
          (e) => e.message,
          'message',
          'プレイヤーは 4 人から 10 人です',
        ),
      ),
    );
  });

  test('JSON でないエラー応答は、ステータスコードを添えた説明にする', () async {
    final client = clientFor((_) => http.Response('upstream down', 503));
    await expectLater(
      client.transcribe(players: players, master: 0, quizPath: quizPath),
      throwsA(
        isA<TranscriptionException>().having(
          (e) => e.message,
          'message',
          contains('503'),
        ),
      ),
    );
  });

  test('形の違う 200 応答は読み取れなかったことにする', () async {
    final client = clientFor((_) => json(200, {'oops': true}));
    await expectLater(
      client.transcribe(players: players, master: 0, quizPath: quizPath),
      throwsA(isA<TranscriptionException>()),
    );
  });

  test('接続できないときは、通信を確認するよう伝える', () async {
    final client = clientFor(
      (_) => throw http.ClientException('connection refused'),
    );
    await expectLater(
      client.transcribe(players: players, master: 0, quizPath: quizPath),
      throwsA(
        isA<TranscriptionException>().having(
          (e) => e.message,
          'message',
          contains('接続できませんでした'),
        ),
      ),
    );
  });

  test('応答が時間内に来ないときは、時間をおいて再試行するよう伝える', () async {
    final client = clientFor(
      (_) => Completer<http.Response>().future,
      timeout: const Duration(milliseconds: 50),
    );
    await expectLater(
      client.transcribe(players: players, master: 0, quizPath: quizPath),
      throwsA(
        isA<TranscriptionException>().having(
          (e) => e.message,
          'message',
          contains('再試行'),
        ),
      ),
    );
  });
}
