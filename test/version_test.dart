import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:snapapp/version.dart';

void main() {
  test('the version shown in About matches pubspec.yaml', () {
    final line = File('pubspec.yaml').readAsLinesSync().firstWhere((l) => l.startsWith('version:'));
    expect(line.split(':').last.trim(), '$appVersion+$appBuild');
  });
}
