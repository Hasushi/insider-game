import 'package:material_ui/material_ui.dart';

/// 唯一の強いアクセント色。ボタンとインサイダーの表示に使う。
const accent = Color(0xFFFFA000);
const _background = Color(0xFF0E0F14);

/// 話者ごとの色（プレイヤーの添字順、最大 10 人）。アクセント色とは色相を離している。
const _playerColors = [
  Color(0xFF4FC3F7),
  Color(0xFF81C784),
  Color(0xFFF06292),
  Color(0xFFBA68C8),
  Color(0xFFE57373),
  Color(0xFF4DB6AC),
  Color(0xFFDCE775),
  Color(0xFF7986CB),
  Color(0xFFA1887F),
  Color(0xFFFFF176),
];

Color playerColor(int index) => _playerColors[index % _playerColors.length];

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: accent,
    brightness: Brightness.dark,
  ).copyWith(primary: accent, onPrimary: Colors.black);
  const buttonText = TextStyle(fontSize: 24, fontWeight: FontWeight.bold);
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(20));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: _background,
    textTheme: Typography.material2021().white.apply(
      bodyColor: Colors.white,
      displayColor: Colors.white,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(72),
        textStyle: buttonText,
        shape: shape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(64),
        textStyle: buttonText,
        shape: shape,
        side: const BorderSide(color: Colors.white54, width: 2),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      labelStyle: const TextStyle(fontSize: 18),
      errorStyle: const TextStyle(fontSize: 16),
    ),
    chipTheme: ChipThemeData(
      labelStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
  );
}
