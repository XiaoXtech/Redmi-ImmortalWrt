#!/bin/bash
# diy3.sh v6: smartdns 主程序 + luci-app-smartdns 界面 均跟踪上游 HEAD 最新提交
# - 主程序: feed 打包 Makefile 切 git 模式指向 HEAD sha (保留 BuildPackage 配方)
# - 界面:   浅克隆上游分支覆盖 feed 目录, 并把其 PKG_SOURCE 同步到同一 HEAD
set -u

# --- 自动定位 openwrt 根 ---
if [ -d openwrt/feeds ]; then cd openwrt
elif [ -d feeds ]; then :
elif [ -d /workdir/openwrt/feeds ]; then cd /workdir/openwrt
else echo "ERROR: 找不到 openwrt/feeds"; exit 1; fi
echo "=== diy3 运行目录: $(pwd) ==="

UPSTREAM='https://github.com/smartdns/smartdns'
LUCI_UPSTREAM='https://github.com/smartdns/luci-app-smartdns'
LBRANCH='master'          # 上游只有 master/lede 两个分支; 要改用 lede 就改这里
MAKEFILE='feeds/packages/net/smartdns/Makefile'
LMAKEFILE='feeds/luci/applications/luci-app-smartdns/Makefile'

lsr() {  # 带重试的 ls-remote, $1=url $2=ref
  local out i
  for i in 1 2 3 4 5; do
    out=$(git ls-remote "$1" "$2" 2>/dev/null | awk '{print $1; exit}')
    [ -n "$out" ] && { echo "$out"; return 0; }
    sleep 3
  done
  return 1
}

# ============ 1. smartdns 主程序 -> HEAD ============
echo "=== [1] smartdns -> upstream HEAD (git 模式) ==="
[ -f "$MAKEFILE" ] || { echo "ERROR: $MAKEFILE 不存在(feed 未拉取成功?)"; exit 1; }
grep -q 'BuildPackage,smartdns' "$MAKEFILE" || { echo "ERROR: 打包配方丢失 (BuildPackage,smartdns)"; exit 1; }
echo "OK: 打包配方存在"

SHA=$(lsr "$UPSTREAM" HEAD)
[ -n "$SHA" ] || { echo "ERROR: 取不到 smartdns HEAD"; exit 1; }
DATE=$(date -u +%Y-%m-%d)
NEWVER="$(date -u +%Y.%m.%d).$(echo "$SHA" | cut -c1-7)"
echo "HEAD sha = $SHA"

if grep -q '^PKG_SOURCE_PROTO:=git' "$MAKEFILE"; then
    sed -i "s|^PKG_SOURCE_URL:=.*|PKG_SOURCE_URL:=$UPSTREAM|" "$MAKEFILE"
    sed -i "s|^PKG_SOURCE_VERSION:=.*|PKG_SOURCE_VERSION:=$SHA|" "$MAKEFILE"
    sed -i "s|^PKG_SOURCE_DATE:=.*|PKG_SOURCE_DATE:=$DATE|" "$MAKEFILE"
    sed -i "s|^PKG_MIRROR_HASH:=.*|PKG_MIRROR_HASH:=skip|" "$MAKEFILE"
else
    sed -i "s|^PKG_VERSION:=.*|PKG_VERSION:=$NEWVER|" "$MAKEFILE"
    sed -i "s|^PKG_SOURCE_URL:=.*|PKG_SOURCE_PROTO:=git\nPKG_SOURCE_URL:=$UPSTREAM|" "$MAKEFILE"
    sed -i "s|^PKG_HASH:=.*|PKG_SOURCE_VERSION:=$SHA\nPKG_SOURCE_DATE:=$DATE\nPKG_MIRROR_HASH:=skip|" "$MAKEFILE"
fi
echo "--- 主程序改后的 PKG_* 行 ---"
grep -nE '^PKG_(VERSION|RELEASE|SOURCE|HASH|MIRROR)' "$MAKEFILE" || true
grep -q 'BuildPackage,smartdns-ui' "$MAKEFILE" \
    && echo "smartdns-ui: present (INCLUDE_smartdns_ui=y 可保留)" \
    || echo "WARN: 此打包未定义 smartdns-ui, 请把 .config 中 INCLUDE_smartdns_ui 改回 not set"

