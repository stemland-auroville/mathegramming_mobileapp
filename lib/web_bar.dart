import 'package:flutter/material.dart';

/// The top bar of the web version in a large window: the app, the project and
/// what to do with it.
class WebBar extends StatelessWidget {
  const WebBar({
    super.key,
    required this.name,
    required this.saved,
    this.saveState = SaveState.idle,
    required this.fromBook,
    required this.onNew,
    required this.onOpen,
    required this.onDownload,
    required this.onSave,
  });

  final String name;
  final bool saved;
  final SaveState saveState;

  /// An example from the book, see book_examples.dart.
  final bool fromBook;
  final VoidCallback onNew, onOpen, onDownload, onSave;

  @override
  Widget build(BuildContext context) {
    const quiet = Color(0xFFA8A3AD);
    final button = OutlinedButton.styleFrom(
      foregroundColor: const Color(0xFFE6E0E9),
      side: const BorderSide(color: Color(0xFF49454F)),
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 18),
    );
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: const BoxDecoration(
        color: Color(0xFF141218),
        border: Border(bottom: BorderSide(color: Color(0xFF2B2930))),
      ),
      child: Row(
        spacing: 12,
        children: [
          // the app's logo with its name: Mathe in orange, gramming in green
          Image.asset(
            'assets/brand/mathegramming-horizontal.png',
            height: 34,
            semanticLabel: 'Mathegramming',
            filterQuality: FilterQuality.medium,
          ),
          Container(width: 1, height: 28, color: const Color(0xFF3B3840)),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                Text(
                  saved
                      ? 'Saved in this browser'
                      : fromBook
                      ? 'Not saved · Example from the book'
                      : 'Not saved',
                  style: const TextStyle(fontSize: 12, color: quiet),
                ),
              ],
            ),
          ),
          OutlinedButton(onPressed: onNew, style: button, child: const Text('New')),
          OutlinedButton(onPressed: onOpen, style: button, child: const Text('Open')),
          OutlinedButton(onPressed: onDownload, style: button, child: const Text('Download')),
          FilledButton(
            onPressed: onSave, // taps while saving are ignored by the screen
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 22),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 10,
              children: [
                if (saveState == SaveState.busy)
                  const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Color(0xFF381E72)),
                  ),
                if (saveState == SaveState.done) const Icon(Icons.check, size: 18),
                Text(switch (saveState) {
                  SaveState.busy => 'Saving…',
                  SaveState.done => 'Saved',
                  SaveState.idle => 'Save',
                }),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What the Save button shows.
enum SaveState { idle, busy, done }
