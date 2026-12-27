#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

TOOLCHAIN="/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"
MAC_SDK="/Applications/Xcode.app/Contents/Developer/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
IOS_SIM_SDK="/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneSimulator.platform/Developer/SDKs/iPhoneSimulator18.2.sdk"
IOS_DEV_SDK="/Applications/Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/Developer/SDKs/iPhoneOS18.2.sdk"
MOD_CACHE="/tmp/ironline_mod_cache"
TEST_BIN="/tmp/ironline_tests"
mkdir -p "$MOD_CACHE"

echo "=== 1. Running unit & SwiftData persistence tests (macOS) ==="
CORE_MODELS=(Ironline/Core/Models/*.swift)
CORE_SERVICES=(Ironline/Core/Services/*.swift)
TEST_FILES=(Tests/*.swift)

"$TOOLCHAIN" -disable-sandbox -module-cache-path "$MOD_CACHE" \
  -sdk "$MAC_SDK" -target arm64-apple-macosx14.0 \
  "${CORE_MODELS[@]}" "${CORE_SERVICES[@]}" "${TEST_FILES[@]}" \
  -o "$TEST_BIN"
"$TEST_BIN"

echo ""
echo "=== 2. Typechecking full Ironline iOS app (iPhoneSimulator 18.2 SDK) ==="
APP_FILES=()
while IFS= read -r -d '' f; do
  APP_FILES+=("$f")
done < <(find Ironline -name '*.swift' -print0 | sort -z)

"$TOOLCHAIN" -disable-sandbox -module-cache-path "$MOD_CACHE" \
  -typecheck -sdk "$IOS_SIM_SDK" -target arm64-apple-ios17.0-simulator \
  -swift-version 5 "${APP_FILES[@]}"
echo "Simulator app typecheck PASSED (${#APP_FILES[@]} Swift files)"

echo ""
echo "=== 3. Typechecking full Ironline iOS app (iPhoneOS 18.2 SDK) ==="
"$TOOLCHAIN" -disable-sandbox -module-cache-path "$MOD_CACHE" \
  -typecheck -sdk "$IOS_DEV_SDK" -target arm64-apple-ios17.0 \
  -swift-version 5 "${APP_FILES[@]}"
echo "Device app typecheck PASSED (${#APP_FILES[@]} Swift files)"

echo ""
echo "=== 4. Typechecking RestTimerWidget extension (Simulator + Device) ==="
WIDGET_FILES=(
  Ironline/Core/LiveActivity/RestTimerAttributes.swift
  RestTimerWidget/*.swift
)
"$TOOLCHAIN" -disable-sandbox -module-cache-path "$MOD_CACHE" \
  -typecheck -application-extension \
  -sdk "$IOS_SIM_SDK" -target arm64-apple-ios17.0-simulator \
  -swift-version 5 "${WIDGET_FILES[@]}"
"$TOOLCHAIN" -disable-sandbox -module-cache-path "$MOD_CACHE" \
  -typecheck -application-extension \
  -sdk "$IOS_DEV_SDK" -target arm64-apple-ios17.0 \
  -swift-version 5 "${WIDGET_FILES[@]}"
echo "Widget extension typecheck PASSED"

echo ""
echo "=== 5. Validating plist, entitlements & Xcode project ==="
plutil -lint Ironline/Info.plist
plutil -lint Ironline/Ironline.entitlements
plutil -lint RestTimerWidget/Info.plist
plutil -lint Ironline.xcodeproj/project.pbxproj
plutil -lint Ironline.xcodeproj/xcshareddata/xcschemes/Ironline.xcscheme || xmllint --noout Ironline.xcodeproj/xcshareddata/xcschemes/Ironline.xcscheme
echo "All plist & Xcode project validations PASSED"
