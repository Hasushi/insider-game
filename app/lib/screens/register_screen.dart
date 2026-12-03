import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../game/controller.dart';
import '../game/models.dart';
import '../game/transitions.dart';
import '../services/voice_recorder.dart';
import '../ui/layout.dart';
import '../ui/stopper.dart';
import '../ui/theme.dart';

const _maxSample = Duration(seconds: 6);
const _minSample = Duration(milliseconds: 1500);

enum _Sample { none, recording, done }

/// 名前と点呼音声（ゲームマスターはお題も）を登録する。
/// 点呼音声は、あとで文字起こしがその人の声を聞き分けるための手がかりになる。
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, required this.seat});

  final int seat;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _name = TextEditingController();
  final _topic = TextEditingController();
  late final VoiceRecorder _recorder = ref.read(voiceRecorderProvider);
  late final Stopper _stopper = Stopper(onTick: _onTick);
  StreamSubscription<double>? _levelSub;

  _Sample _sample = _Sample.none;
  Recording? _recording;
  Duration _length = Duration.zero;
  double _level = 0;
  bool _busy = false;
  String? _notice;

  bool get _isMaster => widget.seat == 0;

  @override
  void dispose() {
    _stopper.dispose();
    _levelSub?.cancel();
    if (_sample == _Sample.recording) _recorder.stop().ignore();
    _name.dispose();
    _topic.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    if (_busy) return;
    _busy = true;
    try {
      if (!await _recorder.requestPermission()) {
        _setNotice('マイクの許可が必要です。許可ダイアログで「許可」を選ぶか、端末の設定からこのアプリのマイクを許可してください');
        return;
      }
      await _recorder.start();
    } on Object {
      _setNotice('録音を始められませんでした。もう一度試してください');
      return;
    } finally {
      _busy = false;
    }
    if (!mounted) return;
    _levelSub = _recorder.levels().listen((l) => setState(() => _level = l));
    _stopper.reset();
    _stopper.start();
    setState(() {
      _sample = _Sample.recording;
      _recording = null;
      _notice = null;
      _length = Duration.zero;
    });
  }

  void _onTick() {
    if (_stopper.elapsed >= _maxSample) {
      _stopRecording();
    } else {
      setState(() => _length = _stopper.elapsed);
    }
  }

  Future<void> _stopRecording() async {
    if (_sample != _Sample.recording || _busy) return;
    _busy = true;
    _stopper.pause();
    final length = _stopper.elapsed;
    unawaited(_levelSub?.cancel());
    try {
      final recording = await _recorder.stop();
      if (!mounted) return;
      setState(() {
        _level = 0;
        _length = length;
        if (length < _minSample) {
          _sample = _Sample.none;
          _notice = '録音が短すぎます。1.5秒以上、もう一度録音してください';
        } else {
          _sample = _Sample.done;
          _recording = recording;
        }
      });
    } on Object {
      _setNotice('録音を保存できませんでした。もう一度試してください');
    } finally {
      _busy = false;
    }
  }

  void _setNotice(String message) {
    if (!mounted) return;
    setState(() {
      _sample = _Sample.none;
      _notice = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final taken = ref.watch(
      gameProvider.select((s) => s.players.map((p) => p.name).toList()),
    );
    final textTheme = Theme.of(context).textTheme;
    final nameError = _name.text.isEmpty
        ? null
        : validateName(_name.text, taken);
    final nameValid = validateName(_name.text, taken) == null;
    final topicValid = !_isMaster || _topic.text.trim().isNotEmpty;
    final canSubmit = nameValid && topicValid && _sample == _Sample.done;
    final shownName = _name.text.trim().isEmpty ? '（名前）' : _name.text.trim();
    final line = _isMaster
        ? '$shownNameです。ゲームマスターをやります。'
        : '$shownNameです。よろしくお願いします。';

    return ScreenScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ListView(
              children: [
                Text(
                  seatLabel(widget.seat),
                  textAlign: TextAlign.center,
                  style: textTheme.headlineMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                TextField(
                  key: const Key('name-field'),
                  controller: _name,
                  style: const TextStyle(fontSize: 22),
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: 'あなたの名前',
                    errorText: switch (nameError) {
                      NameError.tooLong => '$maxNameLength文字以内で入力してください',
                      NameError.duplicate => 'ほかの人と同じ名前は使えません',
                      _ => null,
                    },
                  ),
                ),
                if (_isMaster) ...[
                  const SizedBox(height: 16),
                  TextField(
                    key: const Key('topic-field'),
                    controller: _topic,
                    style: const TextStyle(fontSize: 22),
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'お題（ほかの人に見せない）',
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                Text('次の文を声に出して読んでください', style: textTheme.titleMedium),
                const SizedBox(height: 8),
                Card(
                  margin: EdgeInsets.zero,
                  color: Theme.of(context).colorScheme.surfaceContainerHigh,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      '「$line」',
                      key: const Key('read-aloud-line'),
                      style: textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ..._recorderControls(context),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: canSubmit
                ? () {
                    FocusScope.of(context).unfocus();
                    ref
                        .read(gameProvider.notifier)
                        .register(
                          name: _name.text,
                          voicePath: _recording!.path,
                          topic: _isMaster ? _topic.text : null,
                        );
                  }
                : null,
            child: const Text('次へ'),
          ),
        ],
      ),
    );
  }

  List<Widget> _recorderControls(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return [
      switch (_sample) {
        _Sample.none => OutlinedButton.icon(
          key: const Key('record-button'),
          onPressed: _startRecording,
          icon: const Icon(Icons.mic, size: 32),
          label: const Text('録音する'),
        ),
        _Sample.recording => FilledButton.icon(
          key: const Key('record-button'),
          style: FilledButton.styleFrom(
            backgroundColor: scheme.error,
            foregroundColor: scheme.onError,
          ),
          onPressed: _stopRecording,
          icon: const Icon(Icons.stop, size: 32),
          label: const Text('録音を止める'),
        ),
        _Sample.done => OutlinedButton.icon(
          key: const Key('record-button'),
          onPressed: _startRecording,
          icon: const Icon(Icons.replay, size: 32),
          label: const Text('録音し直す'),
        ),
      },
      const SizedBox(height: 12),
      switch (_sample) {
        _Sample.recording => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinearProgressIndicator(
              key: const Key('level-meter'),
              value: _level,
              minHeight: 20,
              borderRadius: BorderRadius.circular(10),
            ),
            const SizedBox(height: 8),
            Text(
              '録音中 ${_seconds(_length)} / ${_seconds(_maxSample)}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
        _Sample.done => Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle, color: Colors.greenAccent),
            const SizedBox(width: 8),
            Text(
              '録音できました（${_seconds(_length)}）',
              key: const Key('sample-ok'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
        _Sample.none => Text(
          '最大 6 秒で自動的に止まります',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
      },
      // 警告だけで、「次へ」は止めない。-40 dBFS は経験則の値で、静かな声の人もいる。
      if (_sample == _Sample.done && isSilent(_recording!)) ...[
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.warning_amber, color: accent),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                '声がほとんど録音できていません。マイクに近づいて録音し直してください',
                key: Key('quiet-warning'),
                style: TextStyle(color: accent, fontSize: 18),
              ),
            ),
          ],
        ),
      ],
      if (_notice case final notice?) ...[
        const SizedBox(height: 12),
        Text(
          notice,
          key: const Key('notice'),
          style: TextStyle(color: scheme.error, fontSize: 18),
        ),
      ],
    ];
  }
}

String _seconds(Duration d) =>
    '${(d.inMilliseconds / 1000).toStringAsFixed(1)}秒';
