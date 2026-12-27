import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'version.dart';

/// Addresses the About screen opens in the browser.
class AboutLinks {
  static final privacy = Uri.parse('https://mathegramming.web.app/privacy/');
  static final terms = Uri.parse('https://mathegramming.web.app/terms/');
  static final book = Uri.parse('https://stemland-auroville.github.io/mathegramming/');
  static final source = Uri.parse('https://github.com/aiat-college/snap-mobile-app');
}

const _text = Color(0xFFE6E0E9), _quiet = Color(0xFFCAC4D0), _faint = Color(0xFFA8A3AD);
const _panel = Color(0xFF2B2930), _accent = Color(0xFFD0BCFF);

/// Snap!'s licence, for Flutter's list of licences too. Call once at start.
void registerSnapLicence() {
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Snap!'], await rootBundle.loadString('assets/snap/LICENSE'));
  });
}

Future<void> _open(Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

/// What the app is, its policies, licences and version.
class AboutView extends StatefulWidget {
  const AboutView({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  State<AboutView> createState() => AboutViewState();
}

class AboutViewState extends State<AboutView> {
  bool _licences = false;

  /// Back closes the Licences page first. False if nothing was open.
  bool back() {
    if (!_licences) return false;
    setState(() => _licences = false);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: const Color(0xFF1B1B1F),
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 14, 18 + MediaQuery.viewPaddingOf(context).right, 12),
        child: _licences ? _licencesPage() : _aboutPage(),
      ),
    );
  }

  Widget _header(String title, {VoidCallback? onBack}) => Row(
    spacing: 8,
    children: [
      if (onBack != null)
        IconButton(onPressed: onBack, tooltip: 'Back', icon: const Icon(Icons.arrow_back)),
      Expanded(
        child: Text(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
      ),
      IconButton.filled(
        onPressed: widget.onClose,
        tooltip: 'Close',
        style: IconButton.styleFrom(backgroundColor: _panel, foregroundColor: _text),
        icon: const Icon(Icons.close),
      ),
    ],
  );

  Widget _aboutPage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header('About'),
        const SizedBox(height: 10),
        Expanded(
          child: SingleChildScrollView(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 18,
              children: [
                Expanded(
                  flex: 11,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Image.asset(
                        'assets/brand/mathegramming-horizontal.png',
                        width: 270,
                        semanticLabel: 'Mathegramming',
                      ),
                      const Text(
                        'Learn maths and programming by snapping blocks together. Built on '
                        'Snap!, and based on the exercises in the Mathegramming book.',
                        style: TextStyle(fontSize: 14, height: 1.5, color: _quiet),
                      ),
                      _bookCard(),
                    ],
                  ),
                ),
                Expanded(
                  flex: 10,
                  child: _section([
                    _line('Privacy Policy', Icons.north_east, () => _open(AboutLinks.privacy)),
                    _line('Terms & Conditions', Icons.north_east, () => _open(AboutLinks.terms)),
                    _line('Licences', Icons.chevron_right, () => setState(() => _licences = true)),
                    _line('Version', null, null, value: '$appVersion ($appBuild)'),
                  ]),
                ),
              ],
            ),
          ),
        ),
        const Center(
          child: Text.rich(
            TextSpan(
              text: 'Made with ',
              children: [
                TextSpan(
                  text: '♥',
                  style: TextStyle(color: Color(0xFFFF5C7A)),
                ),
                TextSpan(text: ' in STEMLand, Auroville'),
              ],
            ),
            style: TextStyle(fontSize: 13, color: _faint),
          ),
        ),
      ],
    );
  }

  Widget _bookCard() => Material(
    color: _panel,
    borderRadius: BorderRadius.circular(14),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => _open(AboutLinks.book),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          spacing: 12,
          children: [
            Container(
              width: 34,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                gradient: const LinearGradient(colors: [Color(0xFFF78F00), Color(0xFF8BC118)]),
              ),
              child: const Text(
                '1',
                style: TextStyle(fontWeight: FontWeight.w800, color: Colors.white),
              ),
            ),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'The book: Mathegramming, Book 1',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    'The Book of Numbers, with exercises to do in this app',
                    style: TextStyle(fontSize: 12, height: 1.35, color: _quiet),
                  ),
                ],
              ),
            ),
            const Icon(Icons.north_east, size: 18, color: Color(0xFF938F99)),
          ],
        ),
      ),
    ),
  );

  Widget _section(List<Widget> lines) => Material(
    color: _panel,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.all(6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: lines,
      ),
    ),
  );

  Widget _line(String label, IconData? icon, VoidCallback? onTap, {String? value}) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: SizedBox(
      height: 48,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Expanded(child: Text(label, style: const TextStyle(fontSize: 15))),
            if (value != null) Text(value, style: const TextStyle(fontSize: 14, color: _quiet)),
            if (icon != null) Icon(icon, size: 18, color: const Color(0xFF938F99)),
          ],
        ),
      ),
    ),
  );

  Widget _licencesPage() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header('Licences', onBack: () => setState(() => _licences = false)),
        const SizedBox(height: 8),
        Expanded(
          child: SingleChildScrollView(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 16,
              children: [
                Expanded(
                  flex: 12,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                    decoration: BoxDecoration(
                      color: _panel,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        const Text(
                          'Snap! 12.4.5, Build Your Own Blocks',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                        ),
                        const Text(
                          'Copyright © 2008–2026 Jens Mönig and Brian Harvey, with contributions '
                          'from Bernat Romagosa and many others. University of California, '
                          'Berkeley.',
                          style: TextStyle(fontSize: 13, height: 1.5, color: _quiet),
                        ),
                        const Text(
                          'Snap! is free software under the GNU Affero General Public License, '
                          'version 3. Mathegramming includes Snap! with changes made by STEMLand. '
                          'Get the source code of Mathegramming at:',
                          style: TextStyle(fontSize: 13, height: 1.5, color: _quiet),
                        ),
                        _link('github.com/aiat-college/snap-mobile-app', AboutLinks.source),
                        _link('Read the full licence ›', null, onTap: _showSnapLicence),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  flex: 10,
                  child: _section([
                    _twoLines(
                      'Parts inside Snap!',
                      'FileSaver.js, js-sha512, ypr and number libraries, under MIT and BSD '
                          'licences',
                    ),
                    _twoLines(
                      'Flutter and other packages',
                      'The app\'s own building blocks, each with its licence ›',
                      onTap: () => showLicensePage(
                        context: context,
                        applicationName: 'Mathegramming',
                        applicationLegalese: 'A project of STEMLand, Auroville',
                      ),
                    ),
                  ]),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _link(String text, Uri? uri, {VoidCallback? onTap}) => InkWell(
    onTap: onTap ?? () => _open(uri!),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(text, style: const TextStyle(fontSize: 14, color: _accent)),
    ),
  );

  Widget _twoLines(String title, String detail, {VoidCallback? onTap}) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 3,
        children: [
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          Text(detail, style: const TextStyle(fontSize: 12, height: 1.45, color: _quiet)),
        ],
      ),
    ),
  );

  Future<void> _showSnapLicence() async {
    final text = await rootBundle.loadString('assets/snap/LICENSE');
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('GNU Affero General Public License'),
        content: SizedBox(
          width: 640,
          child: SingleChildScrollView(
            child: Text(text, style: const TextStyle(fontSize: 12, height: 1.4)),
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
      ),
    );
  }
}
