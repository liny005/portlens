#!/bin/bash
# 生成 README 截图 用演示数据渲染 不含真实进程
# 用法 ./tools/screenshots.sh 输出到 docs/screenshots
set -euo pipefail

cd "$(dirname "$0")/.."
OUT="docs/screenshots"
SDK="$(xcrun -sdk macosx --show-sdk-path)"
TARGET="arm64-apple-macosx14.4"
BIN="$(mktemp -t portlens-shots)"

mkdir -p "$OUT"

# 同应用源文件加截图工具一起编译 应用入口文件不参与 它自带 @main
xcrun -sdk "$SDK" swiftc -parse-as-library -o "$BIN" -target "$TARGET" \
  PortLens/Domain/*.swift PortLens/DataCollection/*.swift PortLens/Services/*.swift PortLens/Shared/*.swift \
  PortLens/App/WindowManager.swift PortLens/App/AppModel.swift \
  PortLens/Features/Settings/*.swift PortLens/Features/MainWindow/*.swift \
  PortLens/Features/MenuBarPanel/*.swift PortLens/Features/TerminationFlow/*.swift \
  tools/screenshots.swift

pkill -x PortLens 2>/dev/null || true
sleep 1
"$BIN" "$OUT"
rm -f "$BIN"

# 只缩不放 最长边超过 1200 才缩 小窗口等本身就小于 1200 的保持原样避免放大变糊
for f in main panel panel-notice settings; do
  LONG=$(sips -g pixelWidth -g pixelHeight "$OUT/$f.png" | awk '/pixel/ {if ($2 > m) m = $2} END {print m}')
  if [ "$LONG" -gt 1200 ]; then
    sips -Z 1200 "$OUT/$f.png" --out "$OUT/$f.png" >/dev/null
  fi
done

echo "完成 截图在 $OUT"
