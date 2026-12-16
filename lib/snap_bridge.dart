import 'dart:async';
import 'dart:convert';

import 'package:webview_flutter/webview_flutter.dart';

/// What the editor page last told us about itself.
class EditorState {
  const EditorState({
    this.output = false,
    this.panel = false,
    this.edited = false,
    this.name = 'Untitled',
  });

  factory EditorState.from(Map<String, dynamic> message) => EditorState(
    output: message['view'] == 'output',
    panel: message['panel'] as bool,
    edited: message['edited'] as bool,
    name: message['name'] as String,
  );

  final bool output, panel, edited;
  final String name;
}

/// A problem that the editor reports in words meant for the user.
class SnapException implements Exception {
  const SnapException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Calls functions of assets/snap/editor.js and receives its messages.
class SnapBridge {
  SnapBridge(this._controller, this._onMessage);

  final WebViewController _controller;
  final void Function(Map<String, dynamic> message) _onMessage;
  final _waiting = <int, Completer<Map<String, dynamic>?>>{};
  int _nextId = 0;

  void receive(String text) {
    final message = jsonDecode(text) as Map<String, dynamic>;
    if (message['type'] != 'reply') {
      _onMessage(message);
      return;
    }
    final reply = _waiting.remove(message['id']);
    if (message['error'] case final String error) {
      reply?.completeError(SnapException(error));
    } else {
      reply?.complete(message['value'] as Map<String, dynamic>?);
    }
  }

  Future<Map<String, dynamic>?> call(String method, [Map<String, Object?> args = const {}]) {
    final id = _nextId++;
    final reply = _waiting[id] = Completer();
    _controller
        .runJavaScript('SnapApp.call($id, ${jsonEncode(method)}, ${jsonEncode(args)})')
        .catchError((Object error) {
          _waiting.remove(id)?.completeError(error);
        });
    return reply.future;
  }

  /// The page is gone, so nobody will answer any more.
  void reset() {
    final waiting = _waiting.values.toList();
    _waiting.clear();
    for (final reply in waiting) {
      reply.completeError(const SnapException('The editor was restarted.'));
    }
  }
}
