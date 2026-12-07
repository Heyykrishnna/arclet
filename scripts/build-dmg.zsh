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
cat > "$stage/image/install.md" <<'INSTALL_GUIDE'
Welcome to Arclet
=================

Thank you for giving Arclet a home on your Mac. This download requires an Apple silicon Mac (M1 or later) running macOS 14 or later.

Install Arclet
--------------

1. Open **Arclet-macOS-arm64.dmg** and drag **Arclet.app** onto the **Applications** shortcut. If you are updating, quit Arclet from its menu bar menu first.
2. Eject the disk image, then open **Arclet** from your **Applications** folder.
3. Look for the Arclet icon in the menu bar or press **Shift–Option–Space** to open the notch.

If you get stuck
----------------

1. **Apple could not verify Arclet is free of malware.** This build is signed ad hoc and hasn’t been notarized by Apple. We’re sorry for the extra step on your first launch. If you trust the copy you downloaded from the official release, follow these steps. [Official Arclet download](https://github.com/Heyykrishnna/arclet/releases/latest)

   1. Open **Arclet** from **Applications**. When the warning appears, click **Done**.
   2. Open **System Settings → Privacy & Security** and scroll to **Security**.
   3. Click **Open Anyway**, authenticate if prompted, then confirm. [Apple’s instructions](https://support.apple.com/en-us/102445)

2. **Open Anyway is missing.** Try opening Arclet from **Applications** again, dismiss the warning, then return to **Privacy & Security**. On a Mac managed by your workplace or school, ask your administrator if the option is unavailable. [Apple’s security settings guide](https://support.apple.com/en-us/102445)

3. **The disk image won’t open, or the download contains source files.** Download **Arclet-macOS-arm64.dmg** from the release’s assets. If the image still won’t open, download the matching `.sha256` file, keep both files in **Downloads**, and run `cd ~/Downloads && shasum -a 256 -c Arclet-macOS-arm64.dmg.sha256` in Terminal. A successful check prints `OK`. [Arclet release assets](https://github.com/Heyykrishnna/arclet/releases/latest)

4. **macOS says Arclet is damaged or will damage your Mac.** Stop and keep Arclet closed. For a damaged-file message, download a fresh copy and verify its checksum before trying again. If macOS says the app will damage your Mac or the warning persists, report the exact message. [Arclet support on GitHub](https://github.com/Heyykrishnna/arclet/issues)

5. **Arclet is incompatible with this Mac.** Choose **Apple menu → About This Mac** and check the chip and macOS version. This download requires an Apple silicon chip and macOS 14 or later.

6. **Arclet opened, but there’s no window.** Arclet lives in your menu bar. Click its icon or press **Shift–Option–Space** to open the notch. On an external display, look along the top edge for the virtual notch.
INSTALL_GUIDE

hdiutil create -quiet -volname "Arclet $version" -srcfolder "$stage/image" \
  -format UDZO -fs HFS+ "$stage/$asset"
hdiutil verify "$stage/$asset"
(cd "$stage" && shasum -a 256 "$asset" > "$asset.sha256")

mv -f "$stage/$asset" "$output_dir/$asset"
mv -f "$stage/$asset.sha256" "$output_dir/$asset.sha256"
printf '%s\n' "$output_dir/$asset" "$output_dir/$asset.sha256"
