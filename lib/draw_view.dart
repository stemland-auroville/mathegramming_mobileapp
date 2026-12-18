import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'dialogs.dart';
import 'flood_fill.dart';
import 'native_menu.dart';

enum _Tool {
  brush('Brush', Icons.brush_outlined),
  line('Line', Icons.horizontal_rule),
  fill('Fill', Icons.format_color_fill),
  eraser('Eraser', Icons.auto_fix_normal);

  const _Tool(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// What a finger is drawing right now.
class _Stroke {
  _Stroke(this.tool, this.color, this.width, Offset start) : points = [start];

  final _Tool tool;
  final Color color;
  final double width;
  final List<Offset> points;

  void add(Offset point) {
    if (tool == _Tool.line && points.length > 1) points.removeLast();
    points.add(point);
  }

  void paint(Canvas canvas) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..blendMode = tool == _Tool.eraser ? BlendMode.clear : BlendMode.srcOver;
    if (points.length == 1) {
      canvas.drawCircle(points.single, width / 2, paint..style = PaintingStyle.fill);
      return;
    }
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length - 1; i++) {
      // curves through the middles make a smooth line out of the points
      final middle = (points[i] + points[i + 1]) / 2;
      path.quadraticBezierTo(points[i].dx, points[i].dy, middle.dx, middle.dy);
    }
    path.lineTo(points.last.dx, points.last.dy);
    canvas.drawPath(path, paint);
  }
}

/// A simple drawing screen as large as Snap!'s stage.
class DrawView extends StatefulWidget {
  const DrawView({super.key, this.start, required this.onCancel, required this.onDone});

  /// A picture to start with, 480 by 360.
  final Uint8List? start;
  final VoidCallback onCancel;

  /// Gets the drawing as a PNG, 480 by 360 with a clear background.
  final Future<void> Function(Uint8List png) onDone;

  @override
  State<DrawView> createState() => _DrawViewState();
}

class _DrawViewState extends State<DrawView> {
  static const _stage = Size(480, 360);

  /// Drawn at twice the size of the stage, to look sharp on a phone.
  static const _scale = 2;
  static const _steps = 20; // that can be undone

  static const _colors = [
    0xFF000000, 0xFFFFFFFF, 0xFF8A8A90, 0xFFFFD23F, 0xFFFF9A3D, 0xFFE5484D, //
    0xFFFF7AB6, 0xFF8250D8, 0xFF2F6BFF, 0xFF4AB8F0, 0xFF2FA85A, 0xFF8A5A2B,
  ];

