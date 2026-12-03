import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../game/controller.dart';
import '../game/models.dart';
import '../ui/layout.dart';
import '../ui/theme.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(gameProvider.select((s) => s.settings));
    final controller = ref.read(gameProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return ScreenScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              children: [
                const SizedBox(height: 16),
                Text(
                  'インサイダー',
                  textAlign: TextAlign.center,
                  style: textTheme.displaySmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'お題を当てて、紛れ込んだ裏切り者を見つけよう',
                  textAlign: TextAlign.center,
                  style: textTheme.titleMedium,
                ),
                const SizedBox(height: 32),
                _StepperRow(
                  id: 'playerCount',
                  label: '参加人数（ゲームマスターを除く）',
                  unit: '人',
                  value: settings.playerCount,
                  min: GameSettings.minPlayers,
                  max: GameSettings.maxPlayers,
                  onChanged: (v) => controller.updateSettings(
                    settings.copyWith(playerCount: v),
                  ),
                ),
                _StepperRow(
                  id: 'quizLimit',
                  label: 'クイズの制限時間',
                  unit: '分',
                  value: settings.quizLimit.inMinutes,
                  min: GameSettings.minMinutes,
                  max: GameSettings.maxMinutes,
                  onChanged: (v) => controller.updateSettings(
                    settings.copyWith(quizLimit: Duration(minutes: v)),
                  ),
                ),
                _StepperRow(
                  id: 'discussionLimit',
                  label: '議論の制限時間',
                  unit: '分',
                  value: settings.discussionLimit.inMinutes,
                  min: GameSettings.minMinutes,
                  max: GameSettings.maxMinutes,
                  onChanged: (v) => controller.updateSettings(
                    settings.copyWith(discussionLimit: Duration(minutes: v)),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: controller.start, child: const Text('はじめる')),
        ],
      ),
    );
  }
}

class _StepperRow extends StatelessWidget {
  const _StepperRow({
    required this.id,
    required this.label,
    required this.unit,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String id;
  final String label;
  final String unit;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: textTheme.titleMedium),
            const SizedBox(height: 8),
            Row(
              children: [
                _RoundButton(
                  key: Key('$id-minus'),
                  icon: Icons.remove,
                  tooltip: '減らす',
                  onPressed: value > min ? () => onChanged(value - 1) : null,
                ),
                Expanded(
                  child: Text(
                    '$value$unit',
                    key: Key('$id-value'),
                    textAlign: TextAlign.center,
                    style: textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                _RoundButton(
                  key: Key('$id-plus'),
                  icon: Icons.add,
                  tooltip: '増やす',
                  onPressed: value < max ? () => onChanged(value + 1) : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => IconButton.filledTonal(
    iconSize: 36,
    constraints: const BoxConstraints.tightFor(width: 64, height: 64),
    onPressed: onPressed,
    icon: Icon(icon),
    tooltip: tooltip,
  );
}
