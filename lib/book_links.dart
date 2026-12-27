import 'package:flutter/widgets.dart';

import 'platform/book_site.dart';

final bookLinks = BookLinks();

/// Links from the block pictures of the companion book, such as
/// https://mathegramming.web.app/try/decimals/add-3pt4-plus-2pt32-tiles
///
/// Android opens them in the app if it is installed (see AndroidManifest.xml),
/// else they open the web version. A link only names an example; it cannot carry
/// blocks of its own.
class BookLinks with WidgetsBindingObserver {
  /// The example to open next, or null.
  final waiting = ValueNotifier<String?>(null);

  /// Call this before runApp, so that links come here and not to the navigator.
  void begin() {
    final binding = WidgetsBinding.instance..addObserver(this);
    final opened = pageAddress ?? Uri.tryParse(binding.platformDispatcher.defaultRouteName);
    if (opened != null) waiting.value = exampleId(opened);
  }

  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) async {
    final id = exampleId(routeInformation.uri);
    if (id != null) waiting.value = id;
    return true;
  }

  void done(String id) {
    if (waiting.value == id) waiting.value = null;
  }

  /// On the web, takes the example out of the page's address, so that a reload
  /// does not open it again.
  void forgetAddress() => clearPageAddress();

  /// "chapter/picture", or null if [link] is no link to an example.
  static String? exampleId(Uri link) {
    final parts = [
      for (final part in link.pathSegments)
        if (part.isNotEmpty) part.toLowerCase(),
    ];
    if (parts.length != 3 || parts.first != 'try') return null;
    return '${parts[1]}/${parts[2].replaceFirst(RegExp('^code-'), '')}';
  }
}
