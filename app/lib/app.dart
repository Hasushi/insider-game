import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'game/controller.dart';
import 'game/models.dart';
import 'screens/discussion_screen.dart';
import 'screens/handoff_screen.dart';
import 'screens/quiz_screen.dart';
import 'screens/register_screen.dart';
import 'screens/result_screen.dart';
import 'screens/reveal_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/topic_screen.dart';
import 'ui/theme.dart';

class InsiderApp extends StatelessWidget {
  const InsiderApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'インサイダー',
    debugShowCheckedModeBanner: false,
    theme: buildTheme(),
    locale: const Locale('ja', 'JP'),
    home: const GameRoot(),
  );
}

/// ゲームの全画面をここで `phase` から切り替える。画面は push しないので、
/// Android の戻る操作で前の人の役職の画面に戻ることはない。
class GameRoot extends ConsumerWidget {
  const GameRoot({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final phase = ref.watch(gameProvider.select((s) => s.phase));
    return PopScope(
      canPop: false,
      // 同じ種類の画面が続いても、前の画面の入力や伏せ札の状態を引き継がない。
      child: KeyedSubtree(
        key: ValueKey(phase),
        child: switch (phase) {
          SettingsPhase() => const SettingsScreen(),
          HandoffPhase() => HandoffScreen(phase: phase),
          RegisterPhase(:final seat) => RegisterScreen(seat: seat),
          TopicPhase() => const TopicScreen(),
          RevealPhase(:final seat) => RevealScreen(seat: seat),
          QuizPhase() => const QuizScreen(),
          DiscussionPhase() => const DiscussionScreen(),
          ResultPhase() => ResultScreen(phase: phase),
        },
      ),
    );
  }
}
