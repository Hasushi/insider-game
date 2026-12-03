import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../game/controller.dart';
import '../game/models.dart';
import '../ui/layout.dart';
import '../ui/theme.dart';

class HandoffScreen extends ConsumerWidget {
  const HandoffScreen({super.key, required this.phase});

  final HandoffPhase phase;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allReady = phase.isAllReady(
      ref.watch(gameProvider.select((s) => s.settings)),
    );
    // 登録済みの人には名前で、まだの人（1 ゲーム目の登録前）には席の呼び名で渡す。
    final player = ref.watch(
      gameProvider.select((s) => s.playerAt(phase.seat)),
    );
    final who = switch (player) {
      null => seatLabel(phase.seat),
      Player(:final name) when phase.seat == 0 => '$nameさん（ゲームマスター）',
      Player(:final name) => '$nameさん',
    };
    // 文の切れ目で改行する。FittedBox が、長い名前のときだけ縮める。
    final message = allReady
        ? '全員の準備ができました。\nスマホをテーブルの\n真ん中に置いてください'
        : '$whoに\nスマホを渡してください';

    return ScreenScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  allReady ? Icons.table_restaurant : Icons.phone_android,
                  size: 96,
                  color: accent,
                ),
                const SizedBox(height: 32),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    message,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),
          FilledButton(
            onPressed: ref.read(gameProvider.notifier).finishHandoff,
            child: const Text('準備OK'),
          ),
        ],
      ),
    );
  }
}
