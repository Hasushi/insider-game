import 'package:material_ui/material_ui.dart';

/// どの画面も、同じ余白で SafeArea の中に置く。
class ScreenScaffold extends StatelessWidget {
  const ScreenScaffold({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Padding(padding: const EdgeInsets.all(24), child: child),
    ),
  );
}
