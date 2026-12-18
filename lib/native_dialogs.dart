import 'package:flutter/material.dart';

import 'native_menu.dart';
import 'slot_dialog.dart';

/// Shows what the editor asked for. Answers null if the user closed it.
/// [offset] is where the web view starts on the screen.
Future<Map<String, Object?>?> showAsk(
  BuildContext context,
  Ask ask,
  Offset offset, {
  required void Function(int note, Object? instrument) onNote,
  required Future<Map<String, dynamic>?> Function(Map<String, Object?> settings)
  onPreview,
}) {
  switch (ask['kind']) {
    case 'menu':
      return showBeside(
        context,
        ask: ask,
        offset: offset,
        width: NativeMenu.widthFor(ask),
        child: NativeMenu(ask),
      );
    case 'piano':
      return _show(
        context,
        _PianoDialog(
          note: (ask['note'] as num).round(),
          onNote: (note) => onNote(note, ask['instrument']),
        ),
      );
    case 'color':
      return _show(context, _ColorDialog((ask['color'] as List).cast<num>()));
    case 'block':
      return _show(context, _BlockDialog(ask));
    case 'slot':
      return _show(context, SlotDialog(ask, onPreview: onPreview));
    case 'text':
      return _show(context, _AskTextDialog(ask));
    default:
      return _show(context, _MessageDialog(ask));
  }
}

Future<Map<String, Object?>?> _show(BuildContext context, Widget dialog) =>
    showDialog<Map<String, Object?>>(
      context: context,
      builder: (context) => dialog,
    );

/// Red, green and blue, or null if the user closed it.
Future<List<int>?> chooseColor(BuildContext context, List<num> color) async =>
    (await _show(context, _ColorDialog(color)))?['color'] as List<int>?;

/// The frame of all dialogs here. Landscape leaves little height, less still
/// above the keyboard, so everything is compact and scrolls.
class CompactDialog extends StatelessWidget {
  const CompactDialog({
    super.key,
    required this.title,
    required this.actions,
    required this.children,
    this.width = 400,
    this.beside,
  });

  final String title;

  /// Goes left of the buttons.
  final Widget? beside;
  final List<Widget> children, actions;
  final double width;

