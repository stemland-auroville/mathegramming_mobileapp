import 'package:firebase_core/firebase_core.dart';

import '../firebase_options.dart';

Future<void>? _starting;

/// Connects to the "mathegramming" Firebase project, once.
Future<void> startFirebase() =>
    _starting ??= Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
