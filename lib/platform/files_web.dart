import 'dart:js_interop';
import 'dart:typed_data';

import 'files.dart';

/// web/files.js: a store of files in the browser's IndexedDB.
@JS('auroFiles.get')
external JSPromise<JSUint8Array?> _get(JSString path);

@JS('auroFiles.put')
external JSPromise<JSAny?> _put(JSString path, JSUint8Array bytes);

@JS('auroFiles.remove')
external JSPromise<JSAny?> _remove(JSString path);

@JS('auroFiles.keys')
external JSPromise<JSArray<JSString>> _keys();

@JS('auroFiles.claimDraft')
external JSPromise<JSString> _claimDraft();

Future<Files> openAppFiles() async => BrowserFiles();

/// Files in this browser only. Each one is saved in one transaction, so it is
/// never half written.
class BrowserFiles extends Files {
  @override
  Future<Uint8List?> read(String path) async => (await _get(path.toJS).toDart)?.toDart;

  @override
  Future<void> write(String path, List<int> bytes) async {
    final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    await _put(path.toJS, data.toJS).toDart;
  }

  @override
  Future<void> delete(String path) async => await _remove(path.toJS).toDart;

  @override
  Future<String> draftPath() async => (await _claimDraft().toDart).toDart;

  @override
  Future<List<String>> list(String folder) async => [
    for (final key in (await _keys().toDart).toDart)
      if (key.toDart.startsWith('$folder/')) key.toDart,
  ];
}
