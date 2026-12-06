#!/bin/zsh
set -euo pipefail

project_dir="${0:A:h:h}"
output_dir="${1:-$project_dir/dist}"
mkdir -p "$output_dir"
output_dir="${output_dir:A}"
scratch_dir="${ARCLET_BUILD_DIR:-$project_dir/.build}"
mkdir -p "$scratch_dir"
scratch_dir="${scratch_dir:A}"
module_cache="$scratch_dir/module-cache"
mkdir -p "$module_cache"
export CLANG_MODULE_CACHE_PATH="$module_cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$module_cache"

cd "$project_dir"
swift build -c release -debug-info-format none --scratch-path "$scratch_dir" --disable-sandbox --manifest-cache none
binary_dir="$(swift build -c release -debug-info-format none --scratch-path "$scratch_dir" --disable-sandbox --manifest-cache none --show-bin-path)"
stage="$(mktemp -d "$output_dir/.Arclet.build.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

bundle="$stage/Arclet.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
install -m 755 "$binary_dir/Arclet" "$bundle/Contents/MacOS/Arclet"
cp Resources/Info.plist "$bundle/Contents/Info.plist"
cp Resources/Coastal.jpg "$bundle/Contents/Resources/Coastal.jpg"
cp Sources/Arclet/MediaBrandAssets/{AppleMusic,SpotifyMark}.png "$bundle/Contents/Resources/"
swift scripts/icon.swift Resources/ArcletMark.svg "$bundle/Contents/Resources/Arclet.icns"
codesign --force --sign "${ARCLET_SIGN_IDENTITY:--}" --entitlements Resources/Arclet.entitlements "$bundle"
codesign --verify --strict --verbose=2 "$bundle"

if [[ -e "$output_dir/Arclet.app" ]]; then
  mv "$output_dir/Arclet.app" "$stage/previous.app"
fi
if ! mv "$bundle" "$output_dir/Arclet.app"; then
  if [[ -e "$stage/previous.app" ]]; then
    mv "$stage/previous.app" "$output_dir/Arclet.app"
  fi
  exit 1
fi

printf '%s\n' "$output_dir/Arclet.app"
