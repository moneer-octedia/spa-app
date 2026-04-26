#!/bin/zsh
set -euo pipefail
setopt nullglob

# ─── Cache Bust ───────────────────────────────────────────────
# Renames top-level .js files in build/web with the version from
# pubspec.yaml, then updates all text-file references.
# Run this AFTER `flutter build web`.
#
# Only top-level JS files are renamed (flutter.js,
# flutter_bootstrap.js, main.dart.js). Subdirectory files
# (canvaskit/, skwasm/) are NOT touched — they are Flutter
# engine files, cache-busted via engineRevision in the CDN URL.
# ──────────────────────────────────────────────────────────────

SCRIPT_DIR="$(cd "$(dirname "${0}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

BUILD_DIR="${1:-$PROJECT_ROOT/build/web}"
PUBSPEC="$PROJECT_ROOT/pubspec.yaml"

# ── Read version ──────────────────────────────────────────────
if [[ ! -f "$PUBSPEC" ]]; then
  echo "ERROR: $PUBSPEC not found" >&2
  exit 1
fi

VERSION=$(grep -E '^version:' "$PUBSPEC" | head -1 | awk '{print $2}' | tr -d '[:space:]')
if [[ -z "$VERSION" ]]; then
  echo "ERROR: Could not read version from $PUBSPEC" >&2
  exit 1
fi

# Sanitise: 1.2.3+4 → 1_2_3_4  (safe for filenames)
SAFE_VERSION=$(echo "$VERSION" | sed 's/[^a-zA-Z0-9]/_/g')

echo "Version: $VERSION  (filename tag: $SAFE_VERSION)"
echo "Build dir: $BUILD_DIR"

if [[ ! -d "$BUILD_DIR" ]]; then
  echo "ERROR: $BUILD_DIR does not exist. Run 'flutter build web' first." >&2
  exit 1
fi

# ── Collect files to rename ───────────────────────────────────
old_names=()
new_names=()

# ── Warnings (double-extension files) ────────────────────────
for filepath in "$BUILD_DIR"/*.js; do
  [[ -f "$filepath" ]] || continue
  base=$(basename "$filepath")
  dots=$(echo "$base" | tr -cd '.' | wc -c | tr -d ' ')
  if (( dots > 1 )); then
    echo "WARNING: double-extension file: $base (renamed at last dot only — verify result)"
  fi
done

# ── Rename top-level JS files ────────────────────────────────
for filepath in "$BUILD_DIR"/*.js; do
  [[ -f "$filepath" ]] || continue

  filename=$(basename "$filepath")

  # Skip service worker
  if [[ "$filename" == "flutter_service_worker.js" ]]; then
    echo "  skip: $filename (service worker)"
    continue
  fi

  # Skip if already tagged with this version
  if [[ "$filename" == *"_${SAFE_VERSION}."* ]]; then
    echo "  skip: $filename (already tagged)"
    continue
  fi

  ext="${filename##*.}"
  stem="${filename%.*}"
  new_name="${stem}_${SAFE_VERSION}.${ext}"

  mv "$BUILD_DIR/$filename" "$BUILD_DIR/$new_name"
  old_names+=("$filename")
  new_names+=("$new_name")
  echo "  renamed: $filename → $new_name"
done

# ── Rename asset manifest files ──────────────────────────────
MANIFEST_FILES=(
  "assets/AssetManifest.bin"
  "assets/AssetManifest.bin.json"
  "assets/FontManifest.json"
)

for rel_path in "${MANIFEST_FILES[@]}"; do
  filepath="$BUILD_DIR/$rel_path"
  [[ -f "$filepath" ]] || continue

  filename=$(basename "$filepath")
  dir_part=$(dirname "$rel_path")

  # Skip if already tagged with this version
  if [[ "$filename" == *"_${SAFE_VERSION}."* ]]; then
    echo "  skip: $rel_path (already tagged)"
    continue
  fi

  ext="${filename##*.}"
  stem="${filename%.*}"
  new_name="${stem}_${SAFE_VERSION}.${ext}"
  new_rel_path="${dir_part}/${new_name}"

  mv "$filepath" "$BUILD_DIR/$new_rel_path"
  # Store both full relative path and bare filename for reference replacement
  old_names+=("$rel_path")
  new_names+=("$new_rel_path")
  old_names+=("$filename")
  new_names+=("$new_name")
  echo "  renamed: $rel_path → $new_rel_path"
done

if (( ${#old_names[@]} == 0 )); then
  echo "No files to rename."
  exit 0
fi

# ── Update references in top-level text files ─────────────────
UPDATED=0

text_files=()
local -a text_exts=(js json html css map txt)
for ext in "${text_exts[@]}"; do
  for filepath in "$BUILD_DIR"/*."$ext"; do
    [[ -f "$filepath" ]] && text_files+=("$filepath")
  done
  for filepath in "$BUILD_DIR"/assets/*."$ext"; do
    [[ -f "$filepath" ]] && text_files+=("$filepath")
  done
done

for filepath in "${text_files[@]}"; do
  [[ -f "$filepath" ]] || continue

  content=$(cat "$filepath")
  changed=false

  for (( i=1; i<=${#old_names[@]}; i++ )); do
    old="${old_names[$i]}"
    new="${new_names[$i]}"
    if [[ "$content" == *"$old"* ]]; then
      content="${content//"$old"/"$new"}"
      changed=true
    fi
  done

  if $changed; then
    printf '%s' "$content" > "$filepath"
    echo "  updated refs: $(basename "$filepath")"
    UPDATED=$((UPDATED + 1))
  fi
done

echo ""
echo "========================================="
echo "  CACHE BUST COMPLETE"
echo "  Version tag: $SAFE_VERSION"
echo "  Files renamed: ${#old_names[@]}"
echo "  References updated: $UPDATED files"
echo "========================================="
