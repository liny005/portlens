#!/bin/bash
# 生成 README 预览图 用演示数据渲染 不含真实进程 按屏幕原始分辨率截取再拼成一张
# 用法 ./tools/screenshots.sh 输出到 docs/screenshots/preview.png
set -euo pipefail

cd "$(dirname "$0")/.."
OUT="docs/screenshots/preview.png"
SDK="$(xcrun -sdk macosx --show-sdk-path)"
TARGET="arm64-apple-macosx14.4"
BIN="$(mktemp -t portlens-shots)"
SHOTS="$(mktemp -d -t portlens-shot-dir)"
trap 'rm -f "$BIN"; rm -rf "$SHOTS"' EXIT

mkdir -p docs/screenshots

# 同应用源文件加截图工具一起编译 应用入口文件不参与 它自带 @main
xcrun -sdk "$SDK" swiftc -parse-as-library -o "$BIN" -target "$TARGET" \
  PortLens/Domain/*.swift PortLens/DataCollection/*.swift PortLens/Services/*.swift PortLens/Shared/*.swift \
  PortLens/App/WindowManager.swift PortLens/App/AppModel.swift \
  PortLens/Features/Settings/*.swift PortLens/Features/MainWindow/*.swift \
  PortLens/Features/MenuBarPanel/*.swift PortLens/Features/TerminationFlow/*.swift \
  tools/screenshots.swift

pkill -x PortLens 2>/dev/null || true
sleep 1
# 四张分图放临时目录 保持 Retina 原始分辨率 不做缩放
"$BIN" "$SHOTS"
rm -f "$BIN"
# 主窗口在上 小窗口 通知 设置并排在下
swift tools/compose_preview.swift "$SHOTS" "$OUT"

echo "完成 预览图在 $OUT"
