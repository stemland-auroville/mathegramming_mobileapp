import 'package:flutter/material.dart';

class MoreMenu extends StatelessWidget {
  const MoreMenu({
    super.key,
    required this.onImportLibrary,
    required this.onImportProject,
    required this.onProjects,
    required this.onExamples,
    required this.onView,
  });

  final VoidCallback onImportLibrary, onImportProject, onProjects, onExamples, onView;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF181C24),
      elevation: 12,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 272,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _entry(
                Icons.library_add_outlined,
                'Import library',
                'Add blocks from a .xml file',
                onImportLibrary,
                color: const Color(0xFFFF8FA3),
              ),
              _entry(
                Icons.drive_folder_upload_outlined,
                'Import project',
                'Open a Snap! project file',
                onImportProject,
              ),
              const Divider(height: 9, indent: 16, endIndent: 16, color: Color(0xFF2A303C)),
              _entry(Icons.lightbulb_outline, 'Examples', 'Ready-made library projects', onExamples, color: const Color(0xFFFFD166)),
              _entry(Icons.zoom_in_outlined, 'View', 'Block size, tidy up', onView),
              _entry(Icons.grid_view_outlined, 'My Projects', 'Saved on this device', onProjects),
            ],
          ),
        ),
      ),
    );
  }

  Widget _entry(
    IconData icon,
    String title,
    String detail,
    VoidCallback onTap, {
    Color color = const Color(0xFFE8EBF2),
  }) {
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            spacing: 14,
            children: [
              Icon(icon, size: 22, color: color),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                    Text(detail, style: const TextStyle(fontSize: 12, color: Color(0xFF9AA4B5))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
