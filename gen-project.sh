#!/bin/bash
# 生成 PortLens.xcodeproj 并把工程格式降到 Xcode 15 可读
# xcodegen 2.49 默认输出 77 格式 Xcode 15.4 打不开 生成后统一降到 56
# 需要先安装 xcodegen brew install xcodegen

set -euo pipefail
cd "$(dirname "$0")"

if ! command -v xcodegen >/dev/null 2>&1; then
  echo "未找到 xcodegen 请先安装" >&2
  echo "  brew install xcodegen" >&2
  echo "  或从 https://github.com/yonaskolb/XcodeGen/releases 下载预编译包" >&2
  exit 1
fi

xcodegen generate

# 工程格式降到 56 无论 xcodegen 输出哪个版本 Xcode 14 起都能打开
sed -i '' -E 's/objectVersion = [0-9]+;/objectVersion = 56;/; s/preferredProjectObjectVersion = [0-9]+;/preferredProjectObjectVersion = 56;/' PortLens.xcodeproj/project.pbxproj
if ! grep -q 'objectVersion = 56;' PortLens.xcodeproj/project.pbxproj; then
  echo "警告 工程格式降级未生效 请确认 xcodegen 版本" >&2
fi

echo "完成 PortLens.xcodeproj 已降为 Xcode 14 格式 Xcode 15.4 及以上均可打开"
