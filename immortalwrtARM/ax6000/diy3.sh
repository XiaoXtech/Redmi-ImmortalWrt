#!/bin/bash
# diy3.sh - smartdns 主程序与 luci-app-smartdns 均跟踪上游最新 HEAD
# 运行于 openwrt 源码根(脚本自动定位), 由 workflow 的 Replace 步骤在 feeds update 之后调用

set -u

retry() {
  local i
  for i in 1 2 3; do
    if "$@"; then return 0; fi
    echo "  retry $i: $*"
    sleep 3
  done
  return 1
}

# ---------- 定位 openwrt 根 ----------
if [ -d openwrt/feeds ]; then cd openwrt
elif [ -d feeds ]; then :
elif [ -d /workdir/openwrt/feeds ]; then cd /workdir/openwrt
else
  echo "ERROR: 找不到 openwrt/feeds 目录"
  exit 1
fi
echo "=== diy3 运行目录: $(pwd) ==="

# ---------- [1] smartdns 主程序 -> 上游 HEAD (git 模式) ----------
S_UP='https://github.com/smartdns/smartdns'
S_MK='feeds/packages/net/smartdns/Makefile'

echo "=== [1] smartdns -> upstream HEAD (git 模式) ==="
if [ ! -f "$S_MK" ] || ! grep -q 'BuildPackage,smartdns' "$S_MK"; then
  echo "ERROR: $S_MK 不存在或打包配方缺失"
  exit 1
fi

SD_HEAD=$(retry git ls-remote "$S_UP" HEAD | awk '{print $1}')
if [ -z "${SD_HEAD:-}" ]; then
  echo "WARN: 未取到主程序 HEAD sha, 本次主程序使用 feed 默认版本"
else
  NEWVER="$(date +%Y.%m.%d).$(printf %.7s "$SD_HEAD")"
  DDATE="$(date +%F)"
  awk -v sha="$SD_HEAD" -v ver="$NEWVER" -v ddate="$DDATE" -v up="$S_UP" '
    /^PKG_VERSION:=/        { print "PKG_VERSION:=" ver; next }
    /^PKG_SOURCE_URL:=/     { print "PKG_SOURCE_PROTO:=git"; print "PKG_SOURCE_URL:=" up; next }
    /^PKG_HASH:=/           { print "PKG_SOURCE_VERSION:=" sha; print "PKG_SOURCE_DATE:=" ddate; print "PKG_MIRROR_HASH:=skip"; next }
    /^PKG_SOURCE_VERSION:=/ { print "PKG_SOURCE_VERSION:=" sha; next }
    /^PKG_MIRROR_HASH:=/    { print "PKG_MIRROR_HASH:=skip"; next }
    { print }
  ' "$S_MK" > "$S_MK.new" && mv "$S_MK.new" "$S_MK"
  grep -q '^PKG_MIRROR_HASH:=' "$S_MK" || echo 'PKG_MIRROR_HASH:=skip' >> "$S_MK"
  echo "OK: HEAD sha = $SD_HEAD"
fi
echo "--- 主程序改后的 PKG_* 行 ---"
grep -nE '^PKG_(VERSION|RELEASE|SOURCE|HASH|MIRROR)' "$S_MK" || true
grep -q 'BuildPackage,smartdns-ui' "$S_MK" \
  && echo "smartdns-ui: present (INCLUDE_smartdns_ui=y 可保留)" \
  || echo "WARN: 未见 smartdns-ui 子包"

# ---------- [2] luci-app-smartdns -> 上游 master 最新 (自动发现目录 + 覆盖) ----------
L_UP='https://github.com/smartdns/luci-app-smartdns'
LBRANCH='master'

echo "=== [2] luci-app-smartdns -> upstream $LBRANCH 最新 ==="
FOUND="$(find feeds package -maxdepth 8 -type d -name 'luci-app-smartdns' 2>/dev/null)"
echo "--- 找到的候选目录 ---"
echo "${FOUND:-<none>}"

LDIR=""
for d in $FOUND; do
  if [ -f "$d/Makefile" ] && grep -q 'PKG_NAME:=luci-app-smartdns' "$d/Makefile"; then
    LDIR="$d"
    break
  fi
done

if [ -z "$LDIR" ]; then
  echo "WARN: 未定位到 luci-app-smartdns 包目录; 本次跳过, 界面用 feed 默认版本编译"
  echo "      请把上面'找到的候选目录'输出贴回来以便定位"
  echo "=== diy3 done (界面未更新) ==="
  exit 0
fi
echo "定位到包目录: $LDIR"

rm -rf /tmp/luci-src
if ! retry git clone --depth 1 -b "$LBRANCH" "$L_UP" /tmp/luci-src; then
  echo "WARN: 上游 clone 失败, 本次跳过界面更新"
  echo "=== diy3 done (界面未更新) ==="
  exit 0
fi
L_HEAD=$(git -C /tmp/luci-src rev-parse HEAD)
echo "上游 $LBRANCH HEAD = $L_HEAD"

rm -rf /tmp/luci-src/.git
find "$LDIR" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
cp -a /tmp/luci-src/. "$LDIR"/
echo "OK: 已用上游 master 最新文件原位覆盖 (目录位置不变, feed 符号链接不受影响)"

# 上游若用相对路径 include luci.mk, 在 feed 目录深度下可能失效, 统一改 TOPDIR 绝对形式
if grep -qE '^include[[:space:]]+\.\.' "$LDIR/Makefile"; then
  sed -i 's|^include[[:space:]]\+\.\./.*luci\.mk.*|include $(TOPDIR)/feeds/luci/luci.mk|' "$LDIR/Makefile"
  echo "OK: 相对 include 已改为 TOPDIR 形式"
fi

if grep -q 'BuildPackage' "$LDIR/Makefile"; then
  echo "OK: 界面包打包配方完整"
else
  echo "WARN: 覆盖后 Makefile 未见 BuildPackage 行, 请核对下方输出"
fi
echo "--- 界面包最终 Makefile (前 25 行) ---"
sed -n '1,25p' "$LDIR/Makefile"
echo "--- luci.mk / BuildPackage 相关行 ---"
grep -nE 'luci\.mk|BuildPackage' "$LDIR/Makefile" || true
echo "=== diy3 all done ==="
