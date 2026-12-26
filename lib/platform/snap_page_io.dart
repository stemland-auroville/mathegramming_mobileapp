import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../snap_bridge.dart';
import 'snap_server.dart';

const _channel = MethodChannel('org.stemland.mathegramming/web_view');

/// The web page that runs Snap!, and the connection to it.
class SnapPage {
  /// Only used where the platform cannot serve the page from the app itself.
  final _server = SnapServer();
  Uri? _appUrl;
  Uri get _url => _appUrl ?? _server.editorUrl;

  /// A new one replaces it when Android ends the page's process, see
  /// AssetWebViewClient.onRenderProcessGone.
  WebViewController web = WebViewController();
  int _generation = 0;
  bool _replace = false;
  late final bridge = SnapBridge((script) => web.runJavaScript(script), _receive);

  AndroidWebViewController? get _android => switch (web.platform) {
    final AndroidWebViewController android => android,
    _ => null,
  };

  void Function(SnapMessage message)? _listener;
  final _early = <SnapMessage>[];

  late Future<void> _loading;

  /// Completes once the page was requested, or with the error that stopped it.
  Future<void> get loading => _loading;

  /// The page can be faster than the screen: earlier messages are kept.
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

  void load() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'renderGone') {
        _replace = true;
        _receive({'type': 'gone'});
      }
    });
    _loading = _load();
    _loading.ignore(); // reported by whoever awaits [loading]
  }

  Future<void> _load() async {
    await _setUp();
    await _ensureServer();
    await web.loadRequest(_url);
  }

  Future<void> _setUp() async {
    // the settings are independent of each other, so don't wait in between
    await [
      web.setJavaScriptMode(JavaScriptMode.unrestricted),
      web.setBackgroundColor(const Color(0xFF2F2F33)),
      web.setOverScrollMode(WebViewOverScrollMode.never),
      web.enableZoom(false),
      if (_android case final android?) ...[
        android.setTextZoom(100),
        android.setMediaPlaybackRequiresUserGesture(false),
        // for importing data into a variable; iOS does this by itself
        android.setOnShowFileSelector((_) async {
          final path = (await FilePicker.pickFile())?.path;
          return [if (path != null) Uri.file(path).toString()];
        }),
      ],
      web.addJavaScriptChannel(
        'Native',
        onMessageReceived: (message) => bridge.receive(message.message),
      ),
      web.setNavigationDelegate(
        NavigationDelegate(
          // the editor is one page: nothing else may replace it
          onNavigationRequest: (request) => Uri.tryParse(request.url)?.authority == _url.authority
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onWebResourceError: (error) {
            if (error.errorType == WebResourceErrorType.webContentProcessTerminated) {
              _receive({'type': 'gone'});
            }
          },
        ),
      ),
    ].wait;
    // after the navigation delegate, which it wraps
    if (_android case final android?) {
      final url = await _channel.invokeMethod<String>('serveAssets', android.webViewIdentifier);
      if (url != null) _appUrl = Uri.parse(url);
    }
  }

  Future<void> reload() async {
    bridge.reset();
    if (_replace) {
      _replace = false;
      web = WebViewController();
      _generation++;
      _appUrl = null;
      await _setUp();
    }
    await _ensureServer();
    await web.loadRequest(_url);
  }

  /// The system can close the server's socket while the app is in the background.
  Future<void> resume() => _ensureServer();

  Future<void> _ensureServer() async {
    if (_appUrl == null) await _server.ensureRunning();
  }

  /// Android opens the on-screen keyboard only for a web view that has the
  /// focus, and Snap! handles touch in a way that does not give it the focus.
  void focus() {
    if (_android case final android?) {
      _channel.invokeMethod<void>('focus', android.webViewIdentifier);
    }
  }

  Future<void> close() => _server.close();

  /// Only the web needs this, see snap_page_web.dart.
  void setInteractive(bool interactive) {}

  /// The page on the screen.
  Widget view(Key key) => Listener(
    key: key,
    onPointerDown: (_) => focus(),
    child: WebViewWidget(
      key: ValueKey(_generation),
      controller: web,
      gestureRecognizers: {Factory(EagerGestureRecognizer.new)},
    ),
  );
}
