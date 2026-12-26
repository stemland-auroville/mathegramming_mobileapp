import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import '../snap_bridge.dart';

/// The page that runs Snap!, in a frame of this web page, and the connection
/// to it. assets/snap/editor.html talks to us with window messages.
class SnapPage {
  static const _viewType = 'snap-editor';
  static bool _registered = false;

  final _frame = web.HTMLIFrameElement()
    ..style.border = 'none'
    ..style.width = '100%'
    ..style.height = '100%'
    ..style.background = '#2f2f33'
    ..allow = 'autoplay; fullscreen';

  late final bridge = SnapBridge(_runScript, _receive);

  void Function(SnapMessage message)? _listener;
  final _early = <SnapMessage>[];
  final _loaded = Completer<void>();

  Future<void> get loading => _loaded.future;

  void listen(void Function(SnapMessage message) listener) {
    _listener = listener;
    final early = [..._early];
    _early.clear();
    early.forEach(listener);
  }

  void _receive(SnapMessage message) {
    if (_listener case final listener?) {
      listener(message);
    } else {
      _early.add(message);
    }
  }

  Future<void> _runScript(String script) async {
    final window = _frame.contentWindow;
    if (window == null) throw StateError('The editor is not open.');
    (window as JSObject).callMethodVarArgs('eval'.toJS, [script.toJS]);
  }

  void load() {
    if (!_registered) {
      _registered = true;
      ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) => _frame);
    }
    web.window.addEventListener(
      'message',
      (web.MessageEvent event) {
        if (event.source != _frame.contentWindow) return;
        final data = event.data;
        if (data.isA<JSString>()) bridge.receive((data as JSString).toDart);
      }.toJS,
    );
    _frame.src = ui_web.assetManager.getAssetUrl('assets/snap/editor.html');
    _loaded.complete();
  }

  Future<void> reload() async {
    bridge.reset();
    _frame.contentWindow?.location.reload();
  }

  Future<void> resume() async {}

  void focus() => _frame.focus();

  Future<void> close() async {}

  /// Flutter draws its menus and dialogs above the frame, but the frame would
  /// get their clicks: it ignores clicks while one is open.
  void setInteractive(bool interactive) {
    _frame.style.pointerEvents = interactive ? 'auto' : 'none';
  }

  Widget view(Key key) => HtmlElementView(key: key, viewType: _viewType);
}
