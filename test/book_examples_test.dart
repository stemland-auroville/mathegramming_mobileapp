import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:snapapp/book_examples.dart';
import 'package:snapapp/book_links.dart';

void main() {
  String? idOf(String link) => BookLinks.exampleId(Uri.parse(link));

  test('a link from the book names an example', () {
    const id = 'decimals/add-3pt4-plus-2pt32-tiles';
    expect(idOf('https://mathegramming.web.app/try/$id'), id);
    expect(idOf('https://mathegramming.web.app/try/$id/?from=book#/'), id);
    expect(idOf('/try/decimals/code-add-3pt4-plus-2pt32-tiles'), id);
    expect(idOf('/try/Decimals/Add-3pt4-plus-2pt32-tiles'), id);
  });

  test('other links do not', () {
    expect(idOf('/'), isNull);
    expect(idOf('https://mathegramming.web.app/privacy/'), isNull);
    expect(idOf('https://mathegramming.web.app/try/decimals'), isNull);
    expect(idOf('https://mathegramming.web.app/try/a/b/c'), isNull);
  });

  test('the examples that come with the app can be read', () {
    final file = File('assets/book/examples.json').readAsStringSync();
    final ids = (jsonDecode(file) as Map<String, dynamic>).keys;
    expect(ids.length, greaterThan(100));
    for (final id in ids) {
      final example = exampleIn(file, id)!;
      expect(idOf('/try/$id'), id, reason: 'a link must be able to name it');
      expect(example.title, isNotEmpty);
      expect(example.xml, matches('^<(script|example)[ >]'));
    }
    expect(exampleIn(file, 'decimals/no-such-picture'), isNull);
  });

  test('pictures whose script has another name have an example too', () {
    final file = File('assets/book/examples.json').readAsStringSync();
    for (final id in ['fractions/fraction-7by10', 'four-operations/write-number']) {
      expect(exampleIn(file, id), isNotNull, reason: id);
    }
  });
}