  final _history = <ui.Image?>[];
  ui.Image? _image;
  _Stroke? _stroke;
  _Tool _tool = _Tool.brush;
  Color _color = const Color(0xFF000000);
  double _width = 10;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.start case final start?) _load(start);
  }

  @override
  void dispose() {
    _image?.dispose();
    for (final each in _history) {
      each?.dispose();
    }
    super.dispose();
  }

  Future<void> _load(Uint8List png) async {
    final codec = await ui.instantiateImageCodec(png);
    final image = (await codec.getNextFrame()).image;
    final large = _render((canvas) => _drawImage(canvas, image));
    image.dispose();
    if (mounted) {
      setState(() => _image = large);
    } else {
      large.dispose();
    }
  }

  void _drawImage(Canvas canvas, ui.Image image) => canvas.drawImageRect(
    image,
    Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
    Offset.zero & _stage,
    Paint()..filterQuality = FilterQuality.medium,
  );

  ui.Image _render(void Function(Canvas canvas) draw, {int scale = _scale}) {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(scale.toDouble());
    canvas.saveLayer(Offset.zero & _stage, Paint()); // so the eraser clears
    draw(canvas);
    canvas.restore();
    final picture = recorder.endRecording();
    final image = picture.toImageSync(_stage.width.toInt() * scale, _stage.height.toInt() * scale);
    picture.dispose();
    return image;
  }

  void _commit(ui.Image image) {
    setState(() {
      _history.add(_image);
      if (_history.length > _steps) _history.removeAt(0)?.dispose();
      _image = image;
      _stroke = null;
    });
  }

  void _undo() {
    if (_history.isEmpty || _busy) return;
    setState(() {
      _image?.dispose();
      _image = _history.removeLast();
    });
  }

  void _endStroke() {
    final stroke = _stroke, image = _image;
    if (stroke == null) return;
    _commit(
      _render((canvas) {
        if (image != null) _drawImage(canvas, image);
        stroke.paint(canvas);
      }),
    );
  }

  Future<void> _fill(Offset at) async {
    if (_busy) return;
    _busy = true;
    try {
      final source = _image ?? _render((_) {});
      final data = await source.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      final width = source.width, height = source.height;
      if (_image == null) source.dispose();
      if (data == null || !mounted) return;
      final pixels = Uint8List.fromList(data.buffer.asUint8List());
      floodFill(
        pixels,
        width,
        height,
        (at.dx * _scale).floor().clamp(0, width - 1),
        (at.dy * _scale).floor().clamp(0, height - 1),
        [
          for (final part in [_color.r, _color.g, _color.b, 1.0]) (part * 255).round(),
        ],
      );
      final done = Completer<ui.Image>();
      // all pixels are either clear or were drawn here, so no blending is lost
      ui.decodeImageFromPixels(
        _premultiplied(pixels),
        width,
        height,
        ui.PixelFormat.rgba8888,
        done.complete,
      );
      final image = await done.future;
      mounted ? _commit(image) : image.dispose();
    } finally {
      _busy = false;
    }
  }

  static Uint8List _premultiplied(Uint8List pixels) {
    for (var i = 0; i < pixels.length; i += 4) {
      final alpha = pixels[i + 3];
      if (alpha == 255) continue;
      for (var j = i; j < i + 3; j++) {
        pixels[j] = pixels[j] * alpha ~/ 255;
      }
    }
    return pixels;
  }

  Future<void> _done() async {
    final image = _image;
    if (image == null || _busy) return;
    _busy = true;
    try {
      final small = _render((canvas) => _drawImage(canvas, image), scale: 1);
      final png = await small.toByteData(format: ui.ImageByteFormat.png);
      small.dispose();
      await widget.onDone(png!.buffer.asUint8List());
    } finally {
      _busy = false;
    }
  }

  Future<void> _cancel() async {
    if (_history.isNotEmpty) {
      final sure = await confirm(
        context,
        title: 'Throw this drawing away?',
        text: 'What you have drawn is not kept.',
        action: 'Throw away',
      );
      if (!sure) return;
    }
    widget.onCancel();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF1B1B1F),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16 + MediaQuery.viewPaddingOf(context).right, 12),
        child: Column(
          children: [
            Row(
              spacing: 8,
              children: [
                IconButton.filled(
                  tooltip: 'Cancel',
                  onPressed: _cancel,
                  style: IconButton.styleFrom(
                    backgroundColor: menuColor,
                    foregroundColor: menuText,
                  ),
                  icon: const Icon(Icons.close),
                ),
                const Expanded(
                  child: Text('Draw', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                ),
                TextButton.icon(
                  onPressed: _history.isEmpty ? null : _undo,
                  icon: const Icon(Icons.undo, size: 20),
                  label: const Text('Undo'),
                ),
                FilledButton(
                  onPressed: _image == null ? null : _done,
                  style: FilledButton.styleFrom(
                    backgroundColor: menuAccent,
                    foregroundColor: const Color(0xFF21005D),
                  ),
                  child: const Text('Done'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 18,
                children: [
                  SingleChildScrollView(
                    child: Column(
                      spacing: 6,
                      children: [for (final tool in _Tool.values) _toolButton(tool)],
                    ),
                  ),
                  Flexible(
                    child: AspectRatio(aspectRatio: _stage.aspectRatio, child: _paper()),
                  ),
                  SizedBox(width: 132, child: SingleChildScrollView(child: _colorsAndWidth())),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolButton(_Tool tool) {
    final on = tool == _tool;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? const Color(0xFF4A4458) : menuColor,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _tool = tool),
          child: SizedBox(
            width: 72,
            height: 56,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 3,
              children: [
                Icon(tool.icon, size: 22, color: menuText),
                Text(tool.label, style: const TextStyle(fontSize: 11, color: menuText)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _paper() => LayoutBuilder(
    builder: (context, box) {
      final scale = box.maxWidth / _stage.width;
      return GestureDetector(
        onPanDown: (details) {
          if (_tool == _Tool.fill) return;
          setState(() => _stroke = _Stroke(_tool, _color, _width, details.localPosition / scale));
        },
        onPanUpdate: (details) {
          if (_stroke == null) return;
          setState(() => _stroke!.add(details.localPosition / scale));
        },
        onPanEnd: (_) => _endStroke(),
        onPanCancel: _endStroke, // a tap makes a dot
        onTapUp: (details) {
          if (_tool == _Tool.fill) _fill(details.localPosition / scale);
        },
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: CustomPaint(
            painter: _PaperPainter(_image, _stroke, _stroke?.points.length ?? 0),
            size: Size.infinite,
          ),
        ),
      );
    },
  );

  Widget _colorsAndWidth() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final value in _colors)
            Semantics(
              button: true,
              selected: _color == Color(value),
              child: GestureDetector(
                onTap: () => setState(() {
                  _color = Color(value);
                  if (_tool == _Tool.eraser) _tool = _Tool.brush;
                }),
                child: Container(
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: _color == Color(value) ? menuAccent : const Color(0xFF49454F),
                      width: _color == Color(value) ? 3 : 1,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: Color(value), shape: BoxShape.circle),
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 8),
      const Text('Thickness', style: TextStyle(fontSize: 12, color: menuFaint)),
      Slider(
        value: _width,
        min: 2,
        max: 48,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        onChanged: (value) => setState(() => _width = value),
      ),
    ],
  );
}

class _PaperPainter extends CustomPainter {
  _PaperPainter(this.image, this.stroke, this.points);

  final ui.Image? image;
  final _Stroke? stroke;

  /// The stroke grows in place, so this tells whether there is more to draw.
  final int points;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    canvas.scale(size.width / 480);
    const stage = Rect.fromLTWH(0, 0, 480, 360);
    canvas.saveLayer(stage, Paint());
    if (image case final image?) {
      canvas.drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        stage,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
    stroke?.paint(canvas);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PaperPainter old) =>
      old.image != image || old.stroke != stroke || old.points != points || stroke != null;
}
