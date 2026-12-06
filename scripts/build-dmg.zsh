#!/bin/zsh
set -euo pipefail

project_dir="${0:A:h:h}"
output_dir="${1:-$project_dir/dist}"
mkdir -p "$output_dir"
output_dir="${output_dir:A}"
app="$output_dir/Arclet.app"
asset="Arclet-macOS-arm64.dmg"

"$project_dir/scripts/build-app.zsh" "$output_dir"
version="$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
if [[ "$(lipo -archs "$app/Contents/MacOS/Arclet")" != "arm64" ]]; then
  print -u2 "The Arclet download requires an arm64 build. Run this script on an Apple silicon Mac."
  exit 1
fi

stage="$(mktemp -d "$output_dir/.Arclet.dmg.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/image"
ditto "$app" "$stage/image/Arclet.app"
ln -s /Applications "$stage/image/Applications"

hdiutil create -quiet -volname "Arclet $version" -srcfolder "$stage/image" \
  -format UDZO -fs HFS+ "$stage/$asset"
hdiutil verify "$stage/$asset"
(cd "$stage" && shasum -a 256 "$asset" > "$asset.sha256")

mv -f "$stage/$asset" "$output_dir/$asset"
mv -f "$stage/$asset.sha256" "$output_dir/$asset.sha256"
printf '%s\n' "$output_dir/$asset" "$output_dir/$asset.sha256"
