import 'package:flutter/widgets.dart';

/// Counts the dialogs and menus open above the editor. On the web, the page
/// with Snap! must not take their clicks, see SnapPage.setInteractive.
class CoveringRoutes extends NavigatorObserver {
  final open = ValueNotifier<int>(0);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) open.value++;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _closed();

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _closed();

  void _closed() {
    if (open.value > 0) open.value--;
  }
}

final coveringRoutes = CoveringRoutes();
