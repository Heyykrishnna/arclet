#!/bin/zsh
set -euo pipefail

project_dir="${0:A:h:h}"
scratch_dir="${ARCLET_BUILD_DIR:-$project_dir/.build}"
mkdir -p "$scratch_dir"
scratch_dir="${scratch_dir:A}"
module_cache="$scratch_dir/module-cache"
mkdir -p "$module_cache"
export CLANG_MODULE_CACHE_PATH="$module_cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$module_cache"

swift_binary="$(xcrun --find swiftc)"
toolchain="${swift_binary:h:h:h}"
testing_plugins="$toolchain/usr/lib/swift/host/plugins/testing"
testing_frameworks="$toolchain/Library/Developer/Frameworks"
testing_libraries="$toolchain/Library/Developer/usr/lib"
typeset -a testing_options
testing_options=()
if [[ -d "$testing_plugins" ]]; then
  testing_options+=(-Xswiftc -plugin-path -Xswiftc "$testing_plugins")
fi

if [[ -d "$testing_frameworks/Testing.framework" ]]; then
  testing_options+=(-Xlinker -rpath -Xlinker "$testing_frameworks")
fi

if [[ -f "$testing_libraries/lib_TestingInterop.dylib" ]]; then
  testing_options+=(-Xlinker -rpath -Xlinker "$testing_libraries")
fi

cd "$project_dir"
xcrun swift-format lint --strict --recursive Package.swift Sources Tests scripts/icon.swift
plutil -lint Resources/Info.plist Resources/Arclet.entitlements
swift test --disable-sandbox --manifest-cache none --scratch-path "$scratch_dir" "${testing_options[@]}"
