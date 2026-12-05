#!/bin/bash
set -euo pipefail

project_dir="$(cd "$(dirname "$0")/.." && pwd)"
cd "$project_dir"

export CLANG_MODULE_CACHE_PATH="$project_dir/.build/module-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$CLANG_MODULE_CACHE_PATH"
mkdir -p "$CLANG_MODULE_CACHE_PATH"

configuration="${1:-release}"
build_options=(--manifest-cache local --build-system native --configuration "$configuration")
swift build "${build_options[@]}"
binary_dir="$(swift build "${build_options[@]}" --show-bin-path)"

staging="$(mktemp -d "$binary_dir/pulsar-app.XXXXXX")"
trap 'rm -rf "$staging"' EXIT

bundle="$staging/Pulsar.app"
mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources" "$staging/Pulsar.iconset"
cp Packaging/Info.plist "$bundle/Contents/Info.plist"
install -m 755 "$binary_dir/Pulsar" "$bundle/Contents/MacOS/Pulsar"

swift scripts/make-icon.swift "$staging/Pulsar.iconset"
iconutil --convert icns --output "$bundle/Contents/Resources/Pulsar.icns" "$staging/Pulsar.iconset"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"

mkdir -p "$project_dir/dist"
ditto "$bundle" "$project_dir/dist/Pulsar.app"
codesign --verify --strict "$project_dir/dist/Pulsar.app"
printf '\n%s\n' "$project_dir/dist/Pulsar.app"
