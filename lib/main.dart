import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'editor_screen.dart';
import 'startup.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final startup = Startup.begin();
  // the app manifests already ask for this: no need to wait for it
  SystemChrome.setPreferredOrientations([
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(SnapApp(startup: startup));
}

class SnapApp extends StatelessWidget {
  const SnapApp({super.key, required this.startup});

  final Startup startup;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Snap App',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFD0BCFF),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF141218),
      ),
      home: EditorScreen(startup: startup),
    );
  }
}
