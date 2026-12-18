import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:snapapp/flood_fill.dart';

void main() {
  const red = [255, 0, 0, 255], black = [0, 0, 0, 255];

  test('fills up to a line, and no further', () {
    // five by three, with a black line down the middle
    final pixels = Uint8List(5 * 3 * 4);
    for (var y = 0; y < 3; y++) {
      pixels.setAll((y * 5 + 2) * 4, black);
    }
    floodFill(pixels, 5, 3, 0, 1, red);
    List<int> at(int x, int y) => pixels.sublist((y * 5 + x) * 4, (y * 5 + x) * 4 + 4);
    for (var y = 0; y < 3; y++) {
      expect(at(0, y), red);
      expect(at(1, y), red);
      expect(at(2, y), black);
      expect(at(3, y), [0, 0, 0, 0]);
      expect(at(4, y), [0, 0, 0, 0]);
    }
  });

  test('filling with the colour that is there changes nothing', () {
    final pixels = Uint8List.fromList([...red, ...red]);
    floodFill(pixels, 2, 1, 0, 0, red);
    expect(pixels, [...red, ...red]);
  });
}
