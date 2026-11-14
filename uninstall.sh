#!/bin/bash
set -euo pipefail

if [[ $# -ne 0 ]]; then
  echo "用法：bash uninstall.sh（仅打印位置，不执行卸载）" >&2
  exit 2
fi

ROOT="$(cd "$(dirname "$0")" && pwd)"
LABEL="local.mac-bluetooth-battery.status"
BUILD="${BUILD_DIR:-$ROOT/.build}"

echo "此脚本仅打印可能的位置，不退出应用、不卸载服务、不删除任何文件。"
echo "请先在目标应用菜单中取消‘开机自动启动’，再选择‘退出’。"
echo "在 Finder 中核对路径，显式确认后自行移到废纸篓："
printf '  默认构建应用：%s\n' "$BUILD/BluetoothBattery.app"
printf '  手动安装位置（若曾复制）：%s\n' "$HOME/Applications/BluetoothBattery.app" "/Applications/BluetoothBattery.app"
printf '  本项目启动项（若曾启用）：%s\n' "$HOME/Library/LaunchAgents/$LABEL.plist"
printf '  本地构建缓存（可选）：%s\n' "$BUILD"
echo "应用可能被手动改名或放在其他位置；本清单不会查找或修改它。"
echo "请核对应用 bundle 标识为 ${LABEL}；不要误删其他同名应用。"
echo "不自动移除偏好设置、权限记录、源码或旧版应用的启动项。"
