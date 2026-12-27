import 'package:web/web.dart' as web;

/// The address of this web page, or null in the app.
Uri? get pageAddress => Uri.parse(web.window.location.href);

void clearPageAddress() {
  if (web.window.location.pathname == '/') return;
  web.window.history.replaceState(web.window.history.state, '', '/${web.window.location.hash}');
}

/// Reads a text file from the website. Null on the web, which is up to date
/// already.
Future<String?> fetchLatest(Uri address) async => null;
