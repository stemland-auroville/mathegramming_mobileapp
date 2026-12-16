import 'dart:async';

import 'built_in_libraries.dart';
import 'snap_page.dart';
import 'store.dart';

/// Everything the editor needs, loading side by side.
///
/// This begins before the first frame, so Snap! starts in the web view while
/// Flutter is still setting up the screen around it.
class Startup {
  Startup.begin() : page = SnapPage()..load(), data = (Store.open(), loadBuiltInLibraries()).wait {
    // whoever awaits it reports the error: see EditorScreen
    data.ignore();
  }

  final SnapPage page;
  final Future<(Store, List<Library>)> data;
}
