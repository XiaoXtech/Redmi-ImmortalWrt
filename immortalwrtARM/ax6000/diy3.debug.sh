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
# SM_URL='https://github.com/smartdns/smartdns'
# HEAD=$(git ls-remote "$SM_URL" HEAD | awk '{print $1}')
# [ -n "$HEAD" ] || { echo "取 HEAD 失败"; exit 1; }

# # 只改取源方式，不改 PKG_VERSION（保留配方原命名，避免 Release 前缀劈叉）
# sed -i \
#   -e '/^PKG_SOURCE_PROTO:=/d' \
#   -e '/^PKG_SOURCE_URL:=/d' \
#   -e '/^PKG_SOURCE_VERSION:=/d' \
#   -e '/^PKG_SOURCE_DATE:=/d' \
#   -e '/^PKG_MIRROR_HASH:=/d' \
#   -e '/^PKG_BUILD_DIR:=/d' \
#   -e '/^PKG_HASH:=/d' \
#   feeds/packages/net/smartdns/Makefile

# # 在 PKG_RELEASE 行之后插入 git 取源（紧跟版本块，合法位置）
# sed -i "/^PKG_RELEASE:=/a PKG_SOURCE_PROTO:=git\nPKG_SOURCE_URL:=$SM_URL\nPKG_SOURCE_VERSION:=$HEAD\nPKG_MIRROR_HASH:=skip" \
#   feeds/packages/net/smartdns/Makefile

# # 关键：清掉旧的 dl 缓存，否则会用旧 tar 名骗过校验
# rm -f dl/smartdns-*.tar.gz

# echo "smartdns HEAD = $HEAD  (PKG_VERSION 保持配方原值)"
# grep -nE 'PKG_(VERSION|RELEASE|SOURCE|HASH|MIRROR)' feeds/packages/net/smartdns/Makefile

# # 清掉 smartdns 的旧构建产物与旧下载包，强制重新解包
# rm -rf build_dir/target-*/smartdns-*
# rm -f dl/smartdns-*.tar.gz
# rm -f staging_dir/target-*/stamp/.*smartdns*

# # ---------- [2] luci-app-smartdns -> 上游 master 最新 (宽松定位 + 原位覆盖) ----------
# L_UP='https://github.com/smartdns/luci-app-smartdns'
# LBRANCH='master'

echo "=== [2] luci-app-smartdns -> upstream $LBRANCH 最新 ==="

# 宽松定位: 目录名对得上且目录下有 Makefile 即可, 不再校验 Makefile 内容写法
LDIR=''
for d in feeds/luci/applications/luci-app-smartdns $(find feeds package -maxdepth 8 -type d -name 'luci-app-smartdns' 2>/dev/null); do
  if [ -z "$LDIR" ] && [ -f "$d/Makefile" ]; then
    LDIR="$d"
  fi
done

if [ -z "$LDIR" ]; then
  echo "WARN: 找不到任何含 Makefile 的 luci-app-smartdns 目录; 界面用 feed 默认版本编译"
  echo "=== diy3 done (界面未更新) ==="
  exit 0
fi
echo "定位到包目录: $LDIR"
echo "--- 旧 Makefile 前 15 行 (覆盖前诊断) ---"
sed -n '1,15p' "$LDIR/Makefile" || true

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
rm -rf /tmp/luci-src
echo "OK: 已用上游 master 最新文件原位覆盖 (目录位置不变, feed 符号链接不受影响)"

# 上游若用相对路径 include luci.mk, 统一改 TOPDIR 绝对形式
if grep -qE 'include[[:space:]]+\.\.' "$LDIR/Makefile"; then
  sed -i 's|include[[:space:]]\+\.\./.*luci\.mk.*|include $(TOPDIR)/feeds/luci/luci.mk|' "$LDIR/Makefile"
  echo "OK: 相对 include 已改为 TOPDIR 形式"
fi

# 若覆盖后的 Makefile 仍残留旧组织 tarball 取源行, 同步切到新组织并跳过哈希校验
if grep -qE 'pymumu/(luci-)?app-smartdns' "$LDIR/Makefile"; then
  sed -i 's@pymumu/smartdns@smartdns/smartdns@g; s@pymumu/luci-app-smartdns@smartdns/luci-app-smartdns@g' "$LDIR/Makefile"
  grep -q '^PKG_HASH:=' "$LDIR/Makefile" && sed -i 's/^PKG_HASH:=.*/PKG_HASH:=skip/' "$LDIR/Makefile"
  echo "OK: 残留旧组织地址已切换, PKG_HASH 已置 skip"
fi

# luci.mk 是否真的在 TOPDIR 形式指向的位置
if [ -f feeds/luci/luci.mk ]; then
  echo "OK: feeds/luci/luci.mk 存在, TOPDIR 形式 include 有效"
else
  echo "WARN: feeds/luci/luci.mk 不在预期位置, 若编译报 luci.mk 找不到请把本行警告贴回"
fi

echo "--- 界面包最终 Makefile (前 25 行) ---"
sed -n '1,25p' "$LDIR/Makefile" || true
echo "--- 界面包 luci.mk / PKG_* 相关行 ---"
grep -nE 'luci\.mk|^PKG_' "$LDIR/Makefile" || true
echo "=== diy3 all done ==="
