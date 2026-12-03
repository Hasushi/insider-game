import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:insider_game/game/controller.dart';
import 'package:insider_game/game/models.dart';
import 'package:insider_game/game/transcript.dart';
import 'package:insider_game/screens/discussion_screen.dart';
import 'package:insider_game/ui/theme.dart';
import 'package:material_ui/material_ui.dart';

class _FixedGame extends GameController {
  _FixedGame(this.initial);
  final GameState initial;

  @override
  GameState build() => initial;
}

class _LoadedTranscript extends TranscriptNotifier {
  @override
  TranscriptState build() => const TranscriptLoaded([
    TranscriptSegment(
      speaker: 1,
      offset: Duration(seconds: 3),
      text: 'それは食べ物ですか？',
    ),
  ]);
}

GameState discussionOf(List<String> names) => GameState(
  settings: GameSettings(playerCount: names.length - 1),
  players: [for (final n in names) Player(name: n, voicePath: '$n.m4a')],
  topic: 'ラーメン',
  phase: const DiscussionPhase(),
);

void main() {
  /// 議論画面を、`names` の人数で `size`（論理ピクセル）の画面に出し、
  /// 「すべて」と全員のチップを、左上から順に返す。
  Future<List<Rect>> chipRects(
    WidgetTester tester,
    List<String> names,
    Size size,
  ) async {
    tester.view.physicalSize = size * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          gameProvider.overrideWith(() => _FixedGame(discussionOf(names))),
          transcriptProvider.overrideWith(_LoadedTranscript.new),
        ],
        child: MaterialApp(theme: buildTheme(), home: const DiscussionScreen()),
      ),
    );
    await tester.pump();
    return [
      for (final label in ['すべて', ...names])
        tester.getRect(find.widgetWithText(FilterChip, label)),
    ];
  }

  /// どのチップも、画面の横幅に収まり、発言の一覧より上に隠れずに見えている。
  void expectAllVisible(WidgetTester tester, List<Rect> rects, Size size) {
    final list = tester.getRect(find.byType(ListView));
    for (final r in rects) {
      expect(r.left, greaterThanOrEqualTo(0));
      expect(r.right, lessThanOrEqualTo(size.width));
      expect(r.bottom, lessThanOrEqualTo(list.top));
    }
  }

  const phone = Size(392, 873);
  const smallPhone = Size(360, 640);

  testWidgets('4 人のチップは、横にスクロールせずに全員見える', (tester) async {
    const names = ['田中', '佐藤', '鈴木', '高橋'];
    final rects = await chipRects(tester, names, phone);

    expectAllVisible(tester, rects, phone);
    expect(
      find.descendant(
        of: find.byType(DiscussionScreen),
        matching: find.byWidgetPredicate(
          (w) =>
              w is SingleChildScrollView &&
              w.scrollDirection == Axis.horizontal,
        ),
      ),
      findsNothing,
    );
  });

  testWidgets('最大 10 人でも、チップは折り返して全員が見える', (tester) async {
    final names = [for (var i = 1; i <= 10; i++) '参加者$i'];
    final rects = await chipRects(tester, names, phone);

    expectAllVisible(tester, rects, phone);
    expect(
      rects.map((r) => r.top).toSet().length,
      greaterThan(1),
      reason: '1 行に収まらない人数なので折り返す',
    );
    // 並びは「すべて」から登録順
    final ordered = [...rects]
      ..sort((a, b) {
        final byRow = a.top.compareTo(b.top);
        return byRow != 0 ? byRow : a.left.compareTo(b.left);
      });
    expect(rects, ordered);
  });

  testWidgets('小さい画面で名前が長い 10 人でも、あふれずに発言の一覧が残る', (tester) async {
    final names = [for (var i = 0; i < 10; i++) '${'あ' * 19}$i'];
    final rects = await chipRects(tester, names, smallPhone);

    expect(tester.takeException(), isNull);
    for (final r in rects) {
      expect(r.left, greaterThanOrEqualTo(0));
      expect(r.right, lessThanOrEqualTo(smallPhone.width));
    }
    final list = tester.getRect(find.byType(ListView));
    expect(list.height, greaterThan(100), reason: 'チップが場所を取りすぎて発言が読めなくなる');
    expect(list.bottom, lessThanOrEqualTo(smallPhone.height));
  });
}
