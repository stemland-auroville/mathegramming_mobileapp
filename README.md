# Mathegramming

Snap! 12.4.5 for phones and tablets, in landscape. A Flutter app with a native
navigation rail around a web view that runs an unmodified copy of Snap!.

| Path | What it is |
|---|---|
| `lib/` | Rail, More menu, My Projects, saving, import and export |
| `assets/snap/editor.js`, `.html`, `.css` | Block panel, touch handling, stage view |
| `assets/snap/canvas_setup.js` | Keeps Snap!'s canvases in main memory, so they never turn blank |
| `assets/snap/gesture_layer.js` | Smooth panning and pinch zoom |
| `assets/snap/native_ui.js` | Hands Snap!'s menus, dialogs, colours and file saving to the app |
| `assets/snap/sprites.js` | What the Sprites screen does with sprites and costumes |
| `lib/native_menu.dart`, `lib/native_dialogs.dart`, `lib/slot_dialog.dart` | The native menus and dialogs |
| `lib/sprites_view.dart`, `lib/draw_view.dart` | The Sprites screen and the drawing screen |
| `assets/snap/project_saver.js` | Saves projects in small steps, and library blocks only once |
| `assets/snap/library_loader.js` | Builds the scripts of library blocks when they are needed, so a start does not wait for them |
| `assets/snap/library_cache.js` | Moves the loaded library to the next project, instead of loading it again |
| `assets/snap/src/` | Snap! 12.4.5, unchanged |
| `android/.../AssetWebViewClient.kt` | Serves Snap! to the web view on Android 8 and later; elsewhere `lib/snap_server.dart` does |
| `assets/examples/` | The frog game, which the app adds to My Projects once |
| `assets/book/examples.json` | The examples of the companion book, see [Links from the book](#links-from-the-book) |
| `assets/libraries/` | Libraries built into the app: drop in an `.xml` file |

## Run

    flutter run

`flutter build ios --simulator` fails with Flutter 3.44.3 and Xcode 27.2, which
disagree about checking two architectures at once. `flutter run` is not affected.

## Links from the book

A block picture in the companion book links to
`https://mathegramming.web.app/try/<chapter>/<picture name without "code-">`.
The link opens the picture's blocks as a new project: in the app if it is
installed on Android, else in the web version (`lib/book_links.dart`).

When the book gets new links, add their examples and publish the web version.
Installed apps fetch examples they do not have yet from there. The tool takes
only the scripts that the book links to:

    dart run tool/book_examples.dart <folder of the book's repository>

Android opens the links in the app only if `web/.well-known/assetlinks.json` on
the website has the fingerprint of the key the app was signed with. With Google
Play's own signing, add the fingerprint that the Play Console shows.

## A new version of the block library

1. Put the new file in `assets/libraries/` and remove the old one: the app loads
   every library in that folder. No code needs a change for it.
2. Check the examples of the book with it. This needs Chrome and takes a few
   minutes:

       dart run tool/check_library.dart

   It compares the new library with the one in the last commit, so run it before
   you commit the new one. Or name both files:
   `dart run tool/check_library.dart <new library.xml> <old library.xml>`.
3. Open `build/library_check/index.html`. It shows each example that is broken or
   draws something else, before and now.
4. Correct those examples in the book's repository, and the few in
   `tool/book_extra/`. Then run
   `dart run tool/book_examples.dart <folder of the book's repository>`, and the
   check again.
5. Make new pictures for the book where a drawing changed.
6. Run `flutter test`, then publish the app and the web version together.

What a change to a block does to the scripts that use it, in the book's examples:

| Change | Examples | The check says |
| --- | --- | --- |
| How it works inside | use the new version by themselves | *Please look at*, if the drawing differs |
| Renamed or removed | show "Undefined!" | *Broken*, with the likely new name |
| An input added, removed or of another type | show "Undefined!" | *Broken* |
| Two inputs of the same type swapped | run, with the values in the wrong place | *Please look at* |
| A menu choice renamed or removed | run, with a choice the block does not know | *Broken* |

Projects that people saved keep the library they were made with, so nothing
changes in them.

## Not included

Snap!'s help pictures, example projects, costumes and sounds, and the hardware
and music libraries that keep scripts in their own folders (such as TuneScope).

## License

Snap! is licensed under the GNU AGPL 3.0, see `assets/snap/LICENSE`.

## Release build

The app is **Mathegramming**, package `org.stemland.mathegramming`, made by
STEMLand. Release builds are signed with `android/app/mathegramming_keystore.jks`
(alias `mathegramming`), which `android/key.properties` points to. Git ignores
both files. Keep a backup of them, and of the password, outside this project:
without the key you cannot update an installed app.

If the key does not exist yet, create it once. The script asks for a password
and writes both files:

    bash tool/create_key.sh

Before each release, raise the version in `pubspec.yaml` (for example
`1.0.1+2`) and the same two numbers in `lib/version.dart`, which the About
screen shows; `test/version_test.dart` checks that they match. Then build:

    flutter build appbundle --release   # for Google Play
    flutter build apk --release         # to install directly

They are written to `build/app/outputs/bundle/release/app-release.aab` and
`build/app/outputs/flutter-apk/app-release.apk`. A phone that has an older build
signed with another key must uninstall it first.

To see which key an APK is signed with (the SHA-256 fingerprint is safe to share):

    ~/Library/Android/sdk/build-tools/<version>/apksigner verify --print-certs build/app/outputs/flutter-apk/app-release.apk

`web/.well-known/assetlinks.json` holds this key's fingerprint, so the book's
links open the app (see [Links from the book](#links-from-the-book)). After the
first upload to Google Play, add the app-signing fingerprint from Play Console,
App integrity, and publish the web version again.

### Firebase

The app uses the Firebase project `mathegramming` (`lib/firebase_options.dart`,
`android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist`).
Crashlytics sends crash reports from release builds only
(`lib/monitoring/crashlytics_manager.dart`). Analytics sends usage statistics
from release builds only, on phones and on the web; `collectionAllowed` in
`lib/monitoring/analytics_manager.dart` switches it off. Children use the app,
so advertising IDs and ad personalisation are off. Build for iOS without
Google's advertising ID code:

    FIREBASE_ANALYTICS_WITHOUT_ADID=true flutter build ipa --release

If you change what is collected, change the privacy policy too, and publish it
before the new app.

The privacy policy and terms are `web/privacy/` and `web/terms/`, published
with the web version and linked from the About screen.

## Web version

The same app runs in a browser. In a window at least 1000 px wide it shows the
stage and the sprites beside the scripts, with a top bar for New, Open,
Download and Save; a narrower window gets the phone layout. Projects are kept
in the browser's own storage (IndexedDB, see `web/files.js`), so they stay in
that browser only.

What differs from the phone app is in `lib/platform/`: Snap! runs in a frame
of the page (`snap_page_web.dart`) instead of a web view, and files go to the
browser instead of a folder.

```bash
flutter build web --release
firebase deploy --only hosting
```

It goes to https://mathegramming.web.app (the default project in `.firebaserc`).

`firebase.json` makes browsers check for a new version on every visit (a
small "not changed" answer when nothing changed), so an update reaches
everyone at once, while pictures and fonts are kept for a week.
