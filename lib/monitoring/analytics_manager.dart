import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'firebase_setup.dart';

/// The one place that talks to Google Analytics for Firebase.
///
/// Nothing is sent unless [collectionAllowed] is true, and never from a debug
/// build. Events carry no names, emails, dates of birth, places, project names
/// or anything a user typed. The app has no accounts. Children use the app, so
/// advertising IDs and ad personalisation are off: in the native settings, and
/// in [start], which also covers the web.
class AnalyticsManager {
  AnalyticsManager._();

  static final instance = AnalyticsManager._();

  /// The switch for every event below. What is collected must match "Usage
  /// statistics" in the privacy policy, web/privacy/index.html.
  static const collectionAllowed = true;

  /// Settings of Google's script on the web: no advertising features, and no
  /// page view when it loads ([screen] reports the screens). "Enhanced
  /// measurement" in Google Analytics can still add page views.
  static const _webOptions = {
    'config': {
      'allow_google_signals': false,
      'allow_ad_personalization_signals': false,
      'send_page_view': false,
    },
  };

  // Screens
  static const screenWork = 'work';
  static const screenOutput = 'output';
  static const screenBlockEditor = 'block_editor';
  static const screenSprites = 'sprites';
  static const screenCostumes = 'costumes';
  static const screenDrawing = 'drawing';
  static const screenMyProjects = 'my_projects';
  static const screenAbout = 'about';

  // Events
  static const eventProjectNew = 'project_new';
  static const eventProjectOpen = 'project_open';
  static const eventProjectSave = 'project_save';
  static const eventProjectExport = 'project_export';
  static const eventProjectImport = 'project_import';
  static const eventProjectDelete = 'project_delete';
  static const eventProgramRun = 'program_run';
  static const eventProgramStop = 'program_stop';
  static const eventProgramError = 'program_error';
  static const eventBlockCategoryOpen = 'block_category_open';
  static const eventBlockUsed = 'block_used';
  static const eventFirstBlockAdded = 'first_block_added';
  static const eventCustomBlockMade = 'custom_block_made';
  static const eventSpriteAdd = 'sprite_add';
  static const eventCostumeAdd = 'costume_add';
  static const eventLibraryImport = 'library_import';

  // Parameters
  static const paramSource = 'source';
  static const paramFrom = 'from';
  static const paramFirstSave = 'first_save';
  static const paramCategory = 'category';
  static const paramBlockName = 'block_name';
  static const paramLibrary = 'library';

  // Values
  static const fromMenu = 'menu';
  static const fromMyProjects = 'my_projects';
  static const fromWebBar = 'web_bar';
  static const fromExample = 'example';
  static const fromImport = 'imported';
  static const fromReopen = 'reopened';
  static const fromRail = 'rail';
  static const fromStageButton = 'stage_button';
  static const sourceArrow = 'arrow';
  static const sourceDraw = 'draw';
  static const sourcePhotos = 'photos';
  static const sourceCamera = 'camera';
  static const libraryOwnFile = 'own_file';

  /// What the editor page may report, and with which parameters, see
  /// assets/snap/editor.js: anything else it sends is dropped.
  static const _fromEditor = {
    eventBlockUsed: {paramBlockName, paramCategory, paramSource},
    eventFirstBlockAdded: <String>{},
    eventCustomBlockMade: <String>{},
    eventBlockCategoryOpen: {paramCategory},
    eventProgramError: {paramCategory},
    eventProgramRun: {paramFrom},
    eventProgramStop: {paramFrom},
  };

  FirebaseAnalytics? _analytics;
  String? _screen;

  /// Whether events are being sent.
  bool get isOn => _analytics != null;

  Future<void> start() async {
    if (!kReleaseMode || !collectionAllowed) return;
    try {
      await startFirebase();
      final analytics = FirebaseAnalytics.instanceFor(
        app: Firebase.app(),
        webOptions: kIsWeb ? _webOptions : null,
      );
      await analytics.setConsent(
        adStorageConsentGranted: false,
        adUserDataConsentGranted: false,
        adPersonalizationSignalsConsentGranted: false,
      );
      await analytics.setAnalyticsCollectionEnabled(true);
      _analytics = analytics;
    } catch (error) {
      debugPrint('Analytics did not start: $error');
    }
  }

  /// The screen on top; repeats of the same screen are left out.
  void screen(String name) {
    if (name == _screen) return;
    _screen = name;
    final analytics = _analytics;
    if (analytics != null) unawaited(analytics.logScreenView(screenName: name));
  }

  void event(String name, [Map<String, Object> parameters = const {}]) {
    final analytics = _analytics;
    if (analytics == null) return;
    unawaited(
      analytics.logEvent(
        name: name,
        parameters: {
          for (final MapEntry(:key, :value) in parameters.entries)
            // Google keeps at most 100 characters of a value
            key: value is String && value.length > 100 ? value.substring(0, 100) : value,
        },
      ),
    );
  }

  /// An event from the editor page.
  void fromEditor(Map<String, dynamic> message) {
    final name = message['name'];
    final allowed = _fromEditor[name];
    if (name is! String || allowed == null) return;
    final parameters = message['params'];
    event(name, {
      if (parameters is Map)
        for (final MapEntry(:key, :value) in parameters.entries)
          if (allowed.contains(key) && (value is String || value is num)) key as String: value,
    });
  }

  // The app's own events

  void projectNew(String from) => event(eventProjectNew, {paramFrom: from});

  void projectOpen(String from) => event(eventProjectOpen, {paramFrom: from});

  void projectSave({required bool firstSave}) =>
      event(eventProjectSave, {paramFirstSave: firstSave ? 'yes' : 'no'});

  void projectExport() => event(eventProjectExport);

  void projectImport() => event(eventProjectImport);

  void projectDelete() => event(eventProjectDelete);

  void programRun(String from) => event(eventProgramRun, {paramFrom: from});

  void programStop(String from) => event(eventProgramStop, {paramFrom: from});

  void spriteAdd(String source) => event(eventSpriteAdd, {paramSource: source});

  void costumeAdd(String source) => event(eventCostumeAdd, {paramSource: source});

  void libraryImport() => event(eventLibraryImport, {paramLibrary: libraryOwnFile});
}
