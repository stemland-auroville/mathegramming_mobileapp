import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'files.dart';

Future<Files> openAppFiles() async {
  final documents = await getApplicationDocumentsDirectory();
  return FolderFiles(Directory('${documents.path}/snap'));
}

/// Files in a folder on this device.
class FolderFiles extends Files {
  FolderFiles(this.root);

  final Directory root;
  int _writes = 0;

  File _file(String path) => File('${root.path}/$path');

  @override
  Future<Uint8List?> read(String path) async {
    try {
      return await _file(path).readAsBytes();
    } on PathNotFoundException {
      return null;
    }
  }

  /// Writes beside the old file first, so a crash never leaves half a project.
  @override
  Future<void> write(String path, List<int> bytes) async {
    final temporary = File('${root.path}/$path.${_writes++}.tmp');
    await temporary.parent.create(recursive: true);
    await temporary.writeAsBytes(bytes, flush: true);
    await temporary.rename(_file(path).path);
  }

  @override
  Future<void> delete(String path) async {
    final file = _file(path);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<List<String>> list(String folder) async {
    final directory = Directory('${root.path}/$folder');
    if (!await directory.exists()) return [];
    return [
      await for (final entry in directory.list())
        if (entry is File && !entry.path.endsWith('.tmp')) '$folder/${entry.uri.pathSegments.last}',
    ];
  }

  @override
  Future<void> tidy() async {
    if (!await root.exists()) return;
    try {
      await for (final entry in root.list(recursive: true)) {
        if (entry is File && entry.path.endsWith('.tmp')) await entry.delete();
      }
    } on FileSystemException {
      // it only frees space, so it can wait until the next start
    }
  }
}
