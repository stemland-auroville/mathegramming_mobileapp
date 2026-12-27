import 'dart:typed_data';

export 'files_io.dart' if (dart.library.js_interop) 'files_web.dart' show openAppFiles;

/// Where the app keeps its files: a folder on a phone, the browser's own
/// storage on the web. Paths are relative, such as projects/abc.xml.
abstract class Files {
  Future<Uint8List?> read(String path);

  /// Replaces the whole file, never leaving half of it behind.
  Future<void> write(String path, List<int> bytes);

  Future<void> delete(String path);

  /// The paths of the files in [folder], such as projects/abc.xml.
  Future<List<String>> list(String folder);

  /// Where unsaved work goes. Each open tab of the web version has its own.
  Future<String> draftPath() async => 'draft.json';

  /// Removes what an interrupted write may have left behind.
  Future<void> tidy() async {}
}
