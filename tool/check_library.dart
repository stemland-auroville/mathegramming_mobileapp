// Checks a new version of the block library against the examples of the book.
// Run it before a new library goes into the app or on the website:
//
//     dart run tool/check_library.dart
//
// It compares the library in assets/libraries with the one in the last commit:
// which blocks are new, gone or have other inputs. Then it opens and runs every
// example of the book with both, in Chrome, and lists the ones that break or draw
// something else. The pictures are in build/library_check/index.html.
//
// To compare two other files:
//
//     dart run tool/check_library.dart <new library.xml> <old library.xml>
//
// It needs Chrome. If it is not in the usual place, set CHROME_EXECUTABLE.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

const examplesFile = 'assets/book/examples.json';
const libraryFolder = 'assets/libraries';
const report = 'build/library_check/index.html';

Future<void> main(List<String> arguments) async {
  try {
    await checkLibrary(arguments);
  } on Problem catch (problem) {
    stderr.writeln(problem.message);
    exitCode = 64;
  }
}

Future<void> checkLibrary(List<String> arguments) async {
  if (!File(examplesFile).existsSync()) {
    fail('Run this in the folder of the app: $examplesFile is not here.');
  }
  if (arguments.length > 2 || arguments.any((each) => each.startsWith('-'))) {
    fail('Usage: dart run tool/check_library.dart [<new library.xml> [<old library.xml>]]');
  }
  final current = arguments.isNotEmpty ? libraryAt(arguments[0]) : libraryInFolder();
  final previous = arguments.length == 2 ? libraryAt(arguments[1]) : await libraryInGit();
  stdout.writeln('New library: ${current.name}\nOld library: ${previous.name}');
  if (current.xml == previous.xml) {
    stdout.writeln('They are the same file, so only errors can show up, no differences.');
  }

  final all = jsonDecode(File(examplesFile).readAsStringSync()) as Map<String, dynamic>;
  final examples = <String, Example>{}; // by script: some have two names in the book
  for (final MapEntry(key: id, :value) in all.entries) {
    examples.putIfAbsent(value['xml'] as String, () => Example(id, value['xml'] as String));
  }

  final chrome = await Chrome.start();
  final server = await serveEditor();
  try {
    await check(chrome, server.port, current, previous, examples.values.toList());
  } finally {
    await chrome.close();
    await server.close(force: true);
  }
}

Future<void> check(
  Chrome chrome,
  int port,
  Library current,
  Library previous,
  List<Example> examples,
) async {
  // two pages for each library: more would slow each other down
  final pages = await Future.wait([
    for (final library in [current, current, previous, previous])
      EditorPage.open(chrome, port, library),
  ]);
  final changes = LibraryChanges(await pages[0].blocks(), await pages[2].blocks());
  changes.print();

  stdout.writeln('\nRunning ${examples.length} examples with both libraries, a few minutes...');
  Future<void> runAll(List<EditorPage> pages, void Function(Example, Result) keep) async {
    final waiting = [...examples];
    await Future.wait([
      for (final page in pages)
        () async {
          while (waiting.isNotEmpty) {
            final example = waiting.removeAt(0);
            keep(example, await page.run(example));
          }
        }(),
    ]);
  }

  await Future.wait([
    runAll(pages.sublist(0, 2), (example, result) => example.now = result),
    runAll(pages.sublist(2), (example, result) => example.before = result),
  ]);
  for (final example in examples) {
    await example.judge(changes, pages[0]);
  }

  final broken = examples.where((each) => each.problems.isNotEmpty).toList();
  final different = examples
      .where((each) => each.problems.isEmpty && each.notes.isNotEmpty)
      .toList();
  final fine = examples.length - broken.length - different.length;
  printList('\nBROKEN', broken, (example) => example.problems);
  printList('\nPlease look at', different, (example) => example.notes);
  File(report)
    ..createSync(recursive: true)
    ..writeAsStringSync(reportPage(current, previous, broken, different, examples));
  stdout.writeln(
    '\n${broken.length} broken, ${different.length} to look at, $fine the same as before.\n'
    'Pictures: $report',
  );
  if (broken.isNotEmpty) exitCode = 1;
}

