import 'dart:async';

import 'package:flutter/material.dart';

import 'native_dialogs.dart';
import 'native_menu.dart';

/// The settings of one word or input of the user's own block.
class SlotDialog extends StatefulWidget {
  const SlotDialog(this.ask, {super.key, required this.onPreview});

  final Ask ask;

  /// Answers a picture of the block as it would look with these settings.
  final Future<Map<String, dynamic>?> Function(Map<String, Object?> settings) onPreview;

  @override
  State<SlotDialog> createState() => _SlotDialogState();
}

enum _Type {
  any('%s', 'Anything'),
  number('%n', 'Number'),
  text('%txt', 'Text'),
  boolean('%b', 'Yes or no'),
  list('%l', 'List'),
  color('%clr', 'Colour'),
  blocks('%cs', 'Blocks inside'),
  command('%cmdRing', 'Command'),
  reporter('%repRing', 'Reporter'),
  predicate('%predRing', 'Predicate'),
  anyLater('%anyUE', 'Anything, later'),
  booleanLater('%boolUE', 'Yes or no, later');

  const _Type(this.spec, this.label);

  final String spec, label;

  static _Type? of(String? spec) => values.where((type) => type.spec == spec).firstOrNull;

  /// Whether it can have choices, and a text or number to start with.
  bool get isTyped => const {any, number, text, anyLater}.contains(this);
  bool get isBoolean => this == boolean || this == booleanLater;
}

class _SlotDialogState extends State<SlotDialog> {
  late final Ask _ask = widget.ask;
  late final _name = TextEditingController(text: _ask['text'] as String);
  late final _value = TextEditingController(text: _ask['value'] as String);
  late final _options = TextEditingController(text: _ask['options'] as String? ?? '');

  /// The fields move to another layout when the keyboard opens. These keep the
  /// one that is being edited alive, or the keyboard would close again.
  final _nameKey = GlobalKey(), _valueKey = GlobalKey(), _optionsKey = GlobalKey();
  late final _taken = (_ask['taken'] as List).cast<String>();
  late bool _isInput = _ask['isInput'] as bool;

