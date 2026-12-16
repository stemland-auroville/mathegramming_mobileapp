import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Serves the bundled copy of Snap! to the web view, on this device only.
///
/// Snap! loads files with requests and draws them on a canvas, which web views
/// block for pages opened straight from app files.
class SnapServer {
  HttpServer? _server;
  int _port = 0;

  Uri get editorUrl => Uri.parse('http://127.0.0.1:$_port/editor.html');

  /// Starts the server, or restarts it on the same port if the system closed
  /// its socket while the app was in the background.
  Future<void> ensureRunning() async {
    if (_server != null && await _responds()) return;
    await _server?.close(force: true);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, _port);
    _server = server;
    _port = server.port;
    server.listen(_serve, onError: (_) {});
  }

  Future<void> close() async => _server?.close(force: true);

  Future<bool> _responds() async {
    try {
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        _port,
        timeout: const Duration(seconds: 1),
      );
      socket.destroy();
      return true;
    } on SocketException {
      return false;
    }
  }

  Future<void> _serve(HttpRequest request) async {
    final response = request.response;
    try {
      if (request.method != 'GET') {
        response.statusCode = HttpStatus.methodNotAllowed;
        return;
      }
      final path = request.uri.pathSegments.join('/');
      final data = await rootBundle.load('assets/snap/$path');
      response.headers
        ..contentType = _type(path)
        ..set(HttpHeaders.cacheControlHeader, 'no-cache');
      response.add(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    } on FlutterError {
      response.statusCode = HttpStatus.notFound;
    } finally {
      await response.close().catchError((_) {});
    }
  }

  static ContentType _type(String path) => switch (path.split('.').last) {
    'html' => ContentType.html,
    'js' => ContentType('text', 'javascript', charset: 'utf-8'),
    'css' => ContentType('text', 'css', charset: 'utf-8'),
    'json' => ContentType.json,
    'png' => ContentType('image', 'png'),
    'wav' => ContentType('audio', 'wav'),
    _ => ContentType.binary,
  };
}
