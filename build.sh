#!/bin/bash
set -euo pipefail

if [[ $# -ne 0 ]]; then
  echo "用法：bash build.sh（仅构建，不安装或启动应用）" >&2
  exit 2
fi

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD="${BUILD_DIR:-$ROOT/.build}"
APP="$BUILD/BluetoothBattery.app"

mkdir -p "$BUILD" "$APP/Contents/MacOS"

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

cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
codesign -s - --force "$APP"

echo "构建完成（仅本地 ad-hoc 签名）：$APP"
echo "启动命令：open \"$APP\""
