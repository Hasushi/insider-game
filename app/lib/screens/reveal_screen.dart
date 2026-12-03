import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../game/controller.dart';
import '../game/models.dart';
import '../ui/layout.dart';
import '../ui/theme.dart';

/// 役職の確認。カードは最初は伏せてあり、「確認した」で閉じてから次の人へ進む。
class RevealScreen extends ConsumerStatefulWidget {
  const RevealScreen({super.key, required this.seat});

  final int seat;

  @override
  ConsumerState<RevealScreen> createState() => _RevealScreenState();
}

class _RevealScreenState extends ConsumerState<RevealScreen> {
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(gameProvider);
    final index = state.playerIndexAt(widget.seat);
    final player = state.players[index];
    final isInsider = state.roleOf(index) == Role.insider;

    return ScreenScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${player.name}さんの役職',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _shown
                ? _RoleCard(isInsider: isInsider, topic: state.topic)
                : _CoverCard(onTap: () => setState(() => _shown = true)),
          ),
          const SizedBox(height: 16),
          if (_shown)
            FilledButton(
              onPressed: () {
                setState(() => _shown = false);
                ref.read(gameProvider.notifier).finishReveal();
              },
              child: const Text('確認した'),
            )
          else
            const SizedBox(height: 72),
        ],
      ),
    );
  }
}

class _CoverCard extends StatelessWidget {
  const _CoverCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    color: Theme.of(context).colorScheme.surfaceContainerHigh,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(28),
      side: const BorderSide(color: accent, width: 3),
    ),
    child: InkWell(
      onTap: onTap,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.visibility_off, size: 96, color: accent),
            const SizedBox(height: 24),
            Text(
              'タップして役職を確認',
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    ),
  );
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({required this.isInsider, required this.topic});

  final bool isInsider;
  final String topic;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final onCard = isInsider ? Colors.black : Colors.white;
    return Card(
      color: isInsider
          ? accent
          : Theme.of(context).colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isInsider ? Icons.theater_comedy : Icons.groups,
                size: 96,
                color: onCard,
              ),
              const SizedBox(height: 24),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  isInsider ? 'あなたはインサイダーです' : 'あなたは庶民です',
                  style: textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: onCard,
                  ),
                ),
              ),
              if (isInsider) ...[
                const SizedBox(height: 24),
                Text(
                  'お題: $topic',
                  textAlign: TextAlign.center,
                  style: textTheme.headlineLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: onCard,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
