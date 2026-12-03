import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../game/controller.dart';
import '../game/models.dart';
import '../ui/layout.dart';
import '../ui/theme.dart';

/// 同じメンバーで続けるときの、ゲームマスターのお題の入力。
/// 名前と点呼音声は登録済みなので、お題だけを聞く。
class TopicScreen extends ConsumerStatefulWidget {
  const TopicScreen({super.key});

  @override
  ConsumerState<TopicScreen> createState() => _TopicScreenState();
}

class _TopicScreenState extends ConsumerState<TopicScreen> {
  final _topic = TextEditingController();

  @override
  void dispose() {
    _topic.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final master = ref.watch(gameProvider.select((s) => s.playerAt(0)))!;
    final textTheme = Theme.of(context).textTheme;
    final valid = _topic.text.trim().isNotEmpty;

    return ScreenScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              children: [
                Text(
                  seatLabel(0),
                  textAlign: TextAlign.center,
                  style: textTheme.headlineMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${master.name}さん、今回のお題を決めてください',
                  textAlign: TextAlign.center,
                  style: textTheme.titleMedium,
                ),
                const SizedBox(height: 24),
                TextField(
                  key: const Key('topic-field'),
                  controller: _topic,
                  style: const TextStyle(fontSize: 22),
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'お題（ほかの人に見せない）'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: valid
                ? () {
                    FocusScope.of(context).unfocus();
                    ref.read(gameProvider.notifier).setTopic(_topic.text);
                  }
                : null,
            child: const Text('次へ'),
          ),
        ],
      ),
    );
  }
}
