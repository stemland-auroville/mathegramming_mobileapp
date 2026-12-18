import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

class SavedProject {
  const SavedProject({required this.id, required this.name, required this.edited});

  final String id;
  final String name;
  final DateTime edited;
}

class Draft {
  const Draft({required this.projectId, required this.name, required this.xml});

  /// The saved project this work belongs to, if any.
  final String? projectId;
  final String name;
  final String xml;
}

/// Projects, libraries and unsaved work, kept as files on this device.
class Store {
  Store(this._root);

  final Directory _root;
  Map<String, dynamic> _index = {};

  static Future<Store> open() async {
    final documents = await getApplicationDocumentsDirectory();
    return openAt(Directory('${documents.path}/snap'));
  }

  static Future<Store> openAt(Directory root) async {
    final store = Store(root);
    for (final folder in const ['projects', 'libraries', 'shared']) {
      await Directory('${root.path}/$folder').create(recursive: true);
    }
    final file = File('${root.path}/index.json');
    if (await file.exists()) {
      try {
        store._index = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      } on FormatException {
        store._index = {};
      }
    }
    try {
      await store._tidy();
    } on FileSystemException {
      // it only frees space, so it can wait until the next start
    }
    return store;
  }

  // Projects

  List<SavedProject> get projects {
    final all = [
      for (final MapEntry(:key, :value) in _section('projects').entries)
        SavedProject(
          id: key,
          name: value['name'] as String,
          edited: DateTime.parse(value['edited'] as String),
        ),
    ];
    return all..sort((a, b) => b.edited.compareTo(a.edited));
  }

  SavedProject? project(String? id) => projects.where((project) => project.id == id).firstOrNull;

  File thumbnail(String id) => File('${_root.path}/projects/$id.png');

  Future<String> readProject(String id) async =>
      _complete(await File('${_root.path}/projects/$id.xml').readAsString());

  /// Saves over project [id], or as a new project. Returns the id.
  Future<String> saveProject({
    String? id,
    required String name,
    required String xml,
    Uint8List? thumbnail,
  }) async {
    final key = id ?? _newId();
    await _write('projects/$key.xml', utf8.encode(xml));
    if (thumbnail != null) await _write('projects/$key.png', thumbnail);
    _section('projects')[key] = {'name': name, 'edited': DateTime.now().toIso8601String()};
    await _writeIndex();
    return key;
  }

  Future<void> deleteProject(String id) async {
    _section('projects').remove(id);
    await _writeIndex();
    await _delete('projects/$id.xml');
    await _delete('projects/$id.png');
  }

  /// [wanted], or "[wanted] 2" and so on if another project has that name.
  String freeName(String wanted) {
    final taken = {for (final project in projects) project.name.toLowerCase()};
    var name = wanted;
    for (var i = 2; taken.contains(name.toLowerCase()); i++) {
      name = '$wanted $i';
    }
    return name;
  }

  String? get lastProjectId => _index['last'] as String?;

  Future<void> setLastProject(String? id) async {
    _index['last'] = id;
    await _writeIndex();
  }

  /// The block panel's share of the width, or null until the user picks one.
  double? get panelWidth => (_index['panelWidth'] as num?)?.toDouble();

  Future<void> setPanelWidth(double? value) async {
    _index['panelWidth'] = value;
    await _writeIndex();
  }

  /// Tells the editor that a library file and a saved project have the same
  /// blocks, see assets/snap/library_cache.js. Only the latest few are kept.
  Map<String, dynamic> get knownLibraries => _section('knownLibraries');

  Future<void> addKnownLibraries(Map<String, dynamic> pairs) async {
    final known = _section('knownLibraries')
      ..removeWhere((file, _) => pairs.containsKey(file))
      ..addAll(pairs);
    while (known.length > 8) {
      known.remove(known.keys.first);
    }
    await _writeIndex();
  }

  // The example project that comes with the app

  bool get hasExample => _index['example'] == true;

  /// Adds the example to My Projects, once: it stays away when it is deleted.
  Future<void> addExample(String name, String xml, Uint8List thumbnail) async {
    if (hasExample) return;
    _index['example'] = true;
    await saveProject(name: freeName(name), xml: xml, thumbnail: thumbnail);
  }

