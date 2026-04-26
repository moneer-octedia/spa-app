# cache_bust.sh

Standalone zsh script for cache-busting Flutter web builds. It exists as a simpler alternative to the parent `web_cache_killer` Dart package — no Dart runtime needed, just zsh (default shell on macOS). Uses zsh because macOS ships bash 3 which lacks associative arrays.

## What it does

After `flutter build web` produces output in `build/web/`, this script:

1. Reads the `version` field from `pubspec.yaml` (in the parent directory) and sanitizes it for filenames (e.g. `1.2.3+4` becomes `1_2_3_4`)
2. Renames **top-level `.js` files** by appending the version tag (e.g. `main.dart.js` becomes `main.dart_1_2_3_4.js`, `flutter_bootstrap.js` becomes `flutter_bootstrap_1_2_3_4.js`)
3. Renames **asset manifest files** (`assets/AssetManifest.bin`, `assets/AssetManifest.bin.json`, and `assets/FontManifest.json`) with the same version tag, so browsers don't serve stale cached images and fonts
4. Updates references to the old filenames in text-based files (`.js`, `.json`, `.html`, `.css`, `.map`, `.txt`) in both the top-level and `assets/` directories
4. Warns about double-extension files (e.g. `foo.dart.js`) that get renamed at the last dot only

## What it does NOT touch

- **Subdirectory engine files** (`canvaskit/`, `skwasm/`, etc.) — these are Flutter engine files (Skia compiled to WASM), not application code. They are already cache-busted by Flutter via the `engineRevision` hash in the CDN URL (`gstatic.com/flutter-canvaskit/<revision>/`). Renaming them breaks the CDN path.
- **`flutter_service_worker.js`** — must keep a stable URL. Its contents are updated if it references renamed files.
- **Other JSON files** (`manifest.json`, `version.json`) — only the two asset manifests are renamed. PWA manifest and version metadata keep stable names.

## How to use

Run from anywhere — the script finds `pubspec.yaml` relative to its own location (parent directory):

```bash
flutter build web
./cache_bust/cache_bust.sh              # defaults to build/web relative to project root
./cache_bust/cache_bust.sh /path/to/build/web   # or pass a custom build path
```

Safe to re-run — files already tagged with the current version are skipped.

## Intentional limitations

- **Top-level JS + asset manifests only**: subdirectory engine files are left alone (see above). Only `AssetManifest.bin`, `AssetManifest.bin.json`, and `FontManifest.json` are renamed in `assets/`.
- **Version-based, not timestamp-based**: filenames only change when the version in `pubspec.yaml` changes. Two deploys of the same version produce identical filenames (no cache bust between them).
- **No double-extension handling**: `main.dart.js` becomes `main.dart_1_2_3_4.js` (renames at the last dot only). A warning is printed for these files.
