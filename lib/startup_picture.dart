import 'dart:math';

import 'package:flutter/material.dart';

/// The Mathegramming start-up picture, on white. The phone's own start-up
/// screen shows the same picture at the same size (600 wide, see
/// LaunchScreen.storyboard and launch_background.xml), or plain white on
/// Android 12 and later, so this continues it while Snap! and the block
/// library load.
class StartupPicture extends StatelessWidget {
  const StartupPicture({super.key});

  static const _width = 600.0, _aspect = 820 / 384;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.white,
      child: LayoutBuilder(
        builder: (context, box) => Center(
          child: Image(
            image: const AssetImage('assets/brand/splash.png'),
            // smaller only where a screen is too small for it
            width: min(_width, min(box.maxWidth * 0.92, box.maxHeight * 0.85 * _aspect)),
            semanticLabel: 'Mathegramming: visual math with programming and creativity',
          ),
        ),
      ),
    );
  }
}
