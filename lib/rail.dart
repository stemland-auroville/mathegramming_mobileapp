import 'dart:typed_data';

import 'package:flutter/material.dart';

/// The native navigation rail: Blocks, Sprites, Output, Run, Stop, More.
class Rail extends StatelessWidget {
  const Rail({
    super.key,
    required this.sprite,
    required this.blocksOn,
    required this.spritesOn,
    required this.outputOn,
    required this.moreOn,
    required this.onBlocks,
    required this.onSprites,
    required this.onOutput,
    required this.onRun,
    required this.onStop,
    required this.onMore,
    this.wide = false,
  });

  /// A computer's large window: a little larger, and Run and Stop are beside
  /// the stage instead.
  final bool wide;

  static double widthFor({required bool wide}) => wide ? 84 : 68;

  /// A picture of the sprite whose scripts are open.
  final Uint8List? sprite;
  final bool blocksOn, spritesOn, outputOn, moreOn;
  final VoidCallback onBlocks, onSprites, onOutput, onRun, onStop, onMore;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: widthFor(wide: wide),
      color: const Color(0xFF141218),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        spacing: 4,
        children: [
          _item(
            _Destination(
              icon: CustomPaint(size: const Size.square(24), painter: _PuzzlePainter()),
              label: 'Blocks',
              on: blocksOn,
              onTap: onBlocks,
            ),
          ),
          _item(
            _Destination(
              icon: Container(
                width: 32,
                height: 24,
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: sprite == null ? null : Image.memory(sprite!, gaplessPlayback: true),
              ),
              label: 'Sprites',
              on: spritesOn,
              onTap: onSprites,
            ),
          ),
          _item(
            _Destination(
              icon: const Icon(Icons.web_asset, size: 22, color: _foreground),
              label: 'Output',
              on: outputOn,
              onTap: onOutput,
            ),
          ),
          if (!wide) ...[
            _item(_Control(label: 'Run', painter: _FlagPainter(), onTap: onRun)),
            _item(_Control(label: 'Stop', painter: _StopPainter(), onTap: onStop)),
          ],
          _item(
            _Destination(
              icon: const Icon(Icons.more_vert, size: 22, color: _foreground),
              label: 'More',
              on: moreOn,
              onTap: onMore,
            ),
          ),
        ],
      ),
    );
  }

  Widget _item(Widget child) => Flexible(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: wide ? 72 : 62, minWidth: double.infinity),
      child: child,
    ),
  );
}

class _Destination extends StatelessWidget {
  const _Destination({
    required this.icon,
    required this.label,
    required this.on,
    required this.onTap,
  });

  final Widget icon;
  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? const Color(0xFF4A4458) : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 4,
            children: [
              SizedBox(width: 32, height: 24, child: Center(child: icon)),
              Text(
                label,
                maxLines: 1,
                textScaler: TextScaler.noScaling,
                style: const TextStyle(fontSize: 11, color: Color(0xFFE6E0E9), height: 1.2),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Snap!'s own control bar button: an icon in a dark rounded pill, no label.
class _Control extends StatelessWidget {
  const _Control({required this.label, required this.painter, required this.onTap});

  final String label;
  final CustomPainter painter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Center(
          child: Container(
            width: 54,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFF3A3A3D),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFF4A4A4E)),
            ),
            alignment: Alignment.center,
            child: CustomPaint(size: const Size.square(21), painter: painter),
          ),
        ),
      ),
    );
  }
}

const _foreground = Color(0xFFE6E0E9);
const _shadow = Color(0xFF1C1C1E);

/// Both icons use the shapes and colours of Snap!'s symbols.js, on a 14 unit
/// grid with Snap!'s one unit shadow at the top left.
void _onSnapGrid(Canvas canvas, Size size, Color color, void Function(Color) draw) {
  canvas.scale(size.width / 16);
  canvas.translate(0.5, 0.5);
  draw(_shadow);
  canvas.translate(1, 1);
  draw(color);
}

/// An outlined puzzle piece on a 24 unit grid: bump on top, notch on the right.
class _PuzzlePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const bump = Radius.circular(2.7), corner = Radius.circular(1);
    canvas.scale(size.width / 24);
    canvas.drawPath(
      Path()
        ..moveTo(5, 7)
        ..lineTo(9.3, 7)
        ..arcToPoint(const Offset(14.7, 7), radius: bump)
        ..lineTo(19, 7)
        ..arcToPoint(const Offset(20, 8), radius: corner)
        ..lineTo(20, 11.3)
        ..arcToPoint(const Offset(20, 16.7), radius: bump, clockwise: false)
        ..lineTo(20, 20)
        ..arcToPoint(const Offset(19, 21), radius: corner)
        ..lineTo(5, 21)
        ..arcToPoint(const Offset(4, 20), radius: corner)
        ..lineTo(4, 8)
        ..arcToPoint(const Offset(5, 7), radius: corner)
        ..close(),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..color = _foreground,
    );
  }

  @override
  bool shouldRepaint(_PuzzlePainter oldDelegate) => false;
}

class _FlagPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    _onSnapGrid(canvas, size, const Color(0xFF00C800), (color) {
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..color = color;
      canvas.drawLine(const Offset(0.58, 0), const Offset(0.58, 14), paint..strokeWidth = 1.17);
      canvas.drawPath(
        Path()
          ..moveTo(0, 3.5)
          ..cubicTo(11.2, 3.5, 1.4, 7, 14, 7),
        paint..strokeWidth = 7,
      );
    });
  }

  @override
  bool shouldRepaint(_FlagPainter oldDelegate) => false;
}

class _StopPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    _onSnapGrid(canvas, size, const Color(0xFFC80000), (color) {
      canvas.drawPath(
        Path()..addPolygon(const [
          Offset(4.32, 0),
          Offset(9.68, 0),
          Offset(14, 4.32),
          Offset(14, 9.68),
          Offset(9.68, 14),
          Offset(4.32, 14),
          Offset(0, 9.68),
          Offset(0, 4.32),
        ], true),
        Paint()..color = color,
      );
    });
  }

  @override
  bool shouldRepaint(_StopPainter oldDelegate) => false;
}
