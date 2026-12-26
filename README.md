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
| `assets/snap/library_loader.js` | Loads the scripts of library blocks in the background |
| `assets/snap/library_cache.js` | Moves the loaded library to the next project, instead of loading it again |
| `assets/snap/src/` | Snap! 12.4.5, unchanged |
| `android/.../AssetWebViewClient.kt` | Serves Snap! to the web view on Android 8 and later; elsewhere `lib/snap_server.dart` does |
| `assets/examples/` | The frog game, which the app adds to My Projects once |
| `assets/libraries/` | Libraries built into the app: drop in an `.xml` file |

## Run

    flutter run

`flutter build ios --simulator` fails with Flutter 3.44.3 and Xcode 27.2, which
disagree about checking two architectures at once. `flutter run` is not affected.

## Not included

Snap!'s help pictures, example projects, costumes and sounds, and the hardware
and music libraries that keep scripts in their own folders (such as TuneScope).

## License

Snap! is licensed under the GNU AGPL 3.0, see `assets/snap/LICENSE`.

## Release build

Create the release key once. The script asks you for a password:

    bash tool/create_key.sh

It writes `android/app/keystore.jks` and `android/key.properties`. Git ignores both. Keep a backup of them outside this project: without the key you cannot update an installed app.

Then build, for Google Play or to install directly:

    flutter build appbundle --release
    flutter build apk --release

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
firebase deploy --only hosting --project <your Firebase project id>
```

`firebase.json` makes browsers check for a new version on every visit (a
small "not changed" answer when nothing changed), so an update reaches
everyone at once, while pictures and fonts are kept for a week.