  /// Null for a special type of Snap!, which stays until another one is chosen.
  late _Type? _type = _Type.of(_ask['slotType'] as String?) ?? (_isInput ? null : _Type.any);
  late String _arity = _ask['arity'] as String;
  late bool? _yes = _ask['yes'] as bool?;
  late List<int>? _color = (_ask['color'] as List?)?.cast<int>();
  late bool _readOnly = _ask['readOnly'] as bool;
  late bool _loop = _ask['loop'] as bool;
  late Map<String, dynamic>? _picture = _ask['picture'] as Map<String, dynamic>?;
  bool _more = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    for (final field in [_name, _value, _options]) {
      field.addListener(_changed);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final field in [_name, _value, _options]) {
      field.dispose();
    }
    super.dispose();
  }

  Map<String, Object?> get _settings => {
    'isInput': _isInput,
    'text': _name.text.trim(),
    'slotType': _type?.spec,
    'arity': _arity,
    'value': _value.text,
    'yes': _yes,
    'color': _color,
    'options': _ask['options'] == null ? null : _options.text,
    'readOnly': _readOnly,
    'loop': _loop,
  };

  /// Draws the block again, once the user pauses for a moment.
  void _changed() {
    if (!mounted) return;
    setState(() {});
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 80), () async {
      final answer = await widget.onPreview(_settings);
      final picture = answer?['picture'] as Map<String, dynamic>?;
      if (mounted && picture != null) setState(() => _picture = picture);
    });
  }

  void _set(VoidCallback change) {
    change();
    _changed();
  }

  /// Why this cannot be saved yet, or null.
  String? get _problem {
    final name = _name.text.trim();
    if (_isInput && _taken.contains(name)) return 'Another input has this name';
    return null;
  }

  bool get _isVariable => _isInput && _arity == 'variable';
  bool get _hasMore =>
      _isInput &&
      !_isVariable &&
      ((_type?.isTyped ?? false) || (_type == _Type.blocks && _arity == 'one'));

  @override
  Widget build(BuildContext context) {
    final tight = MediaQuery.viewInsetsOf(context).bottom > 0;
    final showMore = _more && _hasMore;
    final canSave = _name.text.trim().isNotEmpty && _problem == null;
    return CompactDialog(
      title: '',
      width: 700,
      beside: Row(
        children: [
          if (_ask['canDelete'] == true)
            TextButton(
              onPressed: () => Navigator.pop(context, {'isDeleted': true}),
              style: TextButton.styleFrom(foregroundColor: menuDanger),
              child: const Text('Delete'),
            ),
          if (_hasMore)
            TextButton(
              onPressed: () => setState(() => _more = !_more),
              child: Text(showMore ? 'Back' : 'More options'),
            ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: canSave ? () => Navigator.pop(context, _settings) : null,
          child: const Text('Done'),
        ),
      ],
      children: [
        if (tight)
          // above the keyboard there is only room for the fields
          showMore
              ? _choices(lines: 2)
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [
                    Expanded(child: _nameField()),
                    if (_hasValue) Expanded(child: _valueField()),
                  ],
                )
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 24,
            children: [
              SizedBox(width: 248, child: _left()),
              Expanded(
                child: !_isInput
                    ? _symbols()
                    : showMore
                    ? _moreOptions()
                    : _typesAndCount(),
              ),
            ],
          ),
      ],
    );
  }

  Widget _left() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      Segments(
        options: const {true: 'Input', false: 'Words'},
        value: _isInput,
        onChanged: (value) => _set(() => _isInput = value),
      ),
      Container(
        height: 62,
        padding: const EdgeInsets.all(8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFF1B1B1F),
          borderRadius: BorderRadius.circular(12),
        ),
        child: _picture == null
            ? null
            : FittedBox(fit: BoxFit.scaleDown, child: SentPicture(_picture!)),
      ),
      _nameField(),
      if (_hasValue)
        _valueField()
      else if (_isInput && _arity == 'one' && (_type?.isBoolean ?? false))
        _booleanField()
      else if (_isInput && _arity == 'one' && _type == _Type.color)
        _colorField(),
    ],
  );

  bool get _hasValue => _isVariable || (_isInput && _arity == 'one' && (_type?.isTyped ?? false));

  Widget _field(
    GlobalKey key,
    TextEditingController controller,
    String label, {
    String? error,
    TextInputType? keyboard,
  }) => TextField(
    key: key,
    controller: controller,
    keyboardType: keyboard,
    textInputAction: TextInputAction.done,
    decoration: InputDecoration(
      labelText: label,
      errorText: error,
      border: const OutlineInputBorder(),
      isDense: true,
    ),
  );

  Widget _nameField() => _field(
    _nameKey,
    _name,
    _isInput ? 'Name of the input' : 'Words on the block',
    error: _problem,
  );

  Widget _valueField() => _field(
    _valueKey,
    _value,
    'Starts with',
    keyboard: _type == _Type.number && !_isVariable
        ? const TextInputType.numberWithOptions(decimal: true, signed: true)
        : null,
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: menuFaint),
    ),
  );

  Widget _booleanField() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _label('Starts with'),
      Segments<bool?>(
        options: const {null: 'Empty', true: 'Yes', false: 'No'},
        value: _yes,
        onChanged: (value) => _set(() => _yes = value),
      ),
    ],
  );

  Widget _colorField() {
    final color = _color ?? const [145, 26, 68];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _label('Starts with'),
        Semantics(
          button: true,
          label: 'Choose a colour',
          child: Material(
            color: Color.fromARGB(255, color[0], color[1], color[2]),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: menuFaint),
            ),
            child: InkWell(
              onTap: () async {
                final chosen = await chooseColor(context, color);
                if (chosen != null && mounted) _set(() => _color = chosen);
              },
              child: const SizedBox(height: 44),
            ),
          ),
        ),
      ],
    );
  }

  Widget _typesAndCount() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _label(
        _type == null && !_isVariable
            ? 'Special input of Snap!. It stays, unless you choose another.'
            : 'What goes in here?',
      ),
      Opacity(
        opacity: _isVariable ? 0.4 : 1,
        child: IgnorePointer(
          ignoring: _isVariable,
          child: GridView.count(
            crossAxisCount: 4,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
            childAspectRatio: 1.62,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [for (final type in _Type.values) _typeButton(type)],
          ),
        ),
      ),
      const SizedBox(height: 10),
      _label('How many?'),
      Segments(
        options: const {'one': 'One', 'several': 'Several', 'variable': 'A variable'},
        value: _arity,
        onChanged: (value) => _set(() {
          _arity = value;
          _type ??= value == 'variable' ? _Type.any : null;
        }),
      ),
    ],
  );

  Widget _typeButton(_Type type) {
    final on = type == _type && !_isVariable;
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? const Color(0xFF4A4458) : const Color(0xFF1D1B20),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: on ? const BorderSide(color: menuAccent, width: 2) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _set(() => _type = type),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 4,
            children: [
              CustomPaint(size: const Size(34, 24), painter: _ShapePainter(type)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: FittedBox(
                  child: Text(
                    type.label,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choices({required int lines}) => _ask['options'] == null
      ? const Text(
          'This input has a special list from Snap!, such as all sprites. It stays as it is.',
          style: TextStyle(fontSize: 13, color: menuFaint),
        )
      : TextField(
          key: _optionsKey,
          controller: _options,
          minLines: lines,
          maxLines: lines,
          keyboardType: TextInputType.multiline,
          decoration: const InputDecoration(
            labelText: 'Choices, one on each line',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
            isDense: true,
          ),
        );

  Widget _moreOptions() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 4,
    children: [
      if (_type!.isTyped) ...[
        Padding(padding: const EdgeInsets.only(top: 6), child: _choices(lines: 5)),
        if (_ask['options'] != null)
          _switch(
            'Only these choices',
            'Typing something else is not possible',
            _readOnly,
            (value) => _readOnly = value,
          ),
      ] else
        _switch(
          'Show a loop arrow',
          'For blocks that repeat what is inside',
          _loop,
          (value) => _loop = value,
        ),
    ],
  );

  Widget _switch(String title, String detail, bool value, void Function(bool) change) =>
      SwitchListTile(
        value: value,
        onChanged: (value) => _set(() => change(value)),
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        subtitle: Text(detail, style: const TextStyle(fontSize: 12, color: menuFaint)),
      );

  Widget _symbols() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _label('A picture instead of words'),
      GridView.count(
        crossAxisCount: 7,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final symbol in (_ask['symbols'] as List).cast<Map<String, dynamic>>())
            Semantics(
              button: true,
              label: (symbol['text'] as String).substring(1),
              selected: _name.text == symbol['text'],
              child: Material(
                color: _name.text == symbol['text']
                    ? const Color(0xFF4A4458)
                    : const Color(0xFF1D1B20),
                borderRadius: BorderRadius.circular(10),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _name.text = symbol['text'] as String,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SentPicture(symbol['picture'] as Map<String, dynamic>),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ],
  );
}

/// The shape that Snap! gives each type, on a 34 by 24 grid.
class _ShapePainter extends CustomPainter {
  const _ShapePainter(this.type);

  final _Type type;

  static const _ring = Color(0xFF969696), _hole = Color(0xFF5A5A5E), _brown = Color(0xFF8A5A12);

  @override
  void paint(Canvas canvas, Size size) {
    void rect(Rect rect, Color color, [double radius = 0]) => canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(radius)),
      Paint()..color = color,
    );
    void shape(List<Offset> points, Color color) =>
        canvas.drawPath(Path()..addPolygon(points, true), Paint()..color = color);
    void line(List<Offset> points, Color color, double width) => canvas.drawPath(
      Path()..addPolygon(points, false),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round,
    );
    void clock(Color color) {
      canvas.drawCircle(
        const Offset(17, 12),
        5,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
      line(const [Offset(17, 9), Offset(17, 12), Offset(19, 13)], color, 1.6);
    }

    const slot = Rect.fromLTWH(4, 4, 26, 16);
    const diamond = [
      Offset(9, 4), Offset(25, 4), Offset(32, 12), Offset(25, 20), Offset(9, 20), Offset(2, 12), //
    ];
    switch (type) {
      case _Type.any:
        rect(slot, Colors.white);
      case _Type.number:
        rect(const Rect.fromLTWH(3, 4, 28, 16), Colors.white, 8);
      case _Type.text:
        rect(const Rect.fromLTWH(4, 3, 26, 18), Colors.white);
        line(const [Offset(8, 9), Offset(26, 9)], const Color(0xFF8A8A90), 2);
        line(const [Offset(8, 15), Offset(19, 15)], const Color(0xFF8A8A90), 2);
      case _Type.boolean:
        shape(diamond, _brown);
        line(const [Offset(12, 12), Offset(15.5, 15.5), Offset(22, 8.5)], Colors.white, 2.4);
      case _Type.list:
        rect(const Rect.fromLTWH(9, 3, 16, 18), const Color(0xFFD94D11), 1);
        for (final y in const [8.0, 12.0, 16.0]) {
          line([Offset(12, y), Offset(22, y)], Colors.white, 2);
        }
      case _Type.color:
        rect(const Rect.fromLTWH(8, 3, 18, 18), Colors.white, 2);
        rect(const Rect.fromLTWH(9, 4, 16, 16), const Color(0xFF911A44), 1);
      case _Type.blocks:
        shape(const [
          Offset(3, 2), Offset(31, 2), Offset(31, 8), Offset(12, 8), //
          Offset(12, 16), Offset(31, 16), Offset(31, 22), Offset(3, 22),
        ], const Color(0xFFE6A822));
      case _Type.command:
        rect(const Rect.fromLTWH(1, 2, 32, 20), _ring, 6);
        shape(const [
          Offset(6, 7), Offset(11, 7), Offset(13, 9), Offset(18, 9), //
          Offset(20, 7), Offset(28, 7), Offset(28, 17), Offset(6, 17),
        ], _hole);
      case _Type.reporter:
        rect(const Rect.fromLTWH(1, 2, 32, 20), _ring, 6);
        rect(const Rect.fromLTWH(6, 6, 22, 12), _hole, 6);
      case _Type.predicate:
        rect(const Rect.fromLTWH(1, 2, 32, 20), _ring, 6);
        shape(const [
          Offset(11, 6),
          Offset(23, 6),
          Offset(28, 12),
          Offset(23, 18),
          Offset(11, 18),
          Offset(6, 12), //
        ], _hole);
      case _Type.anyLater:
        rect(slot, Colors.white);
        clock(const Color(0xFF6B6770));
      case _Type.booleanLater:
        shape(diamond, _brown);
        clock(Colors.white);
    }
  }

  @override
  bool shouldRepaint(_ShapePainter old) => old.type != type;
}
