import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'dialogs.dart';
import 'draw_view.dart';
import 'native_menu.dart';
import 'snap_bridge.dart';

/// One card: a sprite, the stage or a costume.
class _Card {
  _Card(Map<String, dynamic> data)
    : id = data['id'] as int?,
      name = data['name'] as String,
      stage = data['stage'] == true,
      current = data['current'] == true,
      hidden = data['hidden'] == true,
      scripts = data['scripts'] as int? ?? 0,
      picture = base64Decode((data['picture'] as String).split(',').last);

  final int? id;
  final String name;
  final bool stage, current, hidden;
  final int scripts;
  final Uint8List picture;
}

enum _Source { arrow, draw, photos, camera }

/// All sprites of the project, and the costumes of each. The work is done by
/// assets/snap/sprites.js.
class SpritesView extends StatefulWidget {
  const SpritesView({super.key, required this.snap, required this.onClose});

  final SnapBridge snap;

  /// Called when the working screen should show again.
  final VoidCallback onClose;

  @override
  State<SpritesView> createState() => SpritesViewState();
}

class SpritesViewState extends State<SpritesView> {
  List<_Card>? _sprites;
  List<_Card> _costumes = [];
  int _worn = -1;

  /// The sprite whose costumes show, or null for the list of sprites.
  _Card? _open;

  /// What is being drawn: a new one, or a change to the costume at [index].
  ({int? index, Uint8List? start})? _drawing;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  /// One step back. False if there is none left in here.
  bool back() {
    if (_drawing != null) {
      setState(() => _drawing = null);
    } else if (_open != null) {
      setState(() => _open = null);
      unawaited(_refresh());
    } else {
      return false;
    }
    return true;
  }

  List<_Card> _cards(Map<String, dynamic>? answer, String key) => [
    for (final each in answer![key] as List) _Card(each as Map<String, dynamic>),
  ];

  Future<void> _refresh() async {
    final open = _open;
    if (open == null) {
      final sprites = _cards(await widget.snap.call('sprites'), 'sprites');
      if (mounted) setState(() => _sprites = sprites);
      return;
    }
    final answer = await widget.snap.call('costumes', {'id': open.id});
    if (!mounted) return;
    setState(() {
      _costumes = _cards(answer, 'costumes');
      _worn = answer!['worn'] as int;
    });
  }

  /// Runs one change at a time, then shows the new state.
  Future<bool> _do(Future<void> Function() action) async {
    if (_busy) return false;
    _busy = true;
    try {
      await action();
      await _refresh();
      return true;
    } catch (error) {
      if (mounted) await showMessage(context, 'That did not work', '$error');
      return false;
    } finally {
      _busy = false;
    }
  }

  Future<void> _call(String method, [Map<String, Object?> args = const {}]) =>
      widget.snap.call(method, args);