void printList(String title, List<Example> examples, List<String> Function(Example) lines) {
  if (examples.isEmpty) return;
  stdout.writeln('$title (${examples.length})');
  for (final example in examples) {
    stdout.writeln('  ${example.id}');
    for (final line in lines(example)) {
      stdout.writeln('      $line');
    }
  }
}

/// Something the person who runs this has to change first.
class Problem implements Exception {
  const Problem(this.message);

  final String message;
}

Never fail(String message) => throw Problem(message);

// Libraries

class Library {
  const Library(this.name, this.xml);

  final String name, xml;
}

Library libraryAt(String path) {
  final file = File(path);
  if (!file.existsSync()) fail('$path does not exist.');
  return Library(path, file.readAsStringSync());
}

/// The app adds every library in the folder to new projects, so there must be
/// only one version.
Library libraryInFolder() {
  final files = [
    for (final file in Directory(libraryFolder).listSync().whereType<File>())
      if (file.path.toLowerCase().endsWith('.xml')) file.path,
  ];
  if (files.length != 1) {
    fail(
      '$libraryFolder must have one .xml file, the new library. It has ${files.length}'
      '${files.isEmpty ? '.' : ':\n${files.join('\n')}\nRemove the old one: the app would load both.'}',
    );
  }
  return libraryAt(files.single);
}

Future<Library> libraryInGit() async {
  Future<String> git(List<String> arguments) async {
    final result = await Process.run('git', arguments, stdoutEncoding: utf8);
    if (result.exitCode != 0) fail('git ${arguments.join(' ')}: ${result.stderr}');
    return result.stdout as String;
  }

  // -z: names as they are, without quotes. ./ : the app may be in a subfolder
  final names = (await git([
    'ls-tree',
    '-z',
    '--name-only',
    'HEAD',
    '$libraryFolder/',
  ])).split('\x00').where((name) => name.toLowerCase().endsWith('.xml')).toList();
  if (names.length != 1) {
    fail(
      'The last commit has ${names.length} libraries. '
      'Give both files: dart run tool/check_library.dart <new library.xml> <old library.xml>',
    );
  }
  return Library(
    '${names.single} in the last commit',
    await git(['show', 'HEAD:./${names.single}']),
  );
}

/// A block of a library, as the editor sees it.
class Block {
  Block(Map<String, dynamic> data)
    : spec = data['spec'] as String,
      type = data['type'] as String,
      inputs = (data['inputs'] as List).cast<String>(),
      choices = [for (final each in data['choices'] as List) (each as List).cast<String>()],
      text = data['text'] as String?;

  /// Its words and the types of its inputs, such as "show dienes %s step %s".
  /// Scripts find a block by this.
  final String spec;
  final String type;

  /// The names of its inputs, and what their menus offer.
  final List<String> inputs;
  final List<List<String>> choices;
  final String? text;
}

class LibraryChanges {
  LibraryChanges(this.now, this.before);

  final Map<String, Block> now, before;

  late final gone = [
    for (final spec in before.keys)
      if (!now.containsKey(spec)) spec,
  ];
  late final added = [
    for (final spec in now.keys)
      if (!before.containsKey(spec)) spec,
  ];

  /// Same words and types, but not the same block: scripts still find it, so
  /// nothing warns about values that end up in the wrong input.
  late final Map<String, String> changed = {
    for (final MapEntry(key: spec, value: block) in now.entries)
      if (before[spec] case final old?)
        if (old.type != block.type)
          spec: 'was a ${old.type}, is now a ${block.type}'
        else if (old.inputs.join('\n') != block.inputs.join('\n'))
          spec: 'inputs were ${old.inputs.join(', ')}, are now ${block.inputs.join(', ')}',
  };