  @override
  Widget build(BuildContext context) {
    // above a keyboard there is only room for the field and the buttons
    final tight = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Dialog(
      backgroundColor: menuColor,
      insetPadding: EdgeInsets.symmetric(
        horizontal: 24,
        vertical: tight ? 4 : 8,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Padding(
          padding: tight
              ? const EdgeInsets.fromLTRB(20, 4, 20, 4)
              : const EdgeInsets.fromLTRB(24, 16, 24, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (title.isNotEmpty && !tight)
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              Flexible(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(vertical: tight ? 6 : 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 10,
                    children: children,
                  ),
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                spacing: 8,
                children: [
                  if (beside != null) ...[
                    Expanded(child: beside!),
                    const SizedBox(width: 8),
                  ],
                  ...actions,
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Snap!'s buttons, with the one that does it last.
List<Widget> _buttons(
  BuildContext context,
  Ask ask, {
  required VoidCallback onMain,
  bool danger = false,
}) {
  final labels = (ask['buttons'] as List).cast<String>();
  final main = danger ? 'Delete' : (labels.first == 'Ok' ? 'OK' : labels.first);
  return [
    for (var i = labels.length - 1; i > 0; i--)
      TextButton(
        onPressed: () => labels[i] == 'Cancel'
            ? Navigator.pop(context)
            : Navigator.pop(context, {'button': i}),
        child: Text(danger && labels[i] == 'No' ? 'Cancel' : labels[i]),
      ),
    FilledButton(
      onPressed: onMain,
      style: danger
          ? FilledButton.styleFrom(
              backgroundColor: menuDanger,
              foregroundColor: const Color(0xFF690005),
            )
          : null,
      child: Text(main),
    ),
  ];
}

class _MessageDialog extends StatelessWidget {
  const _MessageDialog(this.ask);

  final Ask ask;

  @override
  Widget build(BuildContext context) {
    final title = ask['title'] as String, text = ask['text'] as String;
    final buttons = (ask['buttons'] as List).cast<String>();
    final danger =
        buttons.firstOrNull == 'Yes' &&
        RegExp(
          r'\b(delete|remove)',
          caseSensitive: false,
        ).hasMatch('$title $text');
    final picture = ask['picture'] as Map<String, dynamic>?;
    return CompactDialog(
      title: title,
      actions: _buttons(
        context,
        ask,
        danger: danger,
        onMain: () => Navigator.pop(context, {'button': 0}),
      ),
      children: [
        if (picture != null)
          Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SentPicture(picture),
            ),
          ),
        if (text.isNotEmpty)
          // Snap! breaks its lines for its own window: let them flow instead
          Text(
            text.replaceAll(RegExp(r'(?<!\n)\n(?!\n)'), ' '),
            style: const TextStyle(
              fontSize: 14,
              height: 1.45,
              color: menuFaint,
            ),
          ),
      ],
    );
  }
}

class _AskTextDialog extends StatefulWidget {
  const _AskTextDialog(this.ask);

  final Ask ask;

  @override
  State<_AskTextDialog> createState() => _AskTextDialogState();
}

class _AskTextDialogState extends State<_AskTextDialog> {
  late final _text = TextEditingController(text: widget.ask['text'] as String)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: (widget.ask['text'] as String).length,
    );
  late final _choices = (widget.ask['choices'] as List?)?.cast<String>();
  String? _choice;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() => Navigator.pop(context, {
    'button': 0,
    'choice': _choice,
    'text': _text.text,
  });

  @override
  Widget build(BuildContext context) {
    final ask = widget.ask;
    final lines = ask['lines'] == true, numeric = ask['numeric'] == true;
    final picture = ask['picture'] as Map<String, dynamic>?;
    final note = ask['note'] as String?;
    return CompactDialog(
      title: ask['title'] as String,
      width: lines ? 560 : 400,
      actions: _buttons(context, ask, onMain: _submit),
      children: [
        if (picture != null)
          Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: SentPicture(picture),
            ),
          ),
        if (ask['readOnly'] != true)
          TextField(
            controller: _text,
            autofocus: true,
            maxLines: lines ? 6 : 1,
            style: lines
                ? const TextStyle(fontFamily: 'monospace', fontSize: 13)
                : null,
            keyboardType: lines
                ? TextInputType.multiline
                : numeric
                ? const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  )
                : null,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) => _choice = null,
            onSubmitted: lines ? null : (_) => _submit(),
          ),
        if (_choices case final choices? when choices.isNotEmpty)
          Wrap(
            spacing: 8,
            children: [
              for (final choice in choices)
                ChoiceChip(
                  label: Text(choice),
                  selected: _choice == choice,
                  onSelected: (_) => setState(() {
                    _choice = choice;
                    _text.text = choice;
                  }),
                ),
            ],
          ),
        if (note != null && note.isNotEmpty)
          Text(note, style: const TextStyle(fontSize: 12, color: menuFaint)),
      ],
    );
  }
}

/// A row of which one can be on.
class Segments<T> extends StatelessWidget {
  const Segments({
    super.key,
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final Map<T, String> options;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1D1B20),
      borderRadius: BorderRadius.circular(22),
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: Row(
          children: [
            for (final MapEntry(:key, value: label) in options.entries)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: key == value,
                  child: Material(
                    color: key == value
                        ? const Color(0xFF4A4458)
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(20),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => onChanged(key),
                      child: Container(
                        height: 40,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        child: FittedBox(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: key == value
                                  ? const Color(0xFFE8DEF8)
                                  : menuFaint,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Make a block", and changing the category or kind of one.
class _BlockDialog extends StatefulWidget {
  const _BlockDialog(this.ask);

  final Ask ask;

  @override
  State<_BlockDialog> createState() => _BlockDialogState();
}

class _BlockDialogState extends State<_BlockDialog> {
  late final bool _isNew = widget.ask['text'] != null;
  late final _name = TextEditingController(
    text: widget.ask['text'] as String? ?? '',
  );
  late String _category = widget.ask['category'] as String;
  late String? _kind = widget.ask['blockType'] as String?;
  late bool? _global = widget.ask['global'] as bool?;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (_isNew && _name.text.trim().isEmpty) return;
    Navigator.pop(context, {
      'button': 0,
      'text': _isNew ? _name.text.trim() : null,
      'category': _category,
      'blockType': _kind,
      'global': _global,
    });
  }

  @override
  Widget build(BuildContext context) {
    final categories = (widget.ask['categories'] as List)
        .cast<Map<String, dynamic>>();
    final picture = widget.ask['picture'] as Map<String, dynamic>?;
    return CompactDialog(
      title: _isNew ? 'Make a block' : 'Change this block',
      width: 600,
      beside: switch (_global) {
        final global? => Segments(
          options: const {true: 'For all sprites', false: 'Only for this one'},
          value: global,
          onChanged: (value) => setState(() => _global = value),
        ),
        null => null,
      },
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ListenableBuilder(
          listenable: _name,
          builder: (context, _) => FilledButton(
            onPressed: _isNew && _name.text.trim().isEmpty ? null : _submit,
            child: Text(_isNew ? 'Create' : 'Change'),
          ),
        ),
      ],
      children: [
        if (picture != null)
          Align(alignment: Alignment.centerLeft, child: SentPicture(picture)),
        if (_isNew)
          TextField(
            controller: _name,
            decoration: const InputDecoration(
              labelText: 'Name',
              border: OutlineInputBorder(),
              isDense: true,
            ),
            textInputAction: TextInputAction.done,
          ),
        GridView.count(
          crossAxisCount: 5,
          mainAxisSpacing: 6,
          crossAxisSpacing: 6,
          childAspectRatio: 2.7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [for (final each in categories) _categoryButton(each)],
        ),
        if (_kind case final kind?)
          Segments(
            options: const {
              'command': 'Command',
              'reporter': 'Reporter',
              'predicate': 'Predicate',
              'hat': 'Hat block',
            },
            value: kind,
            onChanged: (value) => setState(() => _kind = value),
          ),
      ],
    );
  }

  Widget _categoryButton(Map<String, dynamic> category) {
    final [r, g, b] = (category['color'] as List).cast<int>();
    final color = Color.fromARGB(255, r, g, b);
    final on = category['name'] == _category;
    final text = !on || color.computeLuminance() < 0.2
        ? Colors.white
        : const Color(0xFF141218);
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? color : const Color(0xFF1D1B20),
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _category = category['name'] as String),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              spacing: 6,
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: on ? text : color,
                    shape: BoxShape.circle,
                  ),
                ),
                Expanded(
                  child: Text(
                    category['label'] as String,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ColorDialog extends StatefulWidget {
  const _ColorDialog(this.color);

  final List<num> color;

  @override
  State<_ColorDialog> createState() => _ColorDialogState();
}

class _ColorDialogState extends State<_ColorDialog> {
  late HSVColor _color = HSVColor.fromColor(
    Color.fromARGB(
      255,
      widget.color[0].round(),
      widget.color[1].round(),
      widget.color[2].round(),
    ),
  );

  static const _swatches = [
    0xFF000000,
    0xFF808080,
    0xFFFFFFFF,
    0xFF8A5A2B,
    0xFFE5484D,
    0xFFFF9A3D,
    0xFFFFD23F, //
    0xFF2FA85A, 0xFF4AB8F0, 0xFF2F6BFF, 0xFF8250D8, 0xFFFF7AB6,
  ];

  @override
  Widget build(BuildContext context) {
    return CompactDialog(
      title: 'Choose a colour',
      width: 480,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final color = _color.toColor();
            Navigator.pop(context, {
              'color': [
                for (final part in [color.r, color.g, color.b])
                  (part * 255).round(),
              ],
            });
          },
          child: const Text('Use'),
        ),
      ],
      children: [
        Row(
          spacing: 16,
          children: [
            Container(
              width: 72,
              height: 84,
              decoration: BoxDecoration(
                color: _color.toColor(),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: menuLine),
              ),
            ),
            Expanded(
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                children: [
                  for (final value in _swatches)
                    _Swatch(
                      Color(value),
                      on: _color.toColor() == Color(value),
                      onTap: () => setState(
                        () => _color = HSVColor.fromColor(Color(value)),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        _slider('Colour', _color.hue, 360, (v) => _color.withHue(v)),
        _slider(
          'Strength',
          _color.saturation,
          1,
          (v) => _color.withSaturation(v),
        ),
        _slider('Brightness', _color.value, 1, (v) => _color.withValue(v)),
      ],
    );
  }

  Widget _slider(
    String label,
    double value,
    double max,
    HSVColor Function(double) change,
  ) {
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          SizedBox(
            width: 76,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: menuFaint),
            ),
          ),
          Expanded(
            child: Slider(
              value: value,
              max: max,
              label: label,
              onChanged: (value) => setState(() => _color = change(value)),
            ),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch(this.color, {required this.on, required this.onTap});

  final Color color;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: on ? menuAccent : menuLine,
            width: on ? 3 : 1,
          ),
        ),
      ),
    ),
  );
}

/// Two octaves of piano keys for a note block.
class _PianoDialog extends StatefulWidget {
  const _PianoDialog({required this.note, required this.onNote});

  final int note;
  final void Function(int note) onNote;

  @override
  State<_PianoDialog> createState() => _PianoDialogState();
}

class _PianoDialogState extends State<_PianoDialog> {
  late int _note = widget.note;

  /// The C at the left end. 12 * 10 is the last one with two octaves above it.
  late int _first = (widget.note ~/ 12 * 12).clamp(0, 120);

  static const _names = [
    'C',
    'C♯',
    'D',
    'E♭',
    'E',
    'F',
    'F♯',
    'G',
    'G♯',
    'A',
    'B♭',
    'B',
  ];
  static const _white = [0, 2, 4, 5, 7, 9, 11];

  void _play(int note) {
    setState(() => _note = note);
    widget.onNote(note);
  }

  @override
  Widget build(BuildContext context) {
    return CompactDialog(
      title: 'Choose a note',
      width: 640,
      actions: [
        Expanded(
          child: Text(
            '${_names[_note % 12]}${_note ~/ 12 - 1}  ·  $_note',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: menuAccent,
            ),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, {'note': _note}),
          child: const Text('Use'),
        ),
      ],
      children: [
        Row(
          spacing: 4,
          children: [
            IconButton(
              tooltip: 'Lower',
              onPressed: _first == 0
                  ? null
                  : () => setState(() => _first -= 12),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(child: SizedBox(height: 170, child: _keys())),
            IconButton(
              tooltip: 'Higher',
              onPressed: _first >= 120
                  ? null
                  : () => setState(() => _first += 12),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ],
    );
  }

  Widget _keys() => LayoutBuilder(
    builder: (context, box) {
      final width = box.maxWidth / 14;
      return Stack(
        children: [
          for (var i = 0; i < 14; i++)
            _key(
              _first + i ~/ 7 * 12 + _white[i % 7],
              i * width,
              width - 2,
              box.maxHeight,
              true,
            ),
          for (var i = 0; i < 14; i++)
            if (i % 7 != 2 && i % 7 != 6)
              _key(
                _first + i ~/ 7 * 12 + _white[i % 7] + 1,
                (i + 0.68) * width,
                width * 0.64,
                box.maxHeight * 0.6,
                false,
              ),
        ],
      );
    },
  );

  Widget _key(int note, double left, double width, double height, bool white) {
    final on = note == _note;
    return Positioned(
      left: left,
      top: 0,
      width: width,
      height: height,
      child: Semantics(
        button: true,
        label: '${_names[note % 12]}${note ~/ 12 - 1}',
        child: GestureDetector(
          onTapDown: (_) => _play(note),
          child: Container(
            alignment: Alignment.bottomCenter,
            padding: const EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(
              color: on ? menuAccent : (white ? Colors.white : Colors.black),
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(6),
              ),
            ),
            child: white && note % 12 == 0
                ? Text(
                    'C${note ~/ 12 - 1}',
                    style: const TextStyle(
                      fontSize: 11,
                      color: Color(0xFF1D1B20),
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
  }
}
