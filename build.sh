#!/bin/bash
# 组装 PortLens.app 并做 ad-hoc 签名 产物为 Apple Silicon 与 Intel 通用二进制
# 用法 ./build.sh 输出目录默认 build
# 依赖完整 Xcode 仅 Command Line Tools 不含 actool

set -euo pipefail

cd "$(dirname "$0")"
OUT="${1:-build}"
APP="$OUT/PortLens.app"
SDK="$(xcrun -sdk macosx --show-sdk-path)"
MIN_OS="14.4"
TARGETS=("arm64-apple-macosx$MIN_OS" "x86_64-apple-macosx$MIN_OS")

# 预检 actool 来自完整 Xcode
if ! xcrun --find actool >/dev/null 2>&1; then
  echo "错误 找不到 actool 请安装完整 Xcode 而非仅 Command Line Tools" >&2
  exit 1
fi

# 源文件按目录枚举 新增目录时无需改脚本
SOURCES=()
while IFS= read -r f; do SOURCES+=("$f"); done < <(find PortLens -name '*.swift' | sort)
PROBE_SOURCES=()
while IFS= read -r f; do PROBE_SOURCES+=("$f"); done < <(find PortLens/Domain PortLens/DataCollection PortLens/Services PortLens/Shared Probe -name '*.swift' | sort)

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "[1/5] 编译 Swift 通用二进制"
TMPDIR_BUILD="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_BUILD"' EXIT
for target in "${TARGETS[@]}"; do
  arch="${target%%-*}"
  xcrun -sdk "$SDK" swiftc -parse-as-library -O -o "$TMPDIR_BUILD/PortLens-$arch" -target "$target" "${SOURCES[@]}"
done
lipo -create "$TMPDIR_BUILD/PortLens-arm64" "$TMPDIR_BUILD/PortLens-x86_64" -output "$APP/Contents/MacOS/PortLens"

echo "[2/5] 编译资源目录"
xcrun actool --compile "$APP/Contents/Resources" \
  --app-icon AppIcon \
  --output-partial-info-plist "$TMPDIR_BUILD/actool_Info.plist" \
  --platform macosx --minimum-deployment-target "$MIN_OS" \
  PortLens/Assets.xcassets
# 界面文字资源表 中文是开发语言直接用源码里的原文 英文查表 不需要编译步骤
cp -R PortLens/Resources/*.lproj "$APP/Contents/Resources/"

echo "[3/5] 写入 Info.plist"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key>
	<string>zh-Hans</string>
	<key>CFBundleDisplayName</key>
	<string>PortLens</string>
	<key>CFBundleExecutable</key>
	<string>PortLens</string>
	<key>CFBundleIdentifier</key>
	<string>com.portlens.PortLens</string>
	<key>CFBundleIconFile</key>
	<string>AppIcon</string>
	<key>CFBundleIconName</key>
	<string>AppIcon</string>
	<key>CFBundleInfoDictionaryVersion</key>
	<string>6.0</string>
	<key>CFBundleName</key>
	<string>PortLens</string>
	<key>CFBundlePackageType</key>
	<string>APPL</string>
	<key>CFBundleShortVersionString</key>
	<string>1.1.0</string>
	<key>CFBundleVersion</key>
	<string>1.1.0</string>
	<key>LSMinimumSystemVersion</key>
	<string>$MIN_OS</string>
	<key>LSUIElement</key>
	<true/>
	<key>NSHighResolutionCapable</key>
	<true/>
	<key>NSPrincipalClass</key>
	<string>NSApplication</string>
</dict>
</plist>
PLIST

echo "[4/5] ad-hoc 签名"
codesign --force --sign - "$APP"
codesign --verify "$APP"

echo "[5/5] 命令行诊断工具"
if [ "${SKIP_PROBE:-0}" != "1" ]; then
  for target in "${TARGETS[@]}"; do
    arch="${target%%-*}"
    xcrun -sdk "$SDK" swiftc -parse-as-library -o "$TMPDIR_BUILD/Probe-$arch" -target "$target" "${PROBE_SOURCES[@]}"
  done
  lipo -create "$TMPDIR_BUILD/Probe-arm64" "$TMPDIR_BUILD/Probe-x86_64" -output "$OUT/PortLensProbe"
  echo "完成 $OUT/PortLensProbe 用法 直接运行或 --pid <pid> --own <pid> <port> <tcp|udp>"
fi

echo "完成 $APP"
lipo -info "$APP/Contents/MacOS/PortLens"