  /// The new block that shares the most words with one that is gone.
  String? likelyNewName(String spec) {
    Set<String> words(String spec) => spec.toLowerCase().split(' ').toSet();
    double likeness(String other) {
      final a = words(spec), b = words(other);
      return a.intersection(b).length / a.union(b).length;
    }

    final best = added.fold<String?>(
      null,
      (best, each) => best == null || likeness(each) > likeness(best) ? each : best,
    );
    return best != null && likeness(best) >= 0.4 ? best : null;
  }

  void print() {
    final inside = now.keys.where((spec) {
      final old = before[spec];
      return old != null && !changed.containsKey(spec) && old.text != now[spec]!.text;
    });
    stdout.writeln(
      '\nBlocks: ${now.length}, before ${before.length}. ${added.length} new, ${gone.length} gone, '
      '${changed.length} with other inputs or another type, ${inside.length} changed inside.',
    );
    for (final spec in gone) {
      final name = likelyNewName(spec);
      stdout.writeln('  gone:    $spec${name == null ? '' : '\n    maybe: $name'}');
    }
    for (final MapEntry(key: spec, value: what) in changed.entries) {
      stdout.writeln('  changed: $spec\n           $what');
    }
  }
}

// Examples

class Example {
  Example(this.id, this.xml);

  final String id, xml;
  late Result now, before;

  /// What is wrong with it, and what a person should look at.
  final problems = <String>[], notes = <String>[];

  Future<void> judge(LibraryChanges changes, EditorPage page) async {
    for (final use in now.uses) {
      final spec = use.spec, block = changes.now[spec], old = changes.before[spec];
      if (block == null) {
        final name = changes.likelyNewName(spec);
        problems.add(
          'block is not in the library: $spec${name == null ? '' : ', maybe now: $name'}',
        );
        continue;
      }
      if (changes.changed[spec] case final what?) notes.add('check its values, $spec: $what');
      if (old == null) continue;
      for (var i = 0; i < use.values.length && i < block.choices.length; i++) {
        final value = use.values[i];
        if (i < old.choices.length &&
            old.choices[i].contains(value) &&
            !block.choices[i].contains(value)) {
          problems.add('$spec: the menu of "${block.inputs[i]}" no longer has "$value"');
        }
      }
    }
    if (problems.isEmpty && now.hasUndefined) problems.add('has a block that is "Undefined!"');
    for (final error in now.errors) {
      (before.errors.contains(error) ? notes : problems).add('error while running: $error');
    }
    if (problems.isNotEmpty) return;
    if (before.hasUndefined) {
      notes.add('made for the new library, so there is no picture to compare with');
      return;
    }
    final difference = await page.difference(before.picture, now.picture);
    if (difference < 0.0005) return;
    final percent = (difference * 100).toStringAsFixed(1);
    notes.add(
      now.isRunning || before.isRunning
          ? 'was still running after ${EditorPage.patience.inSeconds} seconds, so its pictures can differ ($percent%)'
          : 'draws something else ($percent% of the picture)',
    );
  }
}

typedef Use = ({String spec, List<String> values});

class Result {
  Result(Map<String, dynamic> data)
    : hasUndefined = data['undefined'] as bool,
      isRunning = data['running'] as bool,
      errors = (data['errors'] as List).cast<String>(),
      picture = data['picture'] as String,
      uses = [
        for (final use in data['uses'] as List)
          (spec: use['spec'] as String, values: (use['values'] as List).cast<String>()),
      ];

  final bool hasUndefined;

  /// Not finished after [EditorPage.patience].
  final bool isRunning;
  final List<String> errors;
  final String picture;

  /// The library blocks in its scripts.
  final List<Use> uses;
}

