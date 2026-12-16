import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import 'built_in_libraries.dart';
import 'dialogs.dart';
import 'examples.dart';
import 'examples_dialog.dart';
import 'more_menu.dart';
import 'projects_view.dart';
import 'rail.dart';
import 'snap_bridge.dart';
import 'snap_server.dart';
import 'store.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> with WidgetsBindingObserver {
  final _server = SnapServer();
  final _web = WebViewController();
  late final _snap = SnapBridge(_web, _onMessage);
  late final Store _store;
  late final List<Library> _builtIn;

  EditorState _editor = const EditorState();
  String? _projectId;
  bool _ready = false, _moreOpen = false, _projectsOpen = false, _busy = false;
  String? _startError;
  double _keyboard = 0, _right = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _server.close();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      _store = await Store.open();
      _builtIn = await loadBuiltInLibraries();
      await _server.ensureRunning();
      await _web.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _web.setBackgroundColor(const Color(0xFF14171D));
      await _web.setOverScrollMode(WebViewOverScrollMode.never);
      await _web.enableZoom(false);
      if (_web.platform case final AndroidWebViewController android) {
        await android.setTextZoom(100);
        await android.setMediaPlaybackRequiresUserGesture(false);
      }
      await _web.addJavaScriptChannel(
        'Native',
        onMessageReceived: (message) => _snap.receive(message.message),
      );
      await _web.setNavigationDelegate(
        NavigationDelegate(
          // the editor is one page: nothing else may replace it
          onNavigationRequest: (request) =>
              Uri.tryParse(request.url)?.authority == _server.editorUrl.authority
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onWebResourceError: (error) {
            if (error.errorType == WebResourceErrorType.webContentProcessTerminated) {
              _reload();
            }
          },
        ),
      );
      await _web.loadRequest(_server.editorUrl);
    } catch (error) {
      setState(() => _startError = '$error');
    }
  }

  /// iOS can stop the page while the app is in the background. Unsaved work
  /// comes back from the draft.
  Future<void> _reload() async {
    _snap.reset();
    setState(() => _ready = false);
    await _server.ensureRunning();
    await _web.loadRequest(_server.editorUrl);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _ready) _server.ensureRunning();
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
        _sendMetrics();
        _run(_restore);
      case 'state':
        setState(() => _editor = EditorState.from(message));
      case 'save':
        _run(_save);
      case 'export':
        _run(_export);
      case 'haptic':
        HapticFeedback.mediumImpact();
      case 'draft':
        unawaited(
          _store.saveDraft(
            Draft(
              projectId: _projectId,
              name: message['name'] as String? ?? '',
              xml: message['xml'] as String,
            ),
          ),
        );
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
    } catch (error) {
      debugPrint('$error');
      if (mounted) await showMessage(context, 'That did not work', '$error');
    } finally {
      _busy = false;
    }
  }

  void _toast(String text) => _snap.call('toast', {'text': text});

  // Projects

  Future<void> _restore() async {
    try {
      final draft = await _store.readDraft();
      final last = _store.project(_store.lastProjectId);
      if (draft != null) {
        _projectId = _store.project(draft.projectId)?.id;
        await _open({
          'xml': draft.xml,
          'name': draft.name,
          'saved': _projectId != null,
          'edited': true,
        });
      } else if (last != null) {
        _projectId = last.id;
        await _open({'xml': await _store.readProject(last.id), 'name': last.name, 'saved': true});
      } else {
        await _newProject();
      }
    } catch (error) {
      // never lock the user out of the app because of one bad file
      debugPrint('restore failed: $error');
      await _newProject();
    } finally {
      setState(() => _ready = true);
    }
  }

  Future<void> _newProject() async {
    final result = await _snap.call('newProject', {
      'libraries': [
        ..._builtIn,
        for (final name in _store.libraries) {'name': name, 'xml': await _store.readLibrary(name)},
      ],
    });
    await _switchedTo(null);
    _reportFailed(result);
  }

  Future<void> _open(Map<String, Object?> project) async =>
      _reportFailed(await _snap.call('openProject', {...project, 'libraries': _builtIn}));

  void _reportFailed(Map<String, dynamic>? result) {
    final failed = (result?['failed'] as List? ?? []).join(', ');
    if (failed.isNotEmpty) _toast('Could not load: $failed');
  }

  Future<void> _switchedTo(String? id) async {
    _projectId = id;
    await _store.clearDraft();
    await _store.setLastProject(id);
    setState(() => _projectsOpen = false);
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
    final project = (await _snap.call('getProject', {'name': name}))!;
    _projectId = await _store.saveProject(
      id: _projectId,
      name: project['name'] as String,
      xml: project['xml'] as String,
      thumbnail: UriData.parse(project['thumbnail'] as String).contentAsBytes(),
    );
    await _store.clearDraft();
    await _store.setLastProject(_projectId);
    await _snap.call('markSaved', {'version': project['version']});
    _toast('Saved to My Projects');
    return true;
  }

  Future<void> _export() async {
    final project = (await _snap.call('getProject'))!;
    final name = (project['name'] as String? ?? '').replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final saved = await FilePicker.saveFile(
      fileName: '${name.isEmpty ? 'Untitled' : name}.xml',
      bytes: utf8.encode(project['xml'] as String),
      mimeType: 'text/xml',
    );
    if (saved != null) _toast('Exported');
  }

  /// Offers to save unsaved work. False if the user wants to stay here.
  Future<bool> _mayLeaveProject() async {
    if (!_editor.edited) return true;
    return switch (await askToSave(context, _editor.name)) {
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
    await _switchedTo(project.id);
  }

  Future<void> _startNewProject() async {
    if (await _mayLeaveProject()) await _newProject();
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
    await _switchedTo(null);
  }

  // Examples

  Future<void> _viewOptions() async {
    setState(() => _moreOpen = false);
    final choice = await showDialog<Map<String, Object>>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('View'),
        children: [
          for (final (label, scale) in const [('Blocks: normal', 1.0), ('Blocks: large', 1.5), ('Blocks: extra large', 2.0)])
            SimpleDialogOption(onPressed: () => Navigator.pop(context, {'blockScale': scale}), child: Text(label)),
          SimpleDialogOption(onPressed: () => Navigator.pop(context, {'cleanUp': true}), child: const Text('Tidy up scripts')),
        ],
      ),
    );
    if (choice == null) return;
    await _snap.call('setView', choice);
  }

  Future<void> _pickExample() async {
    setState(() => _moreOpen = false);
    final chosen = await showDialog<LibraryExample>(
      context: context,
      builder: (context) => const ExamplesDialog(),
    );
    if (chosen == null || !await _mayLeaveProject()) return;
    final result = await _snap.call('openExample', {
      'title': chosen.title,
      'spec': chosen.spec,
      'number': chosen.number,
      'blocks': chosen.blocks,
      'libraries': _builtIn,
    });
    await _switchedTo(null);
    _reportFailed(result);
  }

  // Libraries

  Future<void> _importLibrary() async {
    setState(() => _moreOpen = false);
    final file = await _pickXml();
    if (file == null) return;
    // Snap! names its exports "Shapes blocks.xml"
    final name = file.$1.replaceFirst(RegExp(r'(?<=.) blocks$', caseSensitive: false), '');
    final result = (await _snap.call('importLibrary', {'name': name, 'xml': file.$2}))!;
    await _store.saveLibrary(name, file.$2, (result['categories'] as List).cast<String>());
    setState(() => _projectsOpen = false);
    await _snap.call('showBlocks');
    _toast('$name added, ${result['count']} blocks');
  }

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
    final name = await askForText(
      context,
      title: 'Make a variable',
      label: 'Variable name',
      action: 'Make',
    );
    if (name != null) await _snap.call('addVariable', {'name': name});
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
    });
    _snap.call(method);
  }

  void _back() {
    if (_moreOpen || _projectsOpen) {
      setState(() => _moreOpen ? _moreOpen = false : _projectsOpen = false);
    } else if (_editor.output) {
      _snap.call('work');
    } else if (_editor.panel) {
      _snap.call('blocks');
    }
  }

  @override
  Widget build(BuildContext context) {
    final canLeave = !_moreOpen && !_projectsOpen && !_editor.output && !_editor.panel;
    return PopScope(
      canPop: canLeave,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        body: SafeArea(
          top: false,
          right: false,
          bottom: false,
          child: Stack(
            children: [
              Row(
                children: [
                  Rail(
                    blocksOn: _editor.panel && !_editor.output && !_projectsOpen,
                    outputOn: _editor.output && !_projectsOpen,
                    moreOn: _moreOpen || _projectsOpen,
                    // from My Projects, Blocks and Output always show their screen
                    onBlocks: () => _editorAction(_projectsOpen ? 'showBlocks' : 'blocks'),
                    onOutput: () => _editorAction(_projectsOpen ? 'showOutput' : 'output'),
                    onRun: () => _editorAction('run'),
                    onStop: () {
                      if (_ready) _snap.call('stop');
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
                  left: 68,
                  child: GestureDetector(
                    onTap: () => setState(() => _moreOpen = false),
                    child: const ColoredBox(color: Color(0x59000000)),
                  ),
                ),
                Positioned(
                  left: 76,
                  bottom: 24,
                  child: MoreMenu(
                    onImportLibrary: () => _run(_importLibrary),
                    onImportProject: () => _run(_importProject),
                    onExamples: () => _run(_pickExample),
                    onView: () => _run(_viewOptions),
                    onProjects: () => setState(() {
                      _moreOpen = false;
                      _projectsOpen = true;
                    }),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _content() {
    return Stack(
      fit: StackFit.expand,
      children: [
        WebViewWidget(controller: _web, gestureRecognizers: {Factory(EagerGestureRecognizer.new)}),
        // The page says "Opening…" itself. An animation above a web view can hold
        // the page back for seconds on Android, so there is none here.
        if (_startError case final error?)
          ColoredBox(
            color: const Color(0xFF14171D),
            child: Center(
              child: Text('Snap App could not start.\n$error', textAlign: TextAlign.center),
            ),
          ),
        if (_projectsOpen)
          ProjectsView(
            store: _store,
            openId: _projectId,
            onOpen: (project) => _run(() => _openProject(project)),
            onDelete: (project) => _run(() => _deleteProject(project)),
            onNew: () => _run(_startNewProject),
            onImport: () => _run(_importProject),
            onClose: () => setState(() => _projectsOpen = false),
          ),
      ],
    );
  }
}
