import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'editor_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const SnapApp());
}

/// Palette shared by the native shell. The web side (editor.css) uses the same values.
class Palette {
  static const background = Color(0xFF0E1116);
  static const surface = Color(0xFF181C24);
  static const raised = Color(0xFF1F2430);
  static const outline = Color(0xFF2A303C);
  static const accent = Color(0xFF5B8CFF);
  static const accentSoft = Color(0xFF8FB0FF);
  static const text = Color(0xFFE8EBF2);
  static const muted = Color(0xFF9AA4B5);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Palette.accent,
    brightness: Brightness.dark,
  ).copyWith(
    primary: Palette.accentSoft,
    onPrimary: const Color(0xFF0B1B3F),
    secondary: const Color(0xFF2DD4BF),
    surface: Palette.surface,
    onSurface: Palette.text,
    onSurfaceVariant: Palette.muted,
    outline: Palette.outline,
    outlineVariant: Palette.outline,
    surfaceContainerHighest: Palette.raised,
  );
  const base = TextTheme(
    titleLarge: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -0.2),
    titleMedium: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: 0.1),
    bodyMedium: TextStyle(fontSize: 14, height: 1.35),
    bodySmall: TextStyle(fontSize: 12, height: 1.3, color: Palette.muted),
    labelLarge: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: 0.3),
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Palette.background,
    textTheme: base.apply(bodyColor: Palette.text, displayColor: Palette.text),
    dividerTheme: const DividerThemeData(color: Palette.outline, thickness: 1, space: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: Palette.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 24,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Palette.outline),
      ),
    ),
    listTileTheme: ListTileThemeData(shape: shape, iconColor: Palette.muted),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: shape, padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12)),
    ),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(shape: shape)),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(shape: shape, side: const BorderSide(color: Palette.outline)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Palette.background,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Palette.outline)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Palette.outline)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Palette.accentSoft, width: 1.5)),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: Palette.raised,
      contentTextStyle: const TextStyle(color: Palette.text),
      shape: shape,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Palette.background,
      selectedColor: const Color(0xFF22304F),
      side: const BorderSide(color: Palette.outline),
      labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      showCheckmark: false,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
    }),
  );
}

class SnapApp extends StatelessWidget {
  const SnapApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Snap App',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: const EditorScreen(),
    );
  }
}
