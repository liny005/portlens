#!/bin/bash
# 生成 README 预览图与演示动图 中英各一套 用演示数据渲染 不含真实进程
# 用法 先 ./build.sh 再 ./tools/screenshots.sh
# 输出 docs/screenshots/preview.png demo.gif preview-en.png demo-en.gif
# 截图工具必须放在应用包内运行才能读到界面文字资源表 副本的包标识改为 com.portlens.PortLens.shots 避免碰到应用的设置
# 运行期间会结束正在运行的 PortLens 并在桌面短暂弹出窗口
set -euo pipefail

cd "$(dirname "$0")/.."
SDK="$(xcrun -sdk macosx --show-sdk-path)"
TARGET="arm64-apple-macosx14.4"
BIN="$(mktemp -t portlens-shots)"
WORK="$(mktemp -d -t portlens-shots)"
BUNDLE="$WORK/PortLens.app"
trap 'rm -f "$BIN"; rm -rf "$WORK"' EXIT

mkdir -p docs/screenshots

# 同应用源文件加截图工具一起编译 应用入口文件不参与 它自带 @main
xcrun -sdk "$SDK" swiftc -parse-as-library -o "$BIN" -target "$TARGET" \
  PortLens/Domain/*.swift PortLens/DataCollection/*.swift PortLens/Services/*.swift PortLens/Shared/*.swift \
  PortLens/App/WindowManager.swift PortLens/App/AppModel.swift \
  PortLens/Features/Settings/*.swift PortLens/Features/MainWindow/*.swift \
  PortLens/Features/MenuBarPanel/*.swift PortLens/Features/TerminationFlow/*.swift \
  PortLens/Features/RowActions/*.swift tools/screenshots.swift

# 复制应用包 换成截图工具可执行文件 改包标识
cp -R build/PortLens.app "$BUNDLE"
cp "$BIN" "$BUNDLE/Contents/MacOS/PortLens"
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.portlens.PortLens.shots" "$BUNDLE/Contents/Info.plist"

pkill -x PortLens 2>/dev/null || true
sleep 1

# 中文是开发语言直接显示原文 英文查资源表 AppleLanguages 写在启动参数里只对本次进程生效
# 四张分图放临时目录 保持 Retina 原始分辨率 不做缩放 第二参数为演示动图输出路径
run_lang() {
  local lang="$1" gif="$2" preview="$3"
  mkdir -p "$WORK/$lang"
  "$BUNDLE/Contents/MacOS/PortLens" "$WORK/$lang" "$PWD/docs/screenshots/$gif" -AppleLanguages "($lang)"
  # 主窗口在上 小窗口 右键菜单 通知 设置并排在下
  swift tools/compose_preview.swift "$WORK/$lang" "docs/screenshots/$preview"
}
run_lang zh-Hans demo.gif preview.png
run_lang en demo-en.gif preview-en.png

echo "完成 预览图 preview.png preview-en.png 演示动图 demo.gif demo-en.gif 均在 docs/screenshots"
