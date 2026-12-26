import 'dart:async';

import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';

import 'firebase_setup.dart';

/// The one place that talks to Firebase Crashlytics.
///
/// Crash reports are sent from release builds on Android and iOS only:
/// Crashlytics has no web version, and debug builds report nothing. The
/// native settings keep collection off until [start] turns it on, so a crash
/// before Flutter starts is not sent from a debug build either.
class CrashlyticsManager {
  CrashlyticsManager._();

  static final instance = CrashlyticsManager._();

  // Custom keys, shown with each report in the Firebase console
  static const keyView = 'view'; // work, output, sprites, projects
  static const keyAction = 'action'; // the action that failed, see EditorScreen._run
  static const keyLibrary = 'library'; // the block library of the open project

  // Reasons for errors the app catches itself
  static const reasonAction = 'An action failed';
  static const reasonStart = 'The app could not start';

  bool _on = false;

  /// Whether reports are being sent.
  bool get isOn => _on;

  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Connects to Firebase and catches the errors Flutter does not handle.
  /// Never throws: the app must start even if Firebase cannot be reached.
  Future<void> start() async {
    if (!_supported) return;
    try {
      await startFirebase();
      await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(kReleaseMode);
      _on = kReleaseMode;
    } catch (error) {
      debugPrint('Crashlytics did not start: $error');
      return;
    }
    if (!_on) return;
    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
    PlatformDispatcher.instance.onError = (error, stack) {
      unawaited(FirebaseCrashlytics.instance.recordError(error, stack, fatal: true));
      return true;
    };
  }

  /// An error the app caught and showed to the user.
  void recordError(Object error, StackTrace? stack, {required String reason}) {
    if (_on) unawaited(FirebaseCrashlytics.instance.recordError(error, stack, reason: reason));
  }

  /// A line of context that is sent with the next report.
  void log(String message) {
    if (_on) unawaited(FirebaseCrashlytics.instance.log(message));
  }

  void setKey(String key, Object value) {
    if (_on) unawaited(FirebaseCrashlytics.instance.setCustomKey(key, value));
  }
}
