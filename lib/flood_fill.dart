import 'dart:typed_data';

/// Colours the area around ([x], [y]) that has about the same colour. [pixels]
/// are RGBA, [width] in a row, and change in place.
void floodFill(Uint8List pixels, int width, int height, int x, int y, List<int> color) {
  final start = (y * width + x) * 4;
  final from = [for (var i = 0; i < 4; i++) pixels[start + i]];
  if ([for (var i = 0; i < 4; i++) (from[i] - color[i]).abs()].every((d) => d < 4)) return;

  // generous, so the soft edges of lines are covered as well
  bool same(int at) {
    var difference = 0;
    for (var i = 0; i < 4; i++) {
      difference += (pixels[at * 4 + i] - from[i]).abs();
    }
    return difference < 200;
  }

  final done = Uint8List(width * height);
  final rows = <int>[y * width + x];
  while (rows.isNotEmpty) {
    final at = rows.removeLast();
    if (done[at] == 1 || !same(at)) continue;
    final row = at ~/ width * width;
    var left = at, right = at;
    while (left > row && done[left - 1] == 0 && same(left - 1)) {
      left--;
    }
    while (right < row + width - 1 && done[right + 1] == 0 && same(right + 1)) {
      right++;
    }
    for (var i = left; i <= right; i++) {
      done[i] = 1;
      if (i >= width) rows.add(i - width);
      if (i + width < width * height) rows.add(i + width);
    }
  }
  for (var i = 0; i < done.length; i++) {
    if (done[i] == 1) pixels.setAll(i * 4, color);
  }
}
