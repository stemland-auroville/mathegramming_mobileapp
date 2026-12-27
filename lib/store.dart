import 'dart:convert';
import 'dart:typed_data';

import 'platform/files.dart';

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

/// Projects, libraries and unsaved work, kept as files on this device, or in
/// the browser on the web.
class Store {
  Store(this._files);

  final Files _files;
  Map<String, dynamic> _index = {};

  /// Where this window keeps unsaved work.
  late final String _draft;

  static Future<Store> open() async => openWith(await openAppFiles());

  static Future<Store> openWith(Files files) async {
    final store = Store(files);
    await files.tidy();
    store._draft = await files.draftPath();
    await store._readIndex();
    try {
      await store._tidy();
    } catch (_) {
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

  Future<Uint8List?> thumbnail(String id) => _files.read('projects/$id.png');

  Future<String> readProject(String id) async => _complete(await _mustRead('projects/$id.xml'));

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
    final edited = DateTime.now().toIso8601String();
    await _change(() => _section('projects')[key] = {'name': name, 'edited': edited});
    return key;
  }

  Future<void> renameProject(String id, String name) => _change(() {
    final entry = _section('projects')[id] as Map<String, dynamic>?;
    entry?['name'] = name;
  });

  Future<void> deleteProject(String id) async {
    await _change(() => _section('projects').remove(id));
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

  Future<void> setLastProject(String? id) => _change(() => _index['last'] = id);

  /// The block panel's share of the width, or null until the user picks one.
  double? get panelWidth => (_index['panelWidth'] as num?)?.toDouble();

  Future<void> setPanelWidth(double? value) => _change(() => _index['panelWidth'] = value);

  /// Tells the editor that a library file and a saved project have the same
  /// blocks, see assets/snap/library_cache.js. Only the latest few are kept.
  Map<String, dynamic> get knownLibraries => _section('knownLibraries');

  Future<void> addKnownLibraries(Map<String, dynamic> pairs) => _change(() {
    final known = _section('knownLibraries')
      ..removeWhere((file, _) => pairs.containsKey(file))
      ..addAll(pairs);
    while (known.length > 8) {
      known.remove(known.keys.first);
    }
  });

  // The example project that comes with the app

  bool get hasExample => _index['example'] == true;

  /// Adds the example to My Projects, once: it stays away when it is deleted.
  Future<void> addExample(String name, String xml, Uint8List thumbnail) async {
    if (hasExample) return;
    await _change(() => _index['example'] = true);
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
      _mustRead('libraries/${_section('libraries')[name]['file']}');

  Future<void> saveLibrary(String name, String xml, List<String> categories) async {
    final file = _section('libraries')[name]?['file'] as String? ?? '${_newId()}.xml';
    await _write('libraries/$file', utf8.encode(xml));
    await _change(() => _section('libraries')[name] = {'file': file, 'categories': categories});
  }

  Future<void> removeLibrary(String name) async {
    final file = _section('libraries')[name]?['file'];
    await _change(() => _section('libraries').remove(name));
    if (file != null) await _delete('libraries/$file');
  }

  // Unsaved work

  Future<void> saveDraft(Draft draft) => _write(
    _draft,
    utf8.encode(jsonEncode({'id': draft.projectId, 'name': draft.name, 'xml': draft.xml})),
  );

  Future<Draft?> readDraft() async {
    final text = await _readText(_draft);
    if (text == null) return null;
    try {
      final data = jsonDecode(text) as Map<String, dynamic>;
      return Draft(
        projectId: data['id'] as String?,
        name: data['name'] as String,
        xml: await _complete(data['xml'] as String),
      );
    } on FormatException {
      return null;
    } on StateError {
      return null; // its shared part is missing
    }
  }

  Future<void> clearDraft() => _delete(_draft);

  // Shared parts: library blocks that projects have in common, stored once.
  // A project has a marker in their place, see assets/snap/project_saver.js.

  static final _marker = RegExp('<!--shared:([0-9a-z-]+)-->');

  Future<bool> hasShared(String hash) async => await _files.read('shared/$hash.xml') != null;

  Future<void> saveShared(String hash, String text) =>
      _write('shared/$hash.xml', utf8.encode(text));

  /// [xml] with the shared part back in its place.
  Future<String> _complete(String xml) async {
    final marker = _marker.firstMatch(xml);
    if (marker == null) return xml;
    final text = await _mustRead('shared/${marker[1]}.xml');
    return xml.replaceRange(marker.start, marker.end, text);
  }

  /// Deletes shared parts that no project or draft uses any more.
  Future<void> _tidy() async {
    final unused = {for (final path in await _files.list('shared')) path.split('/').last: path};
    if (unused.length < 2) return; // the one in use, most likely
    // looks in all files, also those the index does not know
    final users = [
      for (final path in await _files.list('projects'))
        if (path.endsWith('.xml')) path,
      'draft.json',
      ...await _files.list('drafts'),
    ];
    for (final path in users) {
      final text = await _readText(path);
      final hash = text == null ? null : _marker.firstMatch(text)?[1];
      unused.remove('$hash.xml');
    }
    for (final path in unused.values) {
      await _files.delete(path);
    }
  }

  // Files

  Map<String, dynamic> _section(String name) =>
      (_index[name] ??= <String, dynamic>{}) as Map<String, dynamic>;

  String _newId() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);

  Future<void> _readIndex() async {
    final index = await _readText('index.json');
    if (index == null) return;
    try {
      _index = jsonDecode(index) as Map<String, dynamic>;
    } on FormatException {
      _index = {};
    }
  }

  Future<void> _changing = Future.value();

  /// Changes the index and saves it, one change at a time. It is read again
  /// first: on the web, another tab may have saved a project in the meantime.
  Future<void> _change(void Function() change) {
    final done = _changing.then((_) async {
      await _readIndex();
      change();
      await _write('index.json', utf8.encode(jsonEncode(_index)));
    });
    _changing = done.catchError((_) {}); // whoever asked for it gets the error
    return done;
  }

  Future<void> _write(String path, List<int> bytes) => _files.write(path, bytes);

  Future<void> _delete(String path) => _files.delete(path);

  Future<String?> _readText(String path) async {
    final bytes = await _files.read(path);
    return bytes == null ? null : utf8.decode(bytes);
  }

  Future<String> _mustRead(String path) async =>
      await _readText(path) ?? (throw StateError('$path is missing'));
}