String reportPage(
  Library current,
  Library previous,
  List<Example> broken,
  List<Example> different,
  List<Example> all,
) {
  const escape = HtmlEscape();
  String picture(Result result) => '<img src="${result.picture}" loading="lazy" alt="">';
  String pair(Example example) =>
      '<section><h3>${escape.convert(example.id)}</h3>'
      '${[...example.problems, ...example.notes].map((line) => '<p>${escape.convert(line)}</p>').join()}'
      '<div><figure>${picture(example.before)}<figcaption>before</figcaption></figure>'
      '<figure>${picture(example.now)}<figcaption>now</figcaption></figure></div></section>';
  final rest = all.where((each) => !broken.contains(each) && !different.contains(each));
  return '''
<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><title>Library check</title><style>
body { font: 15px system-ui, sans-serif; margin: 24px; color: #222; }
div { display: flex; flex-wrap: wrap; gap: 12px; }
figure { margin: 0; } figcaption { font-size: 12px; max-width: 240px; overflow-wrap: anywhere; }
img { width: 480px; max-width: 100%; border: 1px solid #bbb; } .small img { width: 240px; }
</style></head><body>
<h1>Library check</h1>
<p>Now: ${escape.convert(current.name)}<br>Before: ${escape.convert(previous.name)}</p>
<h2>Broken (${broken.length})</h2>${broken.map(pair).join('\n')}
<h2>Please look at (${different.length})</h2>${different.map(pair).join('\n')}
<h2>The same as before (${rest.length})</h2><div class="small">
${rest.map((each) => '<figure>${picture(each.now)}<figcaption>${escape.convert(each.id)}</figcaption></figure>').join('\n')}
</div></body></html>
''';
}

// The editor in Chrome

Future<HttpServer> serveEditor() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  const types = {'html': 'text/html', 'js': 'text/javascript', 'css': 'text/css'};
  server.listen((request) async {
    final response = request.response;
    final file = File('assets/snap${request.uri.path}');
    try {
      if (request.uri.pathSegments.contains('..') || !file.existsSync()) {
        response.statusCode = HttpStatus.notFound;
      } else {
        final type = types[file.path.split('.').last];
        if (type != null) response.headers.set('content-type', '$type; charset=utf-8');
        await response.addStream(file.openRead());
      }
      await response.close();
    } on IOException {
      // the page was closed meanwhile
    }
  });
  return server;
}

class EditorPage {
  EditorPage._(this._chrome, this._session, this._library);

  /// How long an example may run. Some never end, as they wait for an answer.
  static const patience = Duration(seconds: 8);

  final Chrome _chrome;
  final String _session;
  final Library _library;