# ============ 2. luci-app-smartdns 界面 -> 上游最新 ============
echo "=== [2] luci-app-smartdns -> upstream $LBRANCH 最新 ==="
[ -f "$LMAKEFILE" ] || { echo "ERROR: $LMAKEFILE 不存在(feed luci 未拉取成功?)"; exit 1; }
grep -q 'PKG_NAME:=luci-app-smartdns' "$LMAKEFILE" || { echo "ERROR: 界面包配方异常"; exit 1; }
echo "OK: 界面包配方存在"

LSHA=$(lsr "$LUCI_UPSTREAM" "refs/heads/$LBRANCH")
[ -n "$LSHA" ] || { echo "ERROR: 取不到 luci-app-smartdns $LBRANCH HEAD"; exit 1; }
LDATE=$(date -u +%Y-%m-%d)
LNEWVER="$(date -u +%Y.%m.%d).$(echo "$LSHA" | cut -c1-7)"
echo "luci HEAD sha = $LSHA"

# 2a. 浅克隆上游并覆盖 feed 目录内容(luci app 目录结构=feed 结构, 覆盖安全)
TMPD=$(mktemp -d)
if git clone --depth 1 -b "$LBRANCH" "$LUCI_UPSTREAM" "$TMPD/luci" >/dev/null 2>&1; then
    rm -rf "$TMPD/luci/.git"
    cp -a "$TMPD/luci/." "$(dirname "$LMAKEFILE")/"
    echo "OK: 已用上游 $LBRANCH 最新文件覆盖 feed 目录"
else
    echo "WARN: 上游浅克隆失败, 保留 feed 自带文件(仅做下面的 PKG_SOURCE 指向切换)"
fi
rm -rf "$TMPD"

# 2b. 若其 Makefile 仍靠 PKG_SOURCE 下载源码, 同步切到同一 HEAD 的 git 模式
if grep -q '^PKG_SOURCE_PROTO:=git' "$LMAKEFILE"; then
    sed -i "s|^PKG_SOURCE_URL:=.*|PKG_SOURCE_URL:=$LUCI_UPSTREAM|" "$LMAKEFILE"
    sed -i "s|^PKG_SOURCE_VERSION:=.*|PKG_SOURCE_VERSION:=$LSHA|" "$LMAKEFILE"
    sed -i "s|^PKG_SOURCE_DATE:=.*|PKG_SOURCE_DATE:=$LDATE|" "$LMAKEFILE"
    sed -i "s|^PKG_MIRROR_HASH:=.*|PKG_MIRROR_HASH:=skip|" "$LMAKEFILE"
elif grep -q '^PKG_SOURCE_URL:=.*' "$LMAKEFILE"; then
    sed -i "s|^PKG_VERSION:=.*|PKG_VERSION:=$LNEWVER|" "$LMAKEFILE"
    sed -i "s|^PKG_SOURCE_URL:=.*|PKG_SOURCE_PROTO:=git\nPKG_SOURCE_URL:=$LUCI_UPSTREAM|" "$LMAKEFILE"
    sed -i "s|^PKG_HASH:=.*|PKG_SOURCE_VERSION:=$LSHA\nPKG_SOURCE_DATE:=$LDATE\nPKG_MIRROR_HASH:=skip|" "$LMAKEFILE"
    echo "注: 界面包由 tarball 取源切换为 git HEAD 模式"
else
    echo "注: 界面包 Makefile 无 PKG_SOURCE 行, 属\"直接取目录文件\"型, 上一步覆盖即已更新"
fi
echo "--- 界面包改后的 PKG_* 与 luci.mk 行 ---"
grep -nE '^PKG_(VERSION|RELEASE|SOURCE|HASH|MIRROR)|luci\.mk' "$LMAKEFILE" || true

echo "=== diy3 done (smartdns + luci-app-smartdns 均 HEAD 模式) ==="
exit 0
