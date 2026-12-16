import 'package:flutter/material.dart';

import 'examples.dart';
import 'main.dart';

/// Searchable examples browser: group chips on top, card tiles below.
class ExamplesDialog extends StatefulWidget {
  const ExamplesDialog({super.key});

  @override
  State<ExamplesDialog> createState() => _ExamplesDialogState();
}

class _ExamplesDialogState extends State<ExamplesDialog> {
  String _group = 'All';
  String _query = '';

  static const _levels = {'Basic': Color(0xFF34D399), 'Advanced': Color(0xFFFF8FA3)};

  String _name(LibraryExample e) =>
      e.blocks == null ? '${e.number}. ${e.title}' : e.title;

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final groups = exampleGroups.entries
        .where((g) => _group == 'All' || g.key == _group)
        .map((g) => MapEntry(g.key, g.value.where((e) => q.isEmpty || e.title.toLowerCase().contains(q)).toList()))
        .where((g) => g.value.isNotEmpty)
        .toList();
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: SizedBox(
        width: 560,
        height: size.height - 24,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 8, 8),
              child: Row(children: [
                const Icon(Icons.auto_stories_rounded, color: Palette.accentSoft),
                const SizedBox(width: 10),
                Expanded(child: Text('Examples', style: Theme.of(context).textTheme.titleLarge)),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  isDense: true,
                  hintText: 'Search examples',
                  prefixIcon: Icon(Icons.search_rounded, size: 20),
                ),
              ),
            ),
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                children: [
                  for (final name in ['All', ...exampleGroups.keys])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(name),
                        selected: _group == name,
                        onSelected: (_) => setState(() => _group = name),
                      ),
                    ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: groups.isEmpty
                  ? const Center(child: Text('No examples match', style: TextStyle(color: Palette.muted)))
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      children: [
                        for (final g in groups) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                            child: Row(children: [
                              Text(g.key.toUpperCase(),
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.2, color: Palette.muted)),
                              const SizedBox(width: 8),
                              Text('${g.value.length}', style: const TextStyle(fontSize: 11, color: Palette.muted)),
                              if (_levels[g.key] != null) ...[
                                const SizedBox(width: 8),
                                Container(
                                  width: 8, height: 8,
                                  decoration: BoxDecoration(color: _levels[g.key], shape: BoxShape.circle),
                                ),
                              ],
                            ]),
                          ),
                          for (final e in g.value)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Material(
                                color: Palette.raised,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: const BorderSide(color: Palette.outline),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  onTap: () => Navigator.pop(context, e),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                    child: Row(children: [
                                      Expanded(child: Text(_name(e), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
                                      const Icon(Icons.chevron_right_rounded, color: Palette.muted),
                                    ]),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
