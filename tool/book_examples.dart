// Puts the examples of the companion book into the app: writes
// assets/book/examples.json. Run it again when the book gets new examples,
// with a copy of https://github.com/stemland-auroville/mathegramming :
//
//     dart run tool/book_examples.dart ../mathegramming
//
// A block picture images/<chapter>/code-<name>.png links to
// https://mathegramming.web.app/try/<chapter>/<name>, and its script is in
// scripts/<chapter>/<name>.xml. Scripts that the book does not link to are left
// out: they can be parts of another example that do not work by themselves.
// Titles that are already in examples.json stay as they are.

import 'dart:convert';
import 'dart:io';

/// Pictures whose script has another name.
const otherNames = {
  'fractions/fraction-7by10': 'fractions/circle-7by10',
  'fractions/fraction-5by8-and-5by4': 'fractions/circles-5by8-and-5by4',
  'fractions/squares-3by5-and-2by5': 'fractions/squares-3by5-and-2by5-shaded',
};

/// Scripts for pictures that have none in the book, copied from the pictures.
const extra = 'tool/book_extra';

void main(List<String> arguments) {
  if (arguments.length != 1 || !Directory('${arguments.single}/scripts').existsSync()) {
    stderr.writeln('Usage: dart run tool/book_examples.dart <folder of the book>');
    exit(64);
  }
  final book = arguments.single;
  final links = _links(book);
  if (links.isEmpty) {
    stderr.writeln('No page of the book links to an example.');
    exit(1);
  }
  final examples = {
    ..._scripts(extra),
    for (final MapEntry(key: id, value: script) in _scripts('$book/scripts').entries)
      if (links.contains(id) || otherNames.containsValue(id)) id: script,
  };
  for (final MapEntry(key: picture, value: script) in otherNames.entries) {
    examples[picture] ??= examples[script] ?? (throw StateError('$script is missing'));
  }
  final ids = examples.keys.toList()..sort();
  final file = File('assets/book/examples.json')..createSync(recursive: true);
  final text = file.readAsStringSync();
  final before = text.isEmpty ? const {} : jsonDecode(text) as Map<String, dynamic>;
  file.writeAsStringSync(
    '${const JsonEncoder.withIndent(' ').convert({
      for (final id in ids) id: {'title': before[id]?['title'] ?? titleOf(id.split('/').last), 'xml': examples[id]},
    })}\n',
  );
  stdout.writeln('${ids.length} examples');

  final without = links.difference(examples.keys.toSet());
  if (without.isNotEmpty) {
    stderr.writeln('Links in the book without an example:\n${without.join('\n')}');
    exitCode = 1;
  }
}

/// The examples that the pages of the book link to.
Set<String> _links(String book) => {
  for (final file in Directory(book).listSync(recursive: true).whereType<File>())
    if (file.path.endsWith('.qmd'))
      for (final match in RegExp(
        r'mathegramming\.web\.app/try/([\w-]+/[\w-]+)',
      ).allMatches(file.readAsStringSync()))
        match[1]!,
};

Map<String, String> _scripts(String folder) => {
  for (final MapEntry(key: id, value: file) in _files(folder, '.xml').entries)
    _plain(id): file.readAsStringSync().trim(),
};

/// The files in the folders of [root], by "folder/name".
Map<String, File> _files(String root, String extension) => {
  for (final folder in Directory(root).listSync().whereType<Directory>())
    for (final file in folder.listSync().whereType<File>())
      if (file.path.endsWith(extension))
        '${_last(folder)}/${_last(file).replaceFirst(extension, '')}': file,
};

String _last(FileSystemEntity entry) =>
    entry.uri.pathSegments.lastWhere((segment) => segment.isNotEmpty);

String _plain(String id) => id.replaceFirst('/code-', '/');

/// "add-3pt4-plus-2pt32-tiles" becomes "Add 3.4 plus 2.32 tiles".
String titleOf(String name) {
  final title = name
      .replaceAllMapped(RegExp(r'(\d)pt(\d)'), (match) => '${match[1]}.${match[2]}')
      .replaceAllMapped(RegExp(r'(\d)by(\d)'), (match) => '${match[1]}/${match[2]}')
      .replaceAllMapped(RegExp(r'neg(?=\d)'), (_) => '−')
      .replaceAllMapped(RegExp(r'(?<=\d)x(?=[\d−])'), (_) => ' × ')
      .replaceAll('-x-', '-×-')
      .replaceAllMapped(RegExp(r'root-?(?=\d)'), (_) => '√')
      .replaceAllMapped(RegExp(r'(\d)(kmhr|hr)\b'), (match) {
        return '${match[1]} ${match[2] == 'hr' ? 'hr' : 'km/hr'}';
      })
      .replaceAllMapped(RegExp(r'\b(lcm|gcd)\b'), (match) => match[1]!.toUpperCase())
      .replaceAll('-', ' ')
      .replaceAll(RegExp(r'\bneg\b'), 'negative')
      .replaceAll(RegExp(r'\bpos\b'), 'positive');
  return title[0].toUpperCase() + title.substring(1);
}