  static Future<EditorPage> open(Chrome chrome, int port, Library library) async {
    final session = await chrome.newPage();
    final page = EditorPage._(chrome, session, library);
    await chrome.send('Page.addScriptToEvaluateOnNewDocument', {'source': _helpers}, session);
    await chrome.send('Page.navigate', {'url': 'http://127.0.0.1:$port/editor.html'}, session);
    for (var i = 0; ; i++) {
      if (await page._ask('!!window.check && check.isReady') == true) break;
      if (i > 300) throw StateError('The editor did not start.');
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
    final failed = await page._ask('check.start(${jsonEncode(library.xml)})') as List;
    if (failed.isNotEmpty) fail('${library.name} could not be loaded: it is not a Snap! library.');
    return page;
  }

  Future<Object?> _ask(String expression) async {
    final answer = await _chrome.send('Runtime.evaluate', {
      'expression': expression,
      'awaitPromise': true,
      'returnByValue': true,
    }, _session);
    if (answer['exceptionDetails'] case final Map<String, dynamic> details) {
      throw StateError(
        '${_library.name}: ${details['exception']?['description'] ?? details['text']}',
      );
    }
    return (answer['result'] as Map<String, dynamic>)['value'];
  }

  Future<Map<String, Block>> blocks() async => {
    for (final data in await _ask('check.blocks()') as List)
      data['spec'] as String: Block(data as Map<String, dynamic>),
  };

  Future<Result> run(Example example) async => Result(
    await _ask('check.run(${jsonEncode(example.xml)}, ${patience.inMilliseconds})')
        as Map<String, dynamic>,
  );

  /// The part of the picture that is not the same, from 0 to 1.
  Future<double> difference(String one, String other) async => one == other
      ? 0
      : (await _ask('check.difference(${jsonEncode(one)}, ${jsonEncode(other)})') as num)
            .toDouble();

  /// Uses the same calls as the app, see "api" in assets/snap/editor.js.
  static const _helpers = r'''
window.check = {
    isReady: false, lastId: 0, answers: new Map(), errors: [],
    call(method, args) {
        return new Promise((resolve, reject) => {
            const id = 'check' + (this.lastId += 1);
            this.answers.set(id, message =>
                message.error ? reject(new Error(message.error)) : resolve(message.value));
            SnapApp.call(id, method, args || {});
        });
    },
    async start(xml) {
        this.libraries = [{name: 'library', xml: xml, builtIn: 'yes'}];
        const handleError = Process.prototype.handleError;
        Process.prototype.handleError = function (error) {
            check.errors.push(String(error && error.message || error).replace(/\s+/g, ' '));
            return handleError.apply(this, arguments);
        };
        const {failed} = await this.call('newProject', {libraries: this.libraries});
        this.librarySpecs = new Set(SnapApp.ide.stage.globalBlocks.map(each => each.blockSpec()));
        return failed;
    },
    blocks() {
        return SnapApp.ide.stage.globalBlocks.map(each => {
            const inputs = Array.from(each.declarations);
            return {
                spec: each.blockSpec(), type: each.type,
                inputs: inputs.map(([name]) => name),
                choices: inputs.map(([, [, , menu]]) => typeof menu !== 'string' ? [] :
                    menu.split(/[\r\n]+/).map(line => line.split('=')[0].trim()).filter(line => line)),
                text: ProjectSaver.definitionText(each)
            };
        });
    },
    async run(xml, patience) {
        this.errors = [];
        await this.call('openExample', {xml: xml, name: 'Check', libraries: this.libraries});
        const ide = SnapApp.ide, document = new DOMParser().parseFromString(xml, 'text/xml'),
            own = new Set(ide.stage.globalBlocks.map(each => each.blockSpec())
                .filter(spec => !this.librarySpecs.has(spec))),
            wait = ms => new Promise(resolve => setTimeout(resolve, ms)),
            until = Date.now() + patience,
            result = {
                undefined: ide.currentSprite.scripts.allChildren().some(each =>
                    each.selector === 'errorObsolete'),
                uses: Array.from(document.querySelectorAll('custom-block')).map(each => ({
                    spec: each.getAttribute('s'),
                    values: Array.from(each.children).map(input =>
                        input.tagName === 'l' ? input.textContent : '')
                })).filter(each => !own.has(each.spec))
            };
        // the same "random" numbers each time, or pictures could not be compared
        let seed = 1;
        Math.random = () => (seed = seed * 16807 % 2147483647) / 2147483647;
        await this.call('run');
        let quiet = 0;
        while (quiet < 3 && Date.now() < until) {
            await wait(100);
            quiet = ide.stage.threads.processes.length ? 0 : quiet + 1;
        }
        result.running = quiet < 3;
        result.picture = ide.stage.fullImage().toDataURL();
        result.errors = Array.from(new Set(this.errors));
        await this.call('stop');
        return result;
    },
    async difference(one, other) {
        const [a, b] = await Promise.all([one, other].map(async source => {
            const image = new Image();
            image.src = source;
            await image.decode();
            const canvas = document.createElement('canvas');
            canvas.width = image.width;
            canvas.height = image.height;
            const context = canvas.getContext('2d');
            context.drawImage(image, 0, 0);
            return context.getImageData(0, 0, canvas.width, canvas.height);
        }));
        if (a.width !== b.width || a.height !== b.height) {return 1; }
        let count = 0;
        for (let i = 0; i < a.data.length; i += 4) {
            if ([0, 1, 2].some(k => Math.abs(a.data[i + k] - b.data[i + k]) > 40)) {count += 1; }
        }
        return count / (a.width * a.height);
    }
};
window.Native = {postMessage: text => {
    const message = JSON.parse(text);
    if (message.type === 'ready') {check.isReady = true; }
    if (message.type === 'reply' && check.answers.has(message.id)) {
        check.answers.get(message.id)(message);
        check.answers.delete(message.id);
    }
}};
''';
}

/// Chrome without a window, with an empty profile of its own.
class Chrome {
  Chrome._(this._process, this._profile, this._socket) {
    _socket.listen(_receive, onDone: () => _failAll('Chrome closed.'));
  }

