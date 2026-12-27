import 'package:flutter/material.dart';

import 'native_dialogs.dart';

enum SaveChoice { save, discard }

Future<void> showMessage(BuildContext context, String title, String text) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text(title),
    content: Text(text),
    scrollable: true,
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
  ),
);

Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
  String cancel = 'Cancel',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        scrollable: true,
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(cancel)),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(action)),
        ],
      ),
    ) ??
    false;

/// Null means: stay in this project.
Future<SaveChoice?> askToSave(BuildContext context, String name, {bool forExample = false}) =>
    showDialog<SaveChoice>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(forExample ? 'Save "$name" first?' : 'Save changes to "$name"?'),
        content: Text(
          '${forExample ? 'The example from the book opens in its place. ' : ''}'
          'If you don\'t save, your changes are lost.',
        ),
        scrollable: true,
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, SaveChoice.discard),
            child: const Text('Don\'t save'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, SaveChoice.save),
            child: Text(forExample ? 'Save and open' : 'Save'),
          ),
        ],
      ),
    );

Future<String?> pickOne(
  BuildContext context, {
  required String title,
  required List<String> options,
}) => showDialog<String>(
  context: context,
  builder: (context) => SimpleDialog(
    title: Text(title),
    children: [
      for (final option in options)
        SimpleDialogOption(onPressed: () => Navigator.pop(context, option), child: Text(option)),
    ],
  ),
);

Future<String?> askForText(
  BuildContext context, {
  required String title,
  required String label,
  required String action,
  String initial = '',
}) => showDialog<String>(
  context: context,
  builder: (context) => _TextDialog(title: title, label: label, action: action, initial: initial),
);

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.label,
    required this.action,
    required this.initial,
  });

  final String title, label, action, initial;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _text.text.trim();
    if (text.isNotEmpty) Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    // The keyboard leaves little height in landscape, so keep this short
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 8),
      titlePadding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      contentPadding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
      actionsPadding: const EdgeInsets.fromLTRB(24, 4, 16, 8),
      title: Text(widget.title, style: const TextStyle(fontSize: 18)),
      scrollable: true,
      content: SizedBox(
        width: 360,
        child: TextField(
          controller: _text,
          autofocus: true,
          maxLength: 60,
          decoration: InputDecoration(labelText: widget.label, counterText: ''),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: Text(widget.action)),
      ],
    );
  }
}

/// Null if the user closed it.
Future<({String name, bool forAll})?> askForVariable(BuildContext context) =>
    showDialog(context: context, builder: (context) => const _VariableDialog());

class _VariableDialog extends StatefulWidget {
  const _VariableDialog();

  @override
  State<_VariableDialog> createState() => _VariableDialogState();
}

class _VariableDialogState extends State<_VariableDialog> {
  final _name = TextEditingController();
  bool _forAll = true;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isNotEmpty) Navigator.pop(context, (name: name, forAll: _forAll));
  }

  @override
  Widget build(BuildContext context) {
    return CompactDialog(
      title: 'Make a variable',
      width: 560,
      beside: Segments(
        options: const {true: 'For all sprites', false: 'Only for this one'},
        value: _forAll,
        onChanged: (value) => setState(() => _forAll = value),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _submit, child: const Text('Make')),
      ],
      children: [
        TextField(
          controller: _name,
          autofocus: true,
          maxLength: 60,
          decoration: const InputDecoration(
            labelText: 'Variable name',
            counterText: '',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
        ),
      ],
    );
  }
}
