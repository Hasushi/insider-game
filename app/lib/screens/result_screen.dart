import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../game/controller.dart';
import '../game/models.dart';
import '../ui/layout.dart';
import '../ui/theme.dart';

class ResultScreen extends ConsumerWidget {
  const ResultScreen({super.key, required this.phase});

  final ResultPhase phase;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(gameProvider);
    final insider = state.players[state.insiderIndex];
    final color = playerColor(state.insiderIndex);
    final textTheme = Theme.of(context).textTheme;

    return ScreenScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (!phase.solved) ...[
                  Text(
                    '時間切れ。全員の負けです',
                    key: const Key('time-over'),
                    textAlign: TextAlign.center,
                    style: textTheme.headlineLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
                Text('インサイダーは', style: textTheme.titleLarge),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    insider.name,
                    key: const Key('insider-name'),
                    style: textTheme.displayLarge?.copyWith(
                      fontWeight: FontWeight.w900,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(height: 32),
                Text('お題', style: textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(
                  state.topic,
                  key: const Key('topic'),
                  textAlign: TextAlign.center,
                  style: textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          FilledButton(
            onPressed: ref.read(gameProvider.notifier).nextRound,
            child: const Text('同じメンバーで次のゲーム'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: ref.read(gameProvider.notifier).changeMembers,
            child: const Text('メンバーを変える'),
          ),
        ],
      ),
    );
  }
}