  final Process _process;
  final Directory _profile;
  final WebSocket _socket;
  final _waiting = <int, Completer<Map<String, dynamic>>>{};
  int _lastId = 0;

  static Future<Chrome> start() async {
    final executable = _executable();
    final profile = Directory.systemTemp.createTempSync('library_check');
    final process = await Process.start(executable, [
      '--headless=new',
      '--remote-debugging-port=0',
      '--user-data-dir=${profile.path}',
      '--no-first-run',
      '--no-default-browser-check',
      '--window-size=844,390',
      // the pages run side by side, and none of them is in front
      '--disable-renderer-backgrounding',
      '--disable-background-timer-throttling',
      '--disable-backgrounding-occluded-windows',
      if (Platform.isLinux && Platform.environment['USER'] == null)
        '--no-sandbox', // in a container
      'about:blank',
    ]);
    unawaited(process.stdout.drain<void>());
    final address = Completer<String>();
    process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            final match = RegExp(r'DevTools listening on (ws://\S+)').firstMatch(line);
            if (match != null && !address.isCompleted) address.complete(match[1]);
          },
          onDone: () {
            if (!address.isCompleted) address.completeError(StateError('Chrome did not start.'));
          },
        );
    final socket = await WebSocket.connect(
      await address.future.timeout(const Duration(seconds: 60)),
    );
    return Chrome._(process, profile, socket);
  }

  static String _executable() {
    final places = [
      ?Platform.environment['CHROME_EXECUTABLE'],
      '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
      r'C:\Program Files\Google\Chrome\Application\chrome.exe',
      '/usr/bin/google-chrome',
      '/usr/bin/chromium',
    ];
    return places.firstWhere(
      (path) => File(path).existsSync(),
      orElse: () => fail('Chrome was not found. Set CHROME_EXECUTABLE to where it is.'),
    );
  }

  /// Opens a page and answers the session to talk to it.
  Future<String> newPage() async {
    final target = await send('Target.createTarget', {'url': 'about:blank', 'newWindow': true});
    final session = await send('Target.attachToTarget', {
      'targetId': target['targetId'],
      'flatten': true,
    });
    final id = session['sessionId'] as String;
    await send('Page.enable', {}, id);
    await send('Emulation.setFocusEmulationEnabled', {'enabled': true}, id);
    return id;
  }

  Future<Map<String, dynamic>> send(
    String method,
    Map<String, Object?> parameters, [
    String? session,
  ]) {
    final id = ++_lastId, answer = _waiting[id] = Completer<Map<String, dynamic>>();
    _socket.add(
      jsonEncode({'id': id, 'method': method, 'params': parameters, 'sessionId': ?session}),
    );
    return answer.future.timeout(
      const Duration(minutes: 2),
      onTimeout: () => throw TimeoutException('Chrome does not answer: $method'),
    );
  }

  void _receive(dynamic text) {
    final message = jsonDecode(text as String) as Map<String, dynamic>;
    final answer = _waiting.remove(message['id']);
    if (answer == null) return; // an event
    if (message['error'] case final Map<String, dynamic> error) {
      answer.completeError(StateError('${error['message']}'));
    } else {
      answer.complete(message['result'] as Map<String, dynamic>);
    }
  }

  void _failAll(String reason) {
    for (final answer in _waiting.values) {
      answer.completeError(StateError(reason));
    }
    _waiting.clear();
  }

  Future<void> close() async {
    _process.kill();
    await _process.exitCode.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        _process.kill(ProcessSignal.sigkill);
        return -1;
      },
    );
    try {
      _profile.deleteSync(recursive: true);
    } on FileSystemException {
      // the system cleans up its temporary folder
    }
  }
}
