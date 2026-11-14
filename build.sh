#!/bin/bash
set -euo pipefail

if [[ $# -ne 0 ]]; then
  echo "用法：bash build.sh（仅构建，不安装或启动应用）" >&2
  exit 2
fi

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="${BUILD_DIR:-$ROOT/.build}"
APP="$BUILD/BluetoothBattery.app"

mkdir -p "$BUILD" "$APP/Contents/MacOS" "$APP/Contents/Resources"

xcrun clang -fobjc-arc -mmacosx-version-min=13.0 \
  -c "$ROOT/Sources/BTBridge.m" -o "$BUILD/BTBridge.o"

MACOSX_DEPLOYMENT_TARGET=13.0 xcrun swiftc -swift-version 5 \
  -import-objc-header "$ROOT/Sources/BTBridge.h" \
  "$ROOT/Sources/Models.swift" \
  "$ROOT/Sources/DeviceIcon.swift" \
  "$ROOT/Sources/BatteryProvider.swift" \
  "$ROOT/Sources/main.swift" \
  "$BUILD/BTBridge.o" \
  -o "$APP/Contents/MacOS/BluetoothBattery" \
  -framework AppKit -framework Foundation -framework CoreBluetooth -framework IOBluetooth

# 应用图标：用系统自带 sips / iconutil 由 1024x1024 源图生成多尺寸 .icns
ICON_PNG="$ROOT/AppIcon.png"
if [[ ! -f "$ICON_PNG" ]]; then
  echo "缺少图标源图：$ICON_PNG" >&2
  exit 1
fi
ICONSET="$BUILD/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
for spec in \
  "16|16x16" "32|16x16@2x" "32|32x32" "64|32x32@2x" \
  "128|128x128" "256|128x128@2x" "256|256x256" "512|256x256@2x" \
  "512|512x512" "1024|512x512@2x"; do
  px="${spec%%|*}"
  name="${spec##*|}"
  sips -z "$px" "$px" "$ICON_PNG" --out "$ICONSET/icon_${name}.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$BUILD/AppIcon.icns"
cp "$BUILD/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
codesign -s - --force "$APP"

echo "构建完成（仅本地 ad-hoc 签名）：$APP"
echo "启动命令：open \"$APP\""
