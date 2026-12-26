import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

/// What the editor asks for: the description of one menu or dialog.
typedef Ask = Map<String, dynamic>;

const menuColor = Color(0xFF2B2930);
const menuLine = Color(0xFF49454F);
const menuText = Color(0xFFE6E0E9);
const menuFaint = Color(0xFFCAC4D0);
const menuAccent = Color(0xFFD0BCFF);
const menuDanger = Color(0xFFFFB4AB);

Rect _rect(Map<String, dynamic> box, Offset offset) => Rect.fromLTWH(
  (box['x'] as num).toDouble(),
  (box['y'] as num).toDouble(),
  (box['width'] as num).toDouble(),
  (box['height'] as num).toDouble(),
).shift(offset);

/// A picture that the editor sent as a data URL.
class SentPicture extends StatelessWidget {
  SentPicture(Map<String, dynamic> picture, {super.key})
    : _bytes = base64Decode((picture['data'] as String).split(',').last),
      _width = (picture['width'] as num).toDouble(),
      _height = (picture['height'] as num).toDouble();

  final Uint8List _bytes;
  final double _width, _height;

  @override
  Widget build(BuildContext context) =>
      Image.memory(_bytes, width: _width, height: _height, fit: BoxFit.contain);
}

/// Shows something next to the block it belongs to. The block stays bright.
/// [offset] is where the web view starts on the screen.
Future<T?> showBeside<T>(
  BuildContext context, {
  required Ask ask,
  required Offset offset,
  required double width,
  required Widget child,
}) {
  final box = ask['box'] as Map<String, dynamic>?;
  final lit = ask['lit'] as Map<String, dynamic>?;
  final at = ask['at'] as Map<String, dynamic>?;
  final anchor = lit != null
      ? _rect(lit, offset)
      : box != null
      ? _rect(box, offset)
      : Rect.fromLTWH(
          (at?['x'] as num? ?? 0).toDouble(),
          (at?['y'] as num? ?? 0).toDouble(),
          0,
          0,
        ).shift(offset);
  final picture = lit == null ? null : SentPicture(lit);
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: lit == null ? const Color(0x66000000) : const Color(0x80000000),
    transitionDuration: const Duration(milliseconds: 160),
    transitionBuilder: (context, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
    pageBuilder: (context, animation, _) => Stack(
      children: [
        if (picture != null)
          Positioned(
            left: anchor.left,
            top: anchor.top,
            child: IgnorePointer(child: picture),
          ),
        CustomSingleChildLayout(
          delegate: _Beside(anchor, offset.dx, MediaQuery.paddingOf(context).right),
          child: ScaleTransition(
            scale: Tween(
              begin: 0.94,
              end: 1.0,
            ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
            child: Material(
              color: menuColor,
              elevation: 16,
              borderRadius: BorderRadius.circular(16),
              clipBehavior: Clip.antiAlias,
              child: SizedBox(width: width, child: child),
            ),
          ),
        ),
      ],
    ),
  );
}

/// Right of the anchor if there is room, else left, else over its end.
class _Beside extends SingleChildLayoutDelegate {
  const _Beside(this.anchor, this.left, this.right);

  final Rect anchor;
  final double left, right;

  static const _gap = 12.0, _edge = 8.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints.loose(Size(constraints.maxWidth, constraints.maxHeight - 2 * _edge));

  @override
  Offset getPositionForChild(Size size, Size child) {
    final maxX = size.width - right - _edge - child.width;
    final double x;
    if (anchor.right + _gap <= maxX) {
      x = anchor.right + _gap;
    } else if (anchor.left - _gap - child.width >= left + _edge) {
      x = anchor.left - _gap - child.width;
    } else {
      x = maxX;
    }
    final y = anchor.center.dy - child.height / 2;
    return Offset(
      math.max(_edge, x),
      y.clamp(_edge, math.max(_edge, size.height - _edge - child.height)),
    );
  }

  @override
  bool shouldRelayout(_Beside old) =>
      old.anchor != anchor || old.left != left || old.right != right;
}

const _icons = <String, IconData>{
  'copy': Icons.copy_outlined,
  'comment': Icons.mode_comment_outlined,
  'change': Icons.swap_horiz,
  'delete': Icons.delete_outline,
  'edit': Icons.edit_outlined,
  'help': Icons.help_outline,
  'picture': Icons.image_outlined,
  'export': Icons.ios_share,
  'import': Icons.file_open_outlined,
  'extract': Icons.open_with,
  'tidy': Icons.sort,
  'block': Icons.extension_outlined,
  'undo': Icons.undo,
  'redo': Icons.redo,
  'lock': Icons.lock_outline,
  'unlock': Icons.lock_open,
  'users': Icons.campaign_outlined,
  'code': Icons.code,
  'ring': Icons.data_object,
};

/// One of Snap!'s menus. Pops with {'path': [...], 'value': ...}, the way to the
/// chosen item through submenus.
class NativeMenu extends StatefulWidget {
  const NativeMenu(this.ask, {super.key});

  final Ask ask;

  /// Wide enough for pictures of blocks, which "Change" offers.
  static double widthFor(Ask ask) {
    var width = 288.0;
    for (final item in (ask['items'] as List).cast<Map<String, dynamic>>()) {
      final picture = item['picture'] as Map<String, dynamic>?;
      if (picture != null) width = math.max(width, (picture['width'] as num) + 40.0);
    }
    return math.min(width, 440);
  }

  @override
  State<NativeMenu> createState() => _NativeMenuState();
}

class _NativeMenuState extends State<NativeMenu> {
  /// The open submenus; -1 is the "More" page.
  final _open = <Map<String, dynamic>>[];

  static const _quickOrder = ['Duplicate', 'Comment', 'Change', 'Delete'];

  List<Map<String, dynamic>> _itemsOf(Map<String, dynamic> menu) =>
      (menu['items'] as List).cast<Map<String, dynamic>>();

  void _choose(Map<String, dynamic> item, [num? value]) => Navigator.pop(context, {
    'path': [
      for (final each in _open)
        if (each['index'] != null) each['index'],
      item['index'],
    ],
    'value': ?value,
  });

  @override
  Widget build(BuildContext context) {
    final menu = _open.lastOrNull ?? widget.ask;
    final items = _itemsOf(menu);
    final quick = [
      for (final name in _quickOrder)
        ...items.where((item) => item['place'] == 'quick' && item['text'] == name),
    ];
    final more = items.where((item) => item['place'] == 'more').toList();
    final rest = _tidy(items.where((item) => item['place'] == null));
    final title = _open.isEmpty ? widget.ask['title'] as String? : menu['text'] as String?;
    final tall = rest.length > 40; // such as all keys: build only what shows

    return PopScope(
      canPop: _open.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_open.removeLast);
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_open.isNotEmpty) ...[
            _row(Icons.arrow_back, title ?? 'Back', () => setState(_open.removeLast), bold: true),
            const Divider(height: 1, color: menuLine),
          ] else if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: menuFaint),
              ),
            ),
          if (quick.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                spacing: 4,
                children: [for (final item in quick) Expanded(child: _quick(item))],
              ),
            ),
            if (rest.isNotEmpty || more.isNotEmpty) const Divider(height: 1, color: menuLine),
          ],
          if (rest.isNotEmpty || more.isNotEmpty)
            Flexible(
              child: ListView.builder(
                shrinkWrap: !tall,
                padding: const EdgeInsets.symmetric(vertical: 4),
                itemCount: rest.length + (more.isEmpty ? 0 : 1),
                itemBuilder: (context, i) => i == rest.length
                    ? _row(
                        Icons.more_horiz,
                        'More',
                        () => setState(() => _open.add({'text': 'More', 'items': _plain(more)})),
                        trailing: const Icon(Icons.chevron_right, size: 20, color: menuFaint),
                      )
                    : _item(rest[i]),
              ),
            ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _plain(List<Map<String, dynamic>> items) => [
    for (final item in items) {...item, 'place': null},
  ];

  /// Without lines at the ends or in a row, which moved items leave behind.
  List<Map<String, dynamic>> _tidy(Iterable<Map<String, dynamic>> items) {
    final result = <Map<String, dynamic>>[];
    for (final item in items) {
      if (item['line'] == true && (result.isEmpty || result.last['line'] == true)) continue;
      result.add(item);
    }
    if (result.isNotEmpty && result.last['line'] == true) result.removeLast();
    return result;
  }

  Widget _quick(Map<String, dynamic> item) {
    final color = item['icon'] == 'delete' ? menuDanger : menuText;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _choose(item),
      child: SizedBox(
        height: 60,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 5,
          children: [
            Icon(_icons[item['icon']], size: 22, color: color),
            FittedBox(
              child: Text(
                item['text'] as String,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _item(Map<String, dynamic> item) {
    if (item['line'] == true) return const Divider(height: 9, color: menuLine);
    if (item['heading'] case final String heading) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Text(heading, style: const TextStyle(fontSize: 12, color: menuFaint)),
      );
    }
    if (item['dial'] case final num dial) {
      return DirectionDial(
        value: dial.toDouble(),
        math: item['bearings'] == 'math',
        onChosen: (value) => _choose(item, value),
      );
    }
    final picture = item['picture'] as Map<String, dynamic>?;
    final checked = item['checked'] as bool?;
    final submenu = item['items'] != null;
    final on = item['current'] == true || checked == true;
    return _row(
      _icons[item['icon']],
      item['empty'] == true ? 'Empty' : item['text'] as String? ?? '',
      () => submenu ? setState(() => _open.add(item)) : _choose(item),
      picture: picture == null ? null : SentPicture(picture),
      color: item['icon'] == 'delete' ? menuDanger : (item['empty'] == true ? menuFaint : menuText),
      on: on,
      trailing: submenu
          ? const Icon(Icons.chevron_right, size: 20, color: menuFaint)
          : on
          ? const Icon(Icons.check, size: 22, color: menuAccent)
          : null,
    );
  }

  Widget _row(
    IconData? icon,
    String text,
    VoidCallback onTap, {
    Widget? picture,
    Widget? trailing,
    Color color = menuText,
    bool bold = false,
    bool on = false,
  }) {
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 46),
          color: on ? const Color(0xFF3D3749) : null,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            spacing: 14,
            children: [
              if (icon != null) Icon(icon, size: 22, color: color),
              ?picture,
              Expanded(
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    color: color,
                    fontWeight: bold ? FontWeight.w700 : null,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// Turn the arrow to choose a direction.
class DirectionDial extends StatefulWidget {
  const DirectionDial({super.key, required this.value, required this.math, required this.onChosen});

  final double value;

  /// Whether 0 points right and angles grow to the left, as in mathematics.
  /// Otherwise 0 is up and they grow to the right, as on a compass.
  final bool math;
  final ValueChanged<int> onChosen;

  @override
  State<DirectionDial> createState() => _DirectionDialState();
}

class _DirectionDialState extends State<DirectionDial> {
  late double _value = widget.value;

  static const _size = 112.0;

  void _turn(Offset at) {
    final d = at - const Offset(_size / 2, _size / 2);
    if (d.distance < 8) return;
    final right = math.atan2(d.dy, d.dx) * 180 / math.pi; // clockwise from the right
    final angle = widget.math ? -right : right + 90;
    setState(() => _value = ((angle / 5).round() * 5) % 360);
  }

  @override
  Widget build(BuildContext context) {
    final turn = widget.math ? -_value : _value - 90;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          GestureDetector(
            onPanDown: (details) => _turn(details.localPosition),
            onPanUpdate: (details) => _turn(details.localPosition),
            child: Container(
              width: _size,
              height: _size,
              decoration: const BoxDecoration(color: Color(0xFF1D1B20), shape: BoxShape.circle),
              child: Transform.rotate(
                angle: turn * math.pi / 180,
                child: const Icon(Icons.arrow_forward, size: 72, color: menuAccent),
              ),
            ),
          ),
          Column(
            spacing: 8,
            children: [
              Text(
                '${_value.round()}°',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              ),
              FilledButton(
                onPressed: () => widget.onChosen(_value.round()),
                child: const Text('Use'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A short menu beside the point [at], such as the menu of a card.
Future<String?> showItemMenu(
  BuildContext context,
  Offset at,
  String title,
  List<(String, String, IconData)> items,
) => showBeside<String>(
  context,
  ask: {
    'at': {'x': at.dx, 'y': at.dy},
  },
  offset: Offset.zero,
  width: 224,
  child: Builder(
    builder: (context) => SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: menuFaint),
            ),
          ),
          for (final (key, label, icon) in items) ...[
            if (key == 'delete') const Divider(height: 9, color: menuLine),
            InkWell(
              onTap: () => Navigator.pop(context, key),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  spacing: 14,
                  children: [
                    Icon(icon, size: 22, color: key == 'delete' ? menuDanger : menuText),
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 14,
                        color: key == 'delete' ? menuDanger : menuText,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  ),
);