  // Libraries that are added to every new project

  List<String> get libraries => _section('libraries').keys.toList();

  /// The library whose blocks are in [category], if the user imported one.
  String? libraryWith(String category) => _section('libraries').entries
      .where((entry) => (entry.value['categories'] as List).contains(category))
      .firstOrNull
      ?.key;

  Future<String> readLibrary(String name) =>
      File('${_root.path}/libraries/${_section('libraries')[name]['file']}').readAsString();

  Future<void> saveLibrary(String name, String xml, List<String> categories) async {
    final file = _section('libraries')[name]?['file'] as String? ?? '${_newId()}.xml';
    await _write('libraries/$file', utf8.encode(xml));
    _section('libraries')[name] = {'file': file, 'categories': categories};
    await _writeIndex();
  }

  Future<void> removeLibrary(String name) async {
    final file = _section('libraries').remove(name)?['file'];
    await _writeIndex();
    if (file != null) await _delete('libraries/$file');
  }

  // Unsaved work

  Future<void> saveDraft(Draft draft) => _write(
    'draft.json',
    utf8.encode(jsonEncode({'id': draft.projectId, 'name': draft.name, 'xml': draft.xml})),
  );

  Future<Draft?> readDraft() async {
    final file = File('${_root.path}/draft.json');
    if (!await file.exists()) return null;
    try {
      final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return Draft(
        projectId: data['id'] as String?,
        name: data['name'] as String,
        xml: await _complete(data['xml'] as String),
      );
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  Future<void> clearDraft() => _delete('draft.json');

  // Shared parts: library blocks that projects have in common, stored once.
  // A project has a marker in their place, see assets/snap/project_saver.js.

  static final _marker = RegExp('<!--shared:([0-9a-z-]+)-->');

  File _shared(String hash) => File('${_root.path}/shared/$hash.xml');

  Future<bool> hasShared(String hash) => _shared(hash).exists();

  Future<void> saveShared(String hash, String text) =>
      _write('shared/$hash.xml', utf8.encode(text));

  /// [xml] with the shared part back in its place.
  Future<String> _complete(String xml) async {
    final marker = _marker.firstMatch(xml);
    if (marker == null) return xml;
    final text = await _shared(marker[1]!).readAsString();
    return xml.replaceRange(marker.start, marker.end, text);
  }

  /// Deletes shared parts that no project or draft uses any more.
  Future<void> _tidy() async {
    // and half-written files, from when the phone closed the app while saving
    await for (final file in _root.list(recursive: true)) {
      if (file is File && file.path.endsWith('.tmp')) await file.delete();
    }
    final unused = {
      await for (final file in Directory('${_root.path}/shared').list())
        if (file is File) file.path.split('/').last: file,
    };
    if (unused.length < 2) return; // the one in use, most likely
    // looks in all files, also those the index does not know
    await for (final file in Directory('${_root.path}/projects').list()) {
      if (file is File && file.path.endsWith('.xml')) {
        final hash = _marker.firstMatch(await file.readAsString())?[1];
        unused.remove('$hash.xml');
      }
    }
    final draft = File('${_root.path}/draft.json');
    if (await draft.exists()) {
      final hash = _marker.firstMatch(await draft.readAsString())?[1];
      unused.remove('$hash.xml');
    }
    for (final file in unused.values) {
      await file.delete();
    }
  }

  // Files

  Map<String, dynamic> _section(String name) =>
      (_index[name] ??= <String, dynamic>{}) as Map<String, dynamic>;

  String _newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);

  Future<void> _writeIndex() => _write('index.json', utf8.encode(jsonEncode(_index)));

  int _writes = 0;

  /// Writes beside the old file first, so a crash never leaves half a project.
  Future<void> _write(String path, List<int> bytes) async {
    final temporary = File('${_root.path}/$path.${_writes++}.tmp');
    await temporary.writeAsBytes(bytes, flush: true);
    await temporary.rename('${_root.path}/$path');
  }

  Future<void> _delete(String path) async {
    final file = File('${_root.path}/$path');
    if (await file.exists()) await file.delete();
  }
}
