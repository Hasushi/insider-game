import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../game/models.dart';

const apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'https://insider-backend-951161180207.asia-northeast1.run.app',
);

/// 画面にそのまま出せる日本語の説明を持つ。
class TranscriptionException implements Exception {
  const TranscriptionException(this.message);
  final String message;

  @override
  String toString() => 'TranscriptionException: $message';
}

/// `docs/api.md` の `POST /v1/transcriptions`。
abstract interface class TranscriptionClient {
  /// `players[i].voicePath` が話者 i の点呼音声で、`players[master]` がこのゲームの
  /// ゲームマスター。失敗は [TranscriptionException]。
  Future<List<TranscriptSegment>> transcribe({
    required List<Player> players,
    required int master,
    required String quizPath,
  });
}

class HttpTranscriptionClient implements TranscriptionClient {
  HttpTranscriptionClient({
    required this.baseUrl,
    http.Client? client,
    this.timeout = const Duration(minutes: 10),
  }) : _client = client ?? http.Client();

  final String baseUrl;
  final Duration timeout;
  final http.Client _client;

  static final _audio = http.MediaType('audio', 'mp4');

  @override
  Future<List<TranscriptSegment>> transcribe({
    required List<Player> players,
    required int master,
    required String quizPath,
  }) async {
    try {
      final request = await _buildRequest(players, master, quizPath);
      final response = await _send(request).timeout(timeout);
      return _parse(response, players.length);
    } on TimeoutException {
      throw const TranscriptionException('サーバーの応答が返ってきませんでした。時間をおいて再試行してください');
    } on FileSystemException {
      throw const TranscriptionException('録音ファイルを読み込めませんでした');
    } on IOException {
      throw _unreachable;
    } on http.ClientException {
      throw _unreachable;
    }
  }

  Future<http.MultipartRequest> _buildRequest(
    List<Player> players,
    int master,
    String quizPath,
  ) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/v1/transcriptions'),
    );
    request.fields['players'] = jsonEncode([
      for (var i = 0; i < players.length; i++)
        {'name': players[i].name, 'master': i == master},
    ]);
    for (var i = 0; i < players.length; i++) {
      request.files.add(await _audioFile('voice_$i', players[i].voicePath));
    }
    request.files.add(await _audioFile('quiz', quizPath));
    return request;
  }

  Future<http.MultipartFile> _audioFile(String field, String path) =>
      http.MultipartFile.fromPath(
        field,
        path,
        filename: '$field.m4a',
        contentType: _audio,
      );

  Future<http.Response> _send(http.MultipartRequest request) async =>
      http.Response.fromStream(await _client.send(request));

  void close() => _client.close();
}

const _unreachable = TranscriptionException('サーバーに接続できませんでした。通信状況を確認してください');

List<TranscriptSegment> _parse(http.Response response, int playerCount) {
  final json = _decode(response.bodyBytes);
  if (response.statusCode != 200) {
    final message = json is Map && json['error'] is String
        ? json['error'] as String
        : 'サーバーがエラーを返しました（${response.statusCode}）';
    throw TranscriptionException(message);
  }
  if (json case {'segments': final List<Object?> segments}) {
    return [for (final s in segments) _segment(s, playerCount)];
  }
  throw const TranscriptionException('サーバーの応答を読み取れませんでした');
}

Object? _decode(List<int> bytes) {
  try {
    return jsonDecode(utf8.decode(bytes));
  } on FormatException {
    return null;
  }
}

TranscriptSegment _segment(Object? json, int playerCount) {
  if (json is Map && json['offsetSec'] is num && json['text'] is String) {
    final speaker = json['speaker'];
    return TranscriptSegment(
      // 範囲外の話者番号は、判別できなかったものとして扱う。
      speaker: speaker is int && speaker >= 0 && speaker < playerCount
          ? speaker
          : null,
      offset: Duration(seconds: (json['offsetSec'] as num).round()),
      text: json['text'] as String,
    );
  }
  throw const TranscriptionException('サーバーの応答を読み取れませんでした');
}

final transcriptionClientProvider = Provider<TranscriptionClient>((ref) {
  final client = HttpTranscriptionClient(baseUrl: apiBaseUrl);
  ref.onDispose(client.close);
  return client;
});
