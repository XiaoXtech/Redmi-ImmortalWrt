#!/bin/bash
# diy3.sh —— 把 smartdns 主程序 bump 到上游最新，保留官方打包配方(BuildPackage)
# 用法:在 Update feeds 之后、Install feeds 之前(即 P3)运行
set -e

# ---------- 自动定位 openwrt 根目录 ----------
# P3 步骤没有 cd openwrt，CWD 是 action 仓库根，所以 openwrt 是子目录。
# 自动适配，避免相对路径找错。
if [ -d openwrt/feeds ]; then
  cd openwrt
elif [ -d feeds ]; then
  :   # 已经在 openwrt 内，直接用
elif [ -d /workdir/openwrt/feeds ]; then
  cd /workdir/openwrt
else
  echo "ERROR: 找不到 openwrt/feeds，当前目录=$(pwd)"
  exit 1
fi
echo "=== diy3 运行目录: $(pwd) ==="

UPSTREAM="https://github.com/smartdns/smartdns"
SMARTDNS_DIR="feeds/packages/net/smartdns"
MF="$SMARTDNS_DIR/Makefile"

echo "=== diy3: bump smartdns to upstream latest (keep packaging recipe) ==="

# ---------- 0. 安全闸：配方必须在 ----------
if [ ! -f "$MF" ]; then
  echo "ERROR: $MF 不存在(feed 未拉取成功?)"
  echo "已检查目录:"
  ls -d feeds/packages/net/smartdns 2>&1 || true
  ls feeds/packages/net/ 2>&1 | grep -i smartdns || true
  exit 1
fi
grep -q 'BuildPackage,smartdns' "$MF" || {
  echo "ERROR: BuildPackage,smartdns 丢失!打包配方被破坏,停止。"
  exit 1
}
echo "OK: 打包配方存在 (BuildPackage,smartdns)"

# ---------- 1. 取上游最新版信息(只 ls-remote,不 clone) ----------
NEW_TAG=$(git ls-remote --tags --refs --sort=-v:refname "$UPSTREAM" 'v*' 2>/dev/null | head -n1 | sed 's@.*/@@')
NEW_COMMIT=$(git ls-remote "$UPSTREAM" HEAD 2>/dev/null | awk '{print $1}')
echo "上游最新 tag    = ${NEW_TAG:-<未取到>}"
echo "上游最新 commit = ${NEW_COMMIT:-<未取到>}"

# ---------- 2. 同步源码地址到新仓库(不赌 301 重定向) ----------
sed -i "s@https://github.com/pymumu/smartdns@https://github.com/smartdns/smartdns@g" "$MF"

# ---------- 3. bump 版本(双模式,行不存在就不动) ----------
# git 源码模式
if [ -n "$NEW_COMMIT" ]; then
  sed -i "s@^PKG_SOURCE_VERSION:=.*@PKG_SOURCE_VERSION:=$NEW_COMMIT@" "$MF"
fi
sed -i "s@^PKG_MIRROR_HASH:=.*@PKG_MIRROR_HASH:=skip@" "$MF"
# tarball 源码模式
if [ -n "$NEW_TAG" ]; then
  NEV=$(echo "$NEW_TAG" | sed 's@^v@@')
  sed -i "s@^PKG_VERSION:=.*@PKG_VERSION:=$NEV@" "$MF"
fi
sed -i "s@^PKG_HASH:=.*@PKG_HASH:=skip@" "$MF"

# ---------- 4. 打印改后的来源行(请你核对这里) ----------
echo "--- current PKG_* source lines after patch ---"
grep -nE '^PKG_(VERSION|SOURCE_VERSION|SOURCE_URL|SOURCE_DATE|HASH|MIRROR_HASH|RELEASE)' "$MF" || true
echo "------------------------------------------------"
grep -q 'BuildPackage,smartdns-ui' "$MF" \
  && echo "smartdns-ui 子包: 在 (WebUI 可保留)" \
  || echo "WARN: smartdns-ui 子包不在该配方 (WebUI 需在 .config 关掉 INCLUDE_smartdns_ui)"

echo "=== diy3 smartdns done ==="

# ---------- 6. (可选)同步最新 luci-app-smartdns —— 默认注释 ----------
# 确认主程序+WebUI 跑通后,确有需要再取消注释。同样只 bump,不整仓 clone。
# LU_DIR="feeds/luci/applications/luci-app-smartdns"
# LU_MF="$LU_DIR/Makefile"
# LU_UP="https://github.com/smartdns/luci-app-smartdns"
# if [ -f "$LU_MF" ]; then
#   grep -q 'BuildPackage' "$LU_MF" || { echo "WARN: luci-app-smartdns 配方异常"; }
#   sed -i "s@https://github.com/pymumu/luci-app-smartdns@https://github.com/smartdns/luci-app-smartdns@g" "$LU_MF"
#   LUC=$(git ls-remote "$LU_UP" HEAD 2>/dev/null | awk '{print $1}')
#   [ -n "$LUC" ] && sed -i "s@^PKG_SOURCE_VERSION:=.*@PKG_SOURCE_VERSION:=$LUC@" "$LU_MF"
#   sed -i "s@^PKG_MIRROR_HASH:=.*@PKG_MIRROR_HASH:=skip@" "$LU_MF"
#   echo "luci-app-smartdns bumped to $LUC"
# fi
