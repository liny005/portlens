#!/bin/bash
# 本地发版 构建 打包 升版本号 推送 打标签 创建 release 并上传产物
# 用法 ./tools/release.sh <版本号 如 1.1.2>
# 走本机代理推送与调 API 环境变量 PROXY 可覆盖默认值
# 依赖钥匙串里的 GitHub 凭据 release 说明创建后在页面上补写
# Actions 已在仓库设置里禁用 不会产生公开构建记录
set -euo pipefail

cd "$(dirname "$0")/.."
VER="${1:?用法 ./tools/release.sh <版本号 如 1.1.2>}"
PROXY="${PROXY:-http://127.0.0.1:7897}"
REPO="liny005/portlens"

# 版本号写入工程配置与构建脚本
sed -i '' -e "s/CFBundleShortVersionString: \"[^\"]*\"/CFBundleShortVersionString: \"$VER\"/" \
          -e "s/CFBundleVersion: \"[^\"]*\"/CFBundleVersion: \"$VER\"/" project.yml
sed -i '' -e "s/<string>[0-9]*\.[0-9]*\.[0-9]*<\/string>/<string>$VER<\/string>/g" build.sh

# 完整构建并按发版布局打包
./build.sh
ditto -c -k --keepParent build/PortLens.app build/PortLens.app.zip
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT
cp -R build/PortLens.app "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname PortLens -srcfolder "$STAGING" -ov -format UDZO -o build/PortLens.dmg >/dev/null

# 提交 推送 打标签 推标签
git add project.yml build.sh
git commit -q -m "chore: 版本号升至 $VER"
git -c "http.proxy=$PROXY" push origin main
git tag "v$VER"
git -c "http.proxy=$PROXY" push origin "v$VER"

# 取钥匙串凭据 创建 release 并上传产物
TOKEN=$(printf 'protocol=https\nhost=github.com\n\n' | GIT_TERMINAL_PROMPT=0 git credential fill 2>/dev/null | sed -n 's/^password=//p')
[ -n "$TOKEN" ] || { echo "未取到 GitHub 凭据"; exit 1; }
RID=$(curl -s -x "$PROXY" -H "Authorization: Bearer $TOKEN" -H "Accept: application/vnd.github+json" \
  -d "{\"tag_name\":\"v$VER\",\"name\":\"v$VER\"}" \
  "https://api.github.com/repos/$REPO/releases" | python3 -c 'import json,sys; print(json.load(sys.stdin)["id"])')
[ -n "$RID" ] || { echo "创建 release 失败"; exit 1; }
for f in build/PortLens.app.zip build/PortLens.dmg; do
  name="$(basename "$f")"
  ct=$([ "${name##*.}" = "zip" ] && echo application/zip || echo application/x-apple-diskimage)
  curl -s -o /dev/null -x "$PROXY" -H "Authorization: Bearer $TOKEN" -H "Content-Type: $ct" \
    --data-binary @"$f" "https://uploads.github.com/repos/$REPO/releases/$RID/assets?name=$name"
  echo "上传 $name 完成"
done
echo "完成 v$VER https://github.com/$REPO/releases/tag/v$VER 说明请在页面上补写"
