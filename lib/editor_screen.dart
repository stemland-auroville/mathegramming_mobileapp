import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'built_in_libraries.dart';
import 'about_view.dart';
import 'book_examples.dart';
import 'book_links.dart';
import 'covering_routes.dart';
import 'dialogs.dart';
import 'monitoring/analytics_manager.dart';
import 'monitoring/crashlytics_manager.dart';
import 'more_menu.dart';
import 'native_dialogs.dart';
import 'projects_view.dart';
import 'rail.dart';
import 'snap_bridge.dart';
import 'snap_page.dart';
import 'startup_picture.dart';
import 'sprites_view.dart';
import 'web_bar.dart';
import 'startup.dart';
import 'store.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.startup});

  final Startup startup;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> with WidgetsBindingObserver {
  late final SnapPage _page = widget.startup.page;
  late final SnapBridge _snap = _page.bridge;
  late final Store _store;
  late final List<Library> _builtIn;

  EditorState _editor = const EditorState();
  String? _projectId;

  /// The example from the book that is open, as long as it is not another project.
  BookExample? _example;

  /// The start-up picture shows only once, not when the editor reloads.
  bool _startedOnce = false;
  bool _ready = false, _moreOpen = false, _projectsOpen = false, _aboutOpen = false, _busy = false;
  final _about = GlobalKey<AboutViewState>();
  bool _spritesOpen = false;
  Uint8List? _sprite;
  final _sprites = GlobalKey<SpritesViewState>();
  String? _startError;
  double _keyboard = 0, _right = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    coveringRoutes.open.addListener(_coveringChanged);
    bookLinks.waiting.addListener(_followLink);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    coveringRoutes.open.removeListener(_coveringChanged);
    bookLinks.waiting.removeListener(_followLink);
    _page.close();
    super.dispose();
  }

  void _coveringChanged() {
    setState(() {});
    _followLink();
  }

  Future<void> _start() async {
    try {
      final (store, builtIn) = await widget.startup.data;
      _store = store;
      _builtIn = builtIn;
      _page.listen(_onMessage);
      await _page.loading;
    } catch (error, stack) {
      CrashlyticsManager.instance.recordError(error, stack, reason: CrashlyticsManager.reasonStart);
      setState(() => _startError = '$error');
    }
  }

  /// iOS can stop the page while the app is in the background. Unsaved work
  /// comes back from the draft.
  Future<void> _reload() async {
    setState(() => _ready = false);
    await _page.reload();
    if (mounted) setState(() {}); // a new web view, if the old one was ended
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_ready) return;
    if (state == AppLifecycleState.resumed) _page.resume();
    if (state == AppLifecycleState.hidden) unawaited(_keepDraft());
  }

  /// The system can close the app at any time once it is out of sight.
  Future<void> _keepDraft() async {
    try {
      await _snap.call('keepDraft');
    } catch (error) {
      debugPrint('draft in the background failed: $error');
    }
  }

  @override
  void didChangeMetrics() {
    if (_ready) _sendMetrics();
  }

  void _sendMetrics() {
    final view = View.of(context);
    final keyboard = view.viewInsets.bottom / view.devicePixelRatio;
    final right = view.viewPadding.right / view.devicePixelRatio;
    if (keyboard != _keyboard) {
      _keyboard = keyboard;
      _snap.call('keyboard', {'height': keyboard});
    }
    if (right != _right) {
      _right = right;
      _snap.call('safeArea', {'right': right});
    }
  }

  // Messages from the editor

  void _onMessage(Map<String, dynamic> message) {
    switch (message['type']) {
      case 'ready':
        _keyboard = _right = 0; // a new page knows nothing yet
        _deskSent = false;
        _sendMetrics();
        _run(_restore);
      case 'gone':
        _reload();
      case 'state':
        setState(() => _editor = EditorState.from(message));
        // from now on, a reload of the web page brings back this work
        if (_editor.edited && _example != null) bookLinks.forgetAddress();
        CrashlyticsManager.instance.setKey(
          CrashlyticsManager.keyView,
          _editor.output ? 'output' : 'work',
        );
      case 'sprite':
        final picture = (message['picture'] as String).split(',').last;
        setState(() => _sprite = base64Decode(picture));
      case 'sprites':
        _openSprites();
      case 'save':
        _run(_save);
      case 'export':
        _run(_export);
      case 'panelWidth':
        unawaited(_store.setPanelWidth((message['value'] as num?)?.toDouble()));
      case 'libraryKnown':
        unawaited(_store.addKnownLibraries(message['pairs'] as Map<String, dynamic>));
      case 'analytics':
        AnalyticsManager.instance.fromEditor(message);
      case 'haptic':
        HapticFeedback.mediumImpact();
      case 'draft':
        unawaited(_saveDraft(message));
      case 'ask':
        // one at a time: an answer can lead to the next question
        _asking = _asking.then((_) => _ask(message));
      case 'saveFile':
        _run(() => _saveFile(message));
      case 'makeVariable':
        _run(_makeVariable);
      case 'deleteVariable':
        _run(() => _deleteVariable((message['names'] as List).cast<String>()));
      case 'libraryMenu':
        _run(() => _libraryMenu(message['name'] as String));
    }
  }

  /// Runs one action at a time and tells the user if it fails.
  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    _busy = true;
    try {
      await action();
    } catch (error, stack) {
      debugPrint('$error');
      CrashlyticsManager.instance.recordError(
        error,
        stack,
        reason: CrashlyticsManager.reasonAction,
      );
      if (mounted) await showMessage(context, 'That did not work', '$error');
    } finally {
      _busy = false;
      _followLink();
    }
  }

  Future<void> _asking = Future.value();
  final _webView = GlobalKey();

  /// Shows one of Snap!'s menus or dialogs, see assets/snap/native_ui.js.
  Future<void> _ask(Map<String, dynamic> message) async {
    Map<String, Object?>? answer;
    try {
      final view = _webView.currentContext?.findRenderObject() as RenderBox?;
      if (!mounted || view == null) return;
      answer = await showAsk(
        context,
        message,
        view.localToGlobal(Offset.zero),
        onNote: (note, instrument) =>
            _snap.call('playNote', {'note': note, 'instrument': instrument}),
        onPreview: (settings) =>
            _snap.call('previewAnswer', {'id': message['id'], 'value': settings}),
      );
    } catch (error) {
      debugPrint('ask failed: $error');
    }
    try {
      await _snap.call('answer', {'id': message['id'], 'value': answer});
    } catch (error) {
      debugPrint('answer failed: $error');
    }
  }

  Future<void> _saveFile(Map<String, dynamic> message) async {
    final saved = await FilePicker.saveFile(
      fileName: (message['name'] as String).replaceAll(RegExp(r'[\\/:*?"<>|]'), '_'),
      bytes: base64Decode(message['data'] as String),
      mimeType: message['mime'] as String,
    );
    if (saved != null) _toast('Saved');
  }

  void _toast(String text) => _snap.call('toast', {'text': text});

  // Projects

  /// What to store for [project]: its library blocks are kept apart, and only
  /// have to be fetched if they are not on this device yet.
  Future<String> _xmlToStore(Map<String, dynamic> project) async {
    final hash = project['shared'] as String?;
    if (hash != null && !await _store.hasShared(hash)) {
      final part = await _snap.call('getShared', {'hash': hash});
      final text = part?['text'] as String?;
      if (text == null) {
        return (await _snap.call('getProject', {'complete': true}))!['xml'] as String;
      }
      await _store.saveShared(hash, text);
    }
    return project['xml'] as String;
  }

  /// Counts saves and switches, after which an older draft is out of date.
  int _draftEra = 0;

  Future<void> _saveDraft(Map<String, dynamic> message) async {
    final era = _draftEra, projectId = _projectId;
    try {
      final xml = await _xmlToStore(message);
      if (era != _draftEra) return;
      await _store.saveDraft(
        Draft(projectId: projectId, name: message['name'] as String? ?? '', xml: xml),
      );
    } catch (error) {
      debugPrint('draft failed: $error');
    }
  }

  Future<void> _clearDraft() {
    _draftEra++;
    return _store.clearDraft();
  }

  Future<void> _restore() async {
    try {
      await _snap.call('setPanelWidth', {'value': _store.panelWidth});
      await _snap.call('knownLibraries', {'pairs': _store.knownLibraries});
      await _addExample();
      final draft = await _store.readDraft();
      final last = _store.project(_store.lastProjectId);
      final example = await _exampleToStartWith();
      if (draft != null) {
        _projectId = _store.project(draft.projectId)?.id;
        await _open({
          'xml': draft.xml,
          'name': draft.name,
          'saved': _projectId != null,
          'edited': true,
        });
        AnalyticsManager.instance.projectOpen(AnalyticsManager.fromReopen);
      } else if (example != null) {
        await _showExample(example);
      } else if (last != null) {
        _projectId = last.id;
        await _open({'xml': await _store.readProject(last.id), 'name': last.name, 'saved': true});
        AnalyticsManager.instance.projectOpen(AnalyticsManager.fromReopen);
      } else {
        await _newProject();
      }
    } catch (error) {
      // never lock the user out of the app because of one bad file
      debugPrint('restore failed: $error');
      await _newProject();
    } finally {
      setState(() => _ready = _startedOnce = true);
    }
  }

  static const _exampleName = 'Frog on the number line';

  Future<void> _addExample() async {
    if (_store.hasExample) return;
    const name = _exampleName;
    try {
      final picture = await rootBundle.load('assets/examples/$name.png');
      await _store.addExample(
        name,
        await rootBundle.loadString('assets/examples/$name.xml'),
        picture.buffer.asUint8List(picture.offsetInBytes, picture.lengthInBytes),
      );
    } catch (error) {
      debugPrint('example failed: $error'); // the app works without it
    }
  }

  /// What every new project has.
  Future<List<Library>> _libraries() async => [
    ..._builtIn,
    for (final name in _store.libraries) {'name': name, 'xml': await _store.readLibrary(name)},
  ];

  Future<void> _newProject() async {
    final result = await _snap.call('newProject', {'libraries': await _libraries()});
    _leftExample();
    await _switchedTo(null);
    _reportFailed(result);
  }

  Future<void> _open(Map<String, Object?> project) async {
    final result = await _snap.call('openProject', {...project, 'libraries': _builtIn});
    _leftExample();
    _reportFailed(result);
  }

  void _reportFailed(Map<String, dynamic>? result) {
    final failed = (result?['failed'] as List? ?? []).join(', ');
    if (failed.isNotEmpty) _toast('Could not load: $failed');
  }

  Future<void> _switchedTo(String? id) async {
    _projectId = id;
    await _clearDraft();
    await _store.setLastProject(id);
    setState(() => _projectsOpen = _spritesOpen = false);
  }

  // Examples from the book

  /// The one of a link that opened the app, or the one that was open before the
  /// editor had to reload. If a link has none here, [_followLink] handles it later.
  Future<BookExample?> _exampleToStartWith() async {
    final id = bookLinks.waiting.value;
    return id == null ? _example : await bundledExample(id);
  }

  /// Opens the example of the link that was clicked last, when nothing else is
  /// going on. A dialog that is open comes first.
  void _followLink() {
    if (!mounted || !_ready || _busy || coveringRoutes.open.value > 0) return;
    final id = bookLinks.waiting.value;
    if (id != null) _run(() => _openLinked(id));
  }

  Future<void> _openLinked(String id) async {
    bookLinks.done(id);
    final example = await _findExample(id);
    if (example == null || !await _mayLeaveProject(forExample: true)) {
      if (_example == null) bookLinks.forgetAddress();
      return;
    }
    await _showExample(example);
  }

  /// Null after telling the user that there is none.
  Future<BookExample?> _findExample(String id) async {
    while (true) {
      try {
        final example = await bundledExample(id) ?? await newerExample(id);
        if (example == null && mounted) {
          await showMessage(
            context,
            'No example yet',
            'This picture from the book does not have an example in Mathegramming yet.',
          );
        }
        return example;
      } on Exception catch (error) {
        debugPrint('example failed: $error');
        if (!mounted) return null;
        final again = await confirm(
          context,
          title: 'This example could not be opened',
          text: 'Check the internet and try again. Your project is still here.',
          action: 'Try again',
          cancel: 'Close',
        );
        if (!again) return null;
      }
    }
  }

  /// Opens [example] as a new project. Closing the app without changing it
  /// brings back the last saved project, so that one stays noted.
  Future<void> _showExample(BookExample example) async {
    bookLinks.done(example.id);
    await _sendDesk(); // before it opens: this layout starts with the block panel open
    final result = await _snap.call('openExample', {
      'xml': example.xml,
      'name': example.title,
      'libraries': await _libraries(),
    });
    _example = example;
    _projectId = null;
    await _clearDraft();
    setState(() => _moreOpen = _projectsOpen = _aboutOpen = _spritesOpen = false);
    AnalyticsManager.instance.projectOpen(AnalyticsManager.fromExample);
    if (result?['outdated'] == true) {
      _toast('Some blocks are missing. Please update Mathegramming.');
    } else {
      _toast('Example from the book. Press the flag to run it.');
    }
  }

  void _leftExample() {
    _example = null;
    bookLinks.forgetAddress();
  }

  /// What the Save button shows: a wheel while saving (only if it takes more
  /// than 0.2 s), then a tick for 1.5 s.
  SaveState _saveState = SaveState.idle;
  Timer? _saveTimer;

  void _showSave(SaveState state) {
    _saveTimer?.cancel();
    if (state == SaveState.busy) {
      _saveTimer = Timer(const Duration(milliseconds: 200), () => _setSave(SaveState.busy));
      return;
    }
    _setSave(state);
    if (state == SaveState.done) {
      _saveTimer = Timer(const Duration(milliseconds: 1500), () => _setSave(SaveState.idle));
    }
  }

  void _setSave(SaveState state) {
    if (!mounted) return;
    setState(() => _saveState = state);
    unawaited(_snap.call('saving', {'state': state.name}));
  }

  Future<bool> _save() async {
    var name = _editor.name;
    if (_projectId == null) {
      final chosen = await askForText(
        context,
        title: 'Save project',
        label: 'Project name',
        action: 'Save',
        initial: name == 'Untitled' ? '' : name,
      );
      if (chosen == null) return false;
      name = _store.freeName(chosen);
    }
    _showSave(SaveState.busy);
    try {
      final project = (await _snap.call('getProject', {'name': name}))!;
      AnalyticsManager.instance.projectSave(firstSave: _projectId == null);
      _projectId = await _store.saveProject(
        id: _projectId,
        name: project['name'] as String,
        xml: await _xmlToStore(project),
        thumbnail: UriData.parse(project['thumbnail'] as String).contentAsBytes(),
      );
      await _clearDraft();
      await _store.setLastProject(_projectId);
      await _snap.call('markSaved', {'version': project['version']});
    } catch (error, stack) {
      _showSave(SaveState.idle);
      CrashlyticsManager.instance.recordError(
        error,
        stack,
        reason: CrashlyticsManager.reasonAction,
      );
      _toast("Couldn't save. Try again.");
      return false;
    }
    _showSave(SaveState.done);
    return true;
  }

  Future<void> _export() async {
    final project = (await _snap.call('getProject', {'complete': true}))!;
    final name = (project['name'] as String? ?? '').replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final saved = await FilePicker.saveFile(
      fileName: '${name.isEmpty ? 'Untitled' : name}.xml',
      bytes: utf8.encode(project['xml'] as String),
      mimeType: 'text/xml',
    );
    if (saved != null) {
      AnalyticsManager.instance.projectExport();
      _toast('Exported');
    }
  }

  /// Offers to save unsaved work. False if the user wants to stay here.
  Future<bool> _mayLeaveProject({bool forExample = false}) async {
    if (!_editor.edited) return true;
    return switch (await askToSave(context, _editor.name, forExample: forExample)) {
      SaveChoice.save => await _save(),
      SaveChoice.discard => true,
      null => false,
    };
  }

  Future<void> _openProject(SavedProject project) async {
    if (project.id == _projectId) {
      setState(() => _projectsOpen = false);
      return;
    }
    if (!await _mayLeaveProject()) return;
    await _open({'xml': await _store.readProject(project.id), 'name': project.name, 'saved': true});
    AnalyticsManager.instance.projectOpen(
      project.name == _exampleName ? AnalyticsManager.fromExample : AnalyticsManager.fromMyProjects,
    );
    await _switchedTo(project.id);
  }

  Future<void> _startNewProject(String from) async {
    setState(() => _moreOpen = false);
    if (!await _mayLeaveProject()) return;
    await _newProject();
    AnalyticsManager.instance.projectNew(from);
  }

  Future<void> _deleteProject(SavedProject project) async {
    final sure = await confirm(
      context,
      title: 'Delete "${project.name}"?',
      text: 'It is removed from this device. This cannot be undone.',
      action: 'Delete',
    );
    if (!sure) return;
    await _store.deleteProject(project.id);
    AnalyticsManager.instance.projectDelete();
    if (project.id == _projectId) {
      _projectId = null;
      await _store.setLastProject(null);
      await _snap.call('forgetFile');
    }
    setState(() {});
  }

  Future<(String name, String text)?> _pickXml() async {
    final file = await FilePicker.pickFile();
    if (file == null) return null;
    return (
      file.name.replaceFirst(RegExp(r'\.xml$', caseSensitive: false), ''),
      utf8.decode(await file.readAsBytes(), allowMalformed: true),
    );
  }

  Future<void> _importProject() async {
    setState(() => _moreOpen = false);
    final file = await _pickXml();
    if (file == null || !await _mayLeaveProject()) return;
    await _open({'name': file.$1, 'xml': file.$2, 'edited': true});
    AnalyticsManager.instance.projectImport();
    await _switchedTo(null);
  }

  // Libraries

  Future<void> _libraryMenu(String category) async {
    final name = _store.libraryWith(category);
    if (name == null) return; // built in, or only part of this project
    final sure = await confirm(
      context,
      title: 'Stop adding "$name" to new projects?',
      text: 'It stays in this project and in projects you have already saved.',
      action: 'Stop adding',
    );
    if (!sure) return;
    await _store.removeLibrary(name);
    _toast('$name is no longer added to new projects');
  }

  // Variables

  Future<void> _makeVariable() async {
    final variable = await askForVariable(context);
    if (variable == null) return;
    await _snap.call('addVariable', {'name': variable.name, 'global': variable.forAll});
  }

  Future<void> _deleteVariable(List<String> names) async {
    final name = await pickOne(context, title: 'Delete a variable', options: names);
    if (name != null) await _snap.call('deleteVariable', {'name': name});
  }

  // Layout

  void _editorAction(String method) {
    if (!_ready) return;
    setState(() {
      _moreOpen = false;
      _projectsOpen = false;
      _aboutOpen = false;
      _spritesOpen = false;
    });
    _snap.call(method);
  }

  void _openSprites() {
    if (!_ready) return;
    // the working screen comes back after the list, also from Output
    if (_editor.output) _snap.call('work');
    setState(() {
      _moreOpen = false;
      _projectsOpen = false;
      _aboutOpen = false;
      _spritesOpen = true;
    });
  }

  void _back() {
    if (_spritesOpen && !_moreOpen) {
      if (!(_sprites.currentState?.back() ?? false)) setState(() => _spritesOpen = false);
    } else if (_aboutOpen && !_moreOpen) {
      if (!(_about.currentState?.back() ?? false)) setState(() => _aboutOpen = false);
    } else if (_moreOpen || _projectsOpen) {
      setState(() => _moreOpen ? _moreOpen = false : _projectsOpen = false);
    } else if (_editor.output) {
      _snap.call('work');
    } else if (_editor.panel) {
      _snap.call('blocks');
    } else if (kIsWeb && _example != null && !_editor.edited) {
      _close(); // back to the book
    } else if (_lastBack case final last? when last.elapsed < _backAgain) {
      _close();
    } else {
      _lastBack = Stopwatch()..start();
      _toast('Press back again to close the app');
    }
  }

  static const _backAgain = Duration(milliseconds: 2500); // as long as the toast shows
  Stopwatch? _lastBack;
  bool _closing = false;

  /// Closes the app. Changes of the last seconds may not be in the draft yet.
  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    try {
      if (_editor.edited) {
        final project = await _snap.call('getProject').timeout(const Duration(seconds: 8));
        _draftEra++; // older drafts that are still on their way are out of date
        await _saveDraft(project!);
      }
    } catch (error) {
      debugPrint('draft before closing failed: $error');
    }
    _closing = false;
    await SystemNavigator.pop();
  }

  /// The web version in a large window shows the stage beside the scripts.
  bool _wide = false, _deskSent = false;

  void _syncDesk() {
    if (_ready) _sendDesk();
  }

  Future<void> _sendDesk() async {
    if (_deskSent == _wide) return;
    _deskSent = _wide;
    await _snap.call('desk', {'on': _wide});
  }

  Future<void> _renameProject(SavedProject project) async {
    final wanted = await askForText(
      context,
      title: 'Rename project',
      label: 'Project name',
      action: 'Rename',
      initial: project.name,
    );
    if (wanted == null || wanted.trim().isEmpty || wanted == project.name) return;
    final name = _store.freeName(wanted.trim());
    await _store.renameProject(project.id, name);
    if (project.id == _projectId) await _snap.call('renameProject', {'name': name});
    setState(() {});
  }

  /// Saves a copy where the user picks it: Google Drive, Downloads, files...
  Future<void> _saveCopy(SavedProject project) async {
    final xml = await _store.readProject(project.id);
    final saved = await FilePicker.saveFile(
      fileName: '${project.name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')}.xml',
      bytes: utf8.encode(xml),
      mimeType: 'text/xml',
    );
    if (saved != null) {
      AnalyticsManager.instance.projectExport();
      _toast('Copy saved');
    }
  }

  @override
  Widget build(BuildContext context) {
    _wide = kIsWeb && MediaQuery.sizeOf(context).width >= 1000;
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncDesk());
    final railWidth = Rail.widthFor(wide: _wide);
    if (_ready && !_spritesOpen) {
      // the Sprites screen reports its own screens
      AnalyticsManager.instance.screen(
        _aboutOpen
            ? AnalyticsManager.screenAbout
            : _projectsOpen
            ? AnalyticsManager.screenMyProjects
            : _editor.output
            ? AnalyticsManager.screenOutput
            : _editor.editing
            ? AnalyticsManager.screenBlockEditor
            : AnalyticsManager.screenWork,
      );
    }
    _page.setInteractive(
      !_moreOpen &&
          !_projectsOpen &&
          !_aboutOpen &&
          !_spritesOpen &&
          coveringRoutes.open.value == 0,
    );
    return PopScope(
      canPop: !_ready, // while it starts, or if it could not
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: Stack(
          fit: StackFit.expand,
          children: [
            SafeArea(
              top: false,
              right: false,
              bottom: false,
              child: Column(
                children: [
                  if (_wide)
                    WebBar(
                      name: _editor.name,
                      saved: _editor.saved,
                      saveState: _saveState,
                      fromBook: _example != null,
                      onNew: () => _run(() => _startNewProject(AnalyticsManager.fromWebBar)),
                      onOpen: () => _run(_importProject),
                      onDownload: () => _run(_export),
                      onSave: () => _run(_save),
                    ),
                  Expanded(child: _main(railWidth)),
                ],
              ),
            ),
            // the start-up picture on phones and tablets, until the editor is ready
            if (!kIsWeb && !_startedOnce && _startError == null) const StartupPicture(),
          ],
        ),
      ),
    );
  }

  Widget _main(double railWidth) {
    return Stack(
      children: [
        Row(
          children: [
            Rail(
              wide: _wide,
              sprite: _sprite,
              blocksOn: _editor.panel && !_editor.output && !_projectsOpen && !_spritesOpen,
              spritesOn: _spritesOpen,
              outputOn: _editor.output && !_projectsOpen && !_spritesOpen,
              moreOn: _moreOpen || _projectsOpen || _aboutOpen,
              // from other screens, Blocks and Output always show theirs
              onBlocks: () => _editorAction(
                _projectsOpen || _aboutOpen || _spritesOpen ? 'showBlocks' : 'blocks',
              ),
              onSprites: () => _spritesOpen ? setState(() => _spritesOpen = false) : _openSprites(),
              onOutput: () => _editorAction(
                _projectsOpen || _aboutOpen || _spritesOpen ? 'showOutput' : 'output',
              ),
              onRun: () {
                AnalyticsManager.instance.programRun(AnalyticsManager.fromRail);
                _editorAction('run');
              },
              onMore: () {
                if (_ready) setState(() => _moreOpen = !_moreOpen);
              },
            ),
            Expanded(child: _content()),
          ],
        ),
        if (_moreOpen) ...[
          Positioned.fill(
            left: railWidth,
            child: GestureDetector(
              onTap: () => setState(() => _moreOpen = false),
              child: const ColoredBox(color: Color(0x59000000)),
            ),
          ),
          Positioned(
            left: railWidth + 8,
            bottom: 24,
            child: MoreMenu(
              onNewProject: () => _run(() => _startNewProject(AnalyticsManager.fromMenu)),
              onImportProject: () => _run(_importProject),
              onProjects: () => setState(() {
                _moreOpen = false;
                _spritesOpen = false;
                _projectsOpen = true;
              }),
              onAbout: () => setState(() {
                _moreOpen = false;
                _spritesOpen = false;
                _projectsOpen = false;
                _aboutOpen = true;
              }),
            ),
          ),
        ],
      ],
    );
  }

  Widget _content() {
    return Stack(
      fit: StackFit.expand,
      children: [
        _page.view(_webView),
        // Hides the web view until it has something to show: Android draws an
        // empty one in white. No animation here, as one above a web view can
        // hold the page back for seconds.
        if (!_ready)
          ColoredBox(
            color: const Color(0xFF2F2F33),
            child: Center(
              child: Text(
                _startError == null ? 'Opening…' : 'Mathegramming could not start.\n$_startError',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: Color(0xFFCAC4D0)),
              ),
            ),
          ),
        if (_spritesOpen)
          SpritesView(
            key: _sprites,
            snap: _snap,
            onClose: () => setState(() => _spritesOpen = false),
          ),
        if (_aboutOpen) AboutView(key: _about, onClose: () => setState(() => _aboutOpen = false)),
        if (_projectsOpen)
          ProjectsView(
            store: _store,
            openId: _projectId,
            onOpen: (project) => _run(() => _openProject(project)),
            onDelete: (project) => _run(() => _deleteProject(project)),
            onImport: () => _run(_importProject),
            onClose: () => setState(() => _projectsOpen = false),
            inBrowser: kIsWeb,
            onNew: kIsWeb
                ? () => _run(() => _startNewProject(AnalyticsManager.fromMyProjects))
                : null,
            onSaveCopy: (project) => _run(() => _saveCopy(project)),
            onRename: (project) => _run(() => _renameProject(project)),
          ),
      ],
    );
  }
}
