import 'package:flutter/services.dart';

typedef Library = Map<String, String>;

/// The block libraries in assets/libraries. Each file name is the library name.
Future<List<Library>> loadBuiltInLibraries() async {
  final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
  return [
    for (final path in manifest.listAssets())
      if (path.startsWith('assets/libraries/') && path.toLowerCase().endsWith('.xml'))
        {
          'name': path.split('/').last.replaceFirst(RegExp(r'\.xml$', caseSensitive: false), ''),
          'xml': await rootBundle.loadString(path, cache: false),
          'builtIn': 'yes', // for analytics: its block names may be sent, see editor.js
        },
  ];
}