  void _say(String text, [VoidCallback? undo]) {
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          width: 320,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 5),
          persist: false,
          action: undo == null ? null : SnackBarAction(label: 'Undo', onPressed: undo),
        ),
      );
  }

  // Sprites

  Future<void> _openScripts(_Card sprite) async {
    if (await _do(() => _call('openSprite', {'id': sprite.id}))) widget.onClose();
  }

  Future<void> _spriteMenu(_Card sprite, Offset at) async {
    final choice = await _menu(at, sprite.name, [
      ('costumes', sprite.stage ? 'Backgrounds' : 'Costumes', Icons.checkroom),
      if (!sprite.stage) ...[
        ('rename', 'Rename', Icons.edit_outlined),
        ('copy', 'Make a copy', Icons.copy_outlined),
        sprite.hidden
            ? ('show', 'Show', Icons.visibility_outlined)
            : ('hide', 'Hide', Icons.visibility_off_outlined),
        ('delete', 'Delete', Icons.delete_outline),
      ],
    ]);
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'costumes':
        setState(() {
          _open = sprite;
          _costumes = [];
        });
        await _refresh();
      case 'rename':
        final name = await askForText(
          context,
          title: 'Rename sprite',
          label: 'Name',
          action: 'Rename',
          initial: sprite.name,
        );
        if (name != null) await _do(() => _call('renameSprite', {'id': sprite.id, 'name': name}));
      case 'copy':
        await _do(() => _call('duplicateSprite', {'id': sprite.id}));
      case 'hide' || 'show':
        await _do(() => _call('hideSprite', {'id': sprite.id, 'hidden': choice == 'hide'}));
      case 'delete':
        if (await _do(() => _call('deleteSprite', {'id': sprite.id}))) {
          _say('${sprite.name} deleted', () => _do(() => _call('undoDeleteSprite')));
        }
    }
  }

  // Costumes

  Future<void> _costumeMenu(int index, Offset at) async {
    final open = _open!, costume = _costumes[index];
    final where = {'id': open.id, 'index': index};
    final choice = await _menu(at, costume.name, [
      ('draw', 'Draw on it', Icons.brush_outlined),
      ('rename', 'Rename', Icons.edit_outlined),
      ('copy', 'Make a copy', Icons.copy_outlined),
      ('delete', 'Delete', Icons.delete_outline),
    ]);
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'draw':
        final answer = await widget.snap.call('costumeToDraw', where);
        final start = base64Decode((answer!['data'] as String).split(',').last);
        if (mounted) setState(() => _drawing = (index: index, start: start));
      case 'rename':
        final name = await askForText(
          context,
          title: open.stage ? 'Rename background' : 'Rename costume',
          label: 'Name',
          action: 'Rename',
          initial: costume.name,
        );
        if (name != null) await _do(() => _call('renameCostume', {...where, 'name': name}));
      case 'copy':
        await _do(() => _call('duplicateCostume', where));
      case 'delete':
        final sure = await confirm(
          context,
          title: 'Delete "${costume.name}"?',
          text: 'Blocks that switch to it will have nothing to show.',
          action: 'Delete',
        );
        if (sure) await _do(() => _call('deleteCostume', where));
    }
  }

  // Adding

  Future<void> _add() async {
    final source = await showDialog<_Source>(
      context: context,
      builder: (context) => _AddDialog(
        title: _open == null
            ? 'Add a sprite'
            : _open!.stage
            ? 'Add a background'
            : 'Add a costume',
        arrow: _open == null,
      ),
    );
    switch (source) {
      case null:
        return;
      case _Source.arrow:
        await _do(() => _call('addSprite'));
      case _Source.draw:
        setState(() => _drawing = (index: null, start: null));
      case _Source.photos || _Source.camera:
        await _do(() => _addPhoto(source));
    }
  }

  Future<void> _addPhoto(_Source source) async {
    final photo = await ImagePicker().pickImage(
      source: source == _Source.camera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 960,
      maxHeight: 720,
      requestFullMetadata: false,
    );
    if (photo == null) return;
    await _call('addPicture', {
      'id': _open?.id,
      'name': 'photo',
      'data':
          'data:${photo.mimeType ?? 'image/jpeg'};base64,${base64Encode(await photo.readAsBytes())}',
    });
  }

  Future<void> _saveDrawing(Uint8List png) async {
    final done = await _do(
      () => _call('saveDrawing', {
        'id': _open?.id,
        'index': _drawing?.index,
        'data': 'data:image/png;base64,${base64Encode(png)}',
      }),
    );
    if (done && mounted) setState(() => _drawing = null);
  }

  // Layout

  Future<String?> _menu(Offset at, String title, List<(String, String, IconData)> items) =>
      showBeside<String>(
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
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: menuFaint,
                    ),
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

  @override
  Widget build(BuildContext context) {
    final open = _open, drawing = _drawing, sprites = _sprites;
    if (drawing != null) {
      return DrawView(
        start: drawing.start,
        onCancel: () => setState(() => _drawing = null),
        onDone: _saveDrawing,
      );
    }
    return Scaffold(
      backgroundColor: const Color(0xFF1B1B1F),
      body: Padding(
        padding: EdgeInsets.fromLTRB(16, 12, 16 + MediaQuery.viewPaddingOf(context).right, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              spacing: 8,
              children: [
                if (open != null) _round(Icons.arrow_back, 'Back to sprites', back),
                Expanded(
                  child: Text(
                    open == null
                        ? 'Sprites'
                        : open.stage
                        ? 'Backgrounds of the stage'
                        : 'Costumes of ${open.name}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                ),
                FilledButton.icon(
                  onPressed: _add,
                  style: FilledButton.styleFrom(
                    backgroundColor: menuAccent,
                    foregroundColor: const Color(0xFF21005D),
                  ),
                  icon: const Icon(Icons.add, size: 20),
                  label: Text(
                    open == null
                        ? 'Add sprite'
                        : open.stage
                        ? 'Add background'
                        : 'Add costume',
                  ),
                ),
                if (open == null) _round(Icons.close, 'Back to the working screen', widget.onClose),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: open == null
                  ? _grid([for (final each in sprites ?? const <_Card>[]) _spriteCard(each)])
                  : _grid([
                      _CardView(
                        name: open.stage ? 'Empty' : 'Arrow',
                        detail: _worn < 0 ? 'On now' : 'No costume',
                        on: _worn < 0,
                        onTap: () => _do(() => _call('wearCostume', {'id': open.id, 'index': -1})),
                        child: open.stage
                            ? const SizedBox()
                            : const Icon(Icons.navigation, size: 48, color: Color(0xFF505050)),
                      ),
                      for (final (i, each) in _costumes.indexed)
                        _CardView(
                          name: each.name,
                          detail: i == _worn ? 'On now' : '${i + 1}',
                          on: i == _worn,
                          onTap: () => _do(() => _call('wearCostume', {'id': open.id, 'index': i})),
                          onMore: (at) => _costumeMenu(i, at),
                          child: Image.memory(each.picture, gaplessPlayback: true),
                        ),
                    ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _round(IconData icon, String label, VoidCallback onPressed) => IconButton.filled(
    onPressed: onPressed,
    tooltip: label,
    style: IconButton.styleFrom(backgroundColor: menuColor, foregroundColor: menuText),
    icon: Icon(icon),
  );

  Widget _grid(List<Widget> cards) => GridView(
    padding: const EdgeInsets.fromLTRB(2, 2, 2, 16),
    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 200,
      mainAxisExtent: 148,
      crossAxisSpacing: 12,
      mainAxisSpacing: 12,
    ),
    children: cards,
  );

  Widget _spriteCard(_Card sprite) => _CardView(
    name: sprite.name,
    detail: sprite.current
        ? 'Open now'
        : sprite.hidden
        ? 'Hidden'
        : switch (sprite.scripts) {
            0 => 'No scripts',
            1 => '1 script',
            final count => '$count scripts',
          },
    on: sprite.current,
    faint: sprite.hidden,
    onTap: () => _openScripts(sprite),
    onMore: (at) => _spriteMenu(sprite, at),
    child: Image.memory(sprite.picture, gaplessPlayback: true),
  );
}

class _CardView extends StatelessWidget {
  const _CardView({
    required this.name,
    required this.detail,
    required this.on,
    required this.onTap,
    required this.child,
    this.onMore,
    this.faint = false,
  });

  final String name, detail;
  final bool on, faint;
  final VoidCallback onTap;

  /// Gets the place on the screen where the menu should show.
  final void Function(Offset at)? onMore;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: menuColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: on ? const BorderSide(color: menuAccent, width: 3) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ColoredBox(
                color: Colors.white,
                child: Center(
                  child: Opacity(opacity: faint ? 0.35 : 1, child: child),
                ),
              ),
            ),
            SizedBox(
              height: 50,
              child: Row(
                children: [
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          detail,
                          maxLines: 1,
                          style: TextStyle(fontSize: 12, color: on ? menuAccent : menuFaint),
                        ),
                      ],
                    ),
                  ),
                  if (onMore case final onMore?)
                    Builder(
                      builder: (context) => IconButton(
                        tooltip: 'More for $name',
                        onPressed: () {
                          final box = context.findRenderObject()! as RenderBox;
                          onMore(box.localToGlobal(box.size.center(Offset.zero)));
                        },
                        icon: const Icon(Icons.more_vert, color: menuText),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddDialog extends StatelessWidget {
  const _AddDialog({required this.title, required this.arrow});

  final String title;
  final bool arrow;

  @override
  Widget build(BuildContext context) {
    Widget tile(_Source source, IconData icon, String name, String detail) => Expanded(
      child: Material(
        color: const Color(0xFF1D1B20),
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => Navigator.pop(context, source),
          child: SizedBox(
            height: 124,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 5,
              children: [
                Icon(icon, size: 32, color: menuAccent),
                Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                FittedBox(
                  child: Text(detail, style: const TextStyle(fontSize: 12, color: menuFaint)),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return Dialog(
      backgroundColor: menuColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Row(
                spacing: 10,
                children: [
                  if (arrow) tile(_Source.arrow, Icons.near_me_outlined, 'Arrow', 'Snap!’s own'),
                  tile(_Source.draw, Icons.brush_outlined, 'Draw', 'Make your own'),
                  tile(_Source.photos, Icons.image_outlined, 'Photos', 'From this device'),
                  tile(_Source.camera, Icons.photo_camera_outlined, 'Camera', 'Take a photo'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
