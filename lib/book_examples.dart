import 'dart:convert';

import 'package:flutter/services.dart';

import 'platform/book_site.dart';

/// An example from the companion book: the blocks of one of its pictures.
class BookExample {
  const BookExample({required this.id, required this.title, required this.xml});

  /// Chapter and picture, such as decimals/add-3pt4-plus-2pt32-tiles.
  final String id;
  final String title;

  /// Its scripts, see openExample in assets/snap/editor.js.
  final String xml;
}

/// Written by tool/book_examples.dart.
const _file = 'assets/book/examples.json';

/// The example, if it came with the app.
Future<BookExample?> bundledExample(String id) async =>
    exampleIn(await rootBundle.loadString(_file), id);

/// The example, if it was added to the book after this app was built: the
/// website has the latest ones. Throws an [Exception] without internet.
Future<BookExample?> newerExample(String id) async {
  final examples = await fetchLatest(Uri.https('mathegramming.web.app', 'assets/$_file'));
  return examples == null ? null : exampleIn(examples, id);
}

BookExample? exampleIn(String examples, String id) {
  final example = (jsonDecode(examples) as Map<String, dynamic>)[id];
  if (example == null) return null;
  return BookExample(id: id, title: example['title'] as String, xml: example['xml'] as String);
}
