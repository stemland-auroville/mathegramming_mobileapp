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
    for (final folder in ['projects', 'libraries']) {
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

  Future<String> readProject(String id) => File('${_root.path}/projects/$id.xml').readAsString();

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

  /// The working screen's share of the width, or null if it has all of it.
  double? get split => (_index['split'] as num?)?.toDouble();

  Future<void> setSplit(double? value) async {
    _index['split'] = value;
    await _writeIndex();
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
        xml: data['xml'] as String,
      );
    } on FormatException {
      return null;
    }
  }

  Future<void> clearDraft() => _delete('draft.json');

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
