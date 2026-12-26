import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'native_menu.dart';
import 'store.dart';

class ProjectsView extends StatelessWidget {
  const ProjectsView({
    super.key,
    required this.store,
    required this.openId,
    required this.onOpen,
    required this.onDelete,
    required this.onImport,
    required this.onClose,
    required this.onSaveCopy,
    required this.onRename,
    this.onNew,
    this.inBrowser = false,
  });

  final Store store;
  final String? openId;
  final void Function(SavedProject) onOpen, onDelete, onSaveCopy, onRename;
  final VoidCallback onImport, onClose;
  final VoidCallback? onNew;

  /// Projects are in this browser only, so say so.
  final bool inBrowser;

  @override
  Widget build(BuildContext context) {
    final projects = store.projects;
    return ColoredBox(
      color: const Color(0xFF1B1B1F),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16 + MediaQuery.viewPaddingOf(context).right, 0),
        child: Column(
          children: [
            Row(
              spacing: 8,
              children: [
                const Expanded(
                  child: Text(
                    'My Projects',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  ),
                ),
                OutlinedButton(
                  onPressed: onImport,
                  style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFE6E0E9)),
                  child: Text(inBrowser ? 'Open from computer' : 'Import project'),
                ),
                if (onNew case final onNew?)
                  FilledButton(onPressed: onNew, child: const Text('New project')),
                IconButton.filled(
                  onPressed: onClose,
                  tooltip: 'Back to working screen',
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFF2B2930),
                    foregroundColor: const Color(0xFFE6E0E9),
                  ),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            if (inBrowser) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF2B2930),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  spacing: 12,
                  children: [
                    Icon(Icons.info_outline, size: 20, color: Color(0xFFD0BCFF)),
                    Expanded(
                      child: Text(
                        'Projects are saved in this browser only. Use Save a copy in a '
                        'project\'s menu to keep a copy, or to open it on another computer or in the app.',
                        style: TextStyle(fontSize: 14, color: Color(0xFFCAC4D0), height: 1.4),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            Expanded(
              child: projects.isEmpty
                  ? const Center(
                      child: Text(
                        'Projects you save will show up here.',
                        style: TextStyle(color: Color(0xFFCAC4D0)),
                      ),
                    )
                  : GridView.builder(
                      padding: const EdgeInsets.only(bottom: 16),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 280,
                        mainAxisExtent: 184,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      itemCount: projects.length,
                      itemBuilder: (context, index) => _card(projects[index]),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _menu(BuildContext button, SavedProject project) async {
    final box = button.findRenderObject() as RenderBox;
    final choice =
        await showItemMenu(button, box.localToGlobal(box.size.center(Offset.zero)), project.name, [
          ('open', 'Open', Icons.open_in_new),
          ('copy', 'Save a copy…', Icons.save_alt),
          ('rename', 'Rename', Icons.edit_outlined),
          ('delete', 'Delete', Icons.delete_outline),
        ]);
    switch (choice) {
      case 'open':
        onOpen(project);
      case 'copy':
        onSaveCopy(project);
      case 'rename':
        onRename(project);
      case 'delete':
        onDelete(project);
    }
  }

  Widget _card(SavedProject project) {
    final open = project.id == openId;
    final edited = 'Edited ${dayLabel(project.edited, DateTime.now())}';
    return Material(
      color: const Color(0xFF2B2930),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: open ? const BorderSide(color: Color(0xFFD0BCFF), width: 2) : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onOpen(project),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 120,
              child: _Thumbnail(store: store, project: project),
            ),
            Expanded(
              child: Row(
                children: [
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          project.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          open ? 'Open now' : edited,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12, color: Color(0xFFCAC4D0)),
                        ),
                      ],
                    ),
                  ),
                  Builder(
                    builder: (button) => IconButton(
                      onPressed: () => _menu(button, project),
                      tooltip: 'More for ${project.name}',
                      icon: const Icon(Icons.more_vert, size: 20, color: Color(0xFFCAC4D0)),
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

class _Thumbnail extends StatefulWidget {
  _Thumbnail({required this.store, required this.project})
    : super(key: ValueKey('${project.id} ${project.edited}'));

  final Store store;
  final SavedProject project;

  @override
  State<_Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends State<_Thumbnail> {
  late final Future<Uint8List?> _bytes = widget.store.thumbnail(widget.project.id);

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.white,
      child: FutureBuilder(
        future: _bytes,
        builder: (context, snapshot) => snapshot.hasData
            ? Image.memory(
                snapshot.data!,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const SizedBox(),
              )
            : const SizedBox(),
      ),
    );
  }
}

/// "today", "yesterday" or "12 Dec", with the year once it is another one.
String dayLabel(DateTime date, DateTime now) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final days = DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(date.year, date.month, date.day)).inDays;
  if (days == 0) return 'today';
  if (days == 1) return 'yesterday';
  final label = '${date.day} ${months[date.month - 1]}';
  return date.year == now.year ? label : '$label ${date.year}';
}
