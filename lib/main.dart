import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'covering_routes.dart';
import 'about_view.dart';
import 'book_links.dart';
import 'editor_screen.dart';
import 'monitoring/analytics_manager.dart';
import 'monitoring/crashlytics_manager.dart';
import 'startup.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final startup = Startup.begin();
  bookLinks.begin();
  registerSnapLicence();
  await CrashlyticsManager.instance.start();
  await AnalyticsManager.instance.start();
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
      title: 'Mathegramming',
      debugShowCheckedModeBanner: false,
      navigatorObservers: [coveringRoutes],
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFD0BCFF),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF141218),
      ),
      // always the editor: bookLinks takes care of the link the app was opened with
      onGenerateInitialRoutes: (_) => [
        MaterialPageRoute<void>(builder: (_) => EditorScreen(startup: startup)),
      ],
      onGenerateRoute: (_) => null,
    );
  }
}
