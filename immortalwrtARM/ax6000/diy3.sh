#!/bin/bash
# diy3.sh  (OpenWrt: 运行于 ./scripts/feeds update -a 之后、./scripts/feeds install -a 之前)
# 目的: 保留官方 smartdns 打包 Makefile(含 BuildPackage,smartdns 与 BuildPackage,smartdns-ui),
#       仅把它拉取源码的版本/源地址指向"上游最新", 从而编入最新 smartdns 代码。
# 红线: 绝不 rm -rf 整个目录, 绝不把上游仓库整目录 clone 进来覆盖,
#       否则会丢失 OpenWrt 打包配方 -> smartdns 不再注册进 Kconfig -> package/install Error 4。

set -e

SMARTDNS_DIR="feeds/packages/net/smartdns"
# 仓库已迁移到 smartdns 组织名下(github.com/pymumu/smartdns 会 301 跳转, 但直接用新地址最稳)
UPSTREAM="https://github.com/smartdns/smartdns.git"

echo "=== diy3: bump smartdns to upstream latest (keep packaging recipe) ==="

if [ ! -f "$SMARTDNS_DIR/Makefile" ]; then
  echo "ERROR: $SMARTDNS_DIR/Makefile 不存在(feed 未拉取成功?)"
  exit 1
fi

# 0) 先确认打包配方完好, 一旦丢失立刻报错终止
grep -q 'BuildPackage,smartdns' "$SMARTDNS_DIR/Makefile" || { echo "ERROR: BuildPackage,smartdns 丢失!"; exit 1; }

# 1) 把打包 Makefile 里的源码地址也指向新仓库(旧地址能 301 跳转, 但显式改更稳)
sed -i "s@https://github.com/pymumu/smartdns@https://github.com/smartdns/smartdns@g" "$SMARTDNS_DIR/Makefile"

# 2) 取上游最新 release tag 与默认分支 HEAD 的 commit(秒级, 无需 clone)
NEW_TAG=$(git ls-remote --tags --refs --sort=-v:refname "$UPSTREAM" 2>/dev/null | head -n1 | sed 's@.*/@@' || true)
NEW_COMMIT=$(git ls-remote "$UPSTREAM" HEAD 2>/dev/null | awk '{print $1}' || true)
echo "upstream latest tag   : ${NEW_TAG:-<none>}"
echo "upstream HEAD commit  : ${NEW_COMMIT:-<none>}"

# 3) 双模式兼容 bump: git 源码用 PKG_SOURCE_VERSION, tarball 源码用 PKG_VERSION+PKG_HASH
if [ -n "$NEW_COMMIT" ]; then
  sed -i "s@^PKG_SOURCE_VERSION.*@PKG_SOURCE_VERSION:=${NEW_COMMIT}@" "$SMARTDNS_DIR/Makefile"
  sed -i "s@^PKG_MIRROR_HASH.*@PKG_MIRROR_HASH:=skip@" "$SMARTDNS_DIR/Makefile"
fi
if [ -n "$NEW_TAG" ]; then
  sed -i "s@^PKG_VERSION.*@PKG_VERSION:=${NEW_TAG}@" "$SMARTDNS_DIR/Makefile"
  sed -i "s@^PKG_VERSION_MAJOR.*@#&@" "$SMARTDNS_DIR/Makefile" || true
  sed -i "s@^PKG_HASH.*@PKG_HASH:=skip@" "$SMARTDNS_DIR/Makefile"
fi

# 4) 打印实际的源码来源变量, 便于核对
echo "--- current PKG_* source lines after patch ---"
grep -nE '^PKG_(SOURCE|SOURCE_VERSION|SOURCE_DATE|SOURCE_URL|SOURCE_TYPE|VERSION|HASH|MIRROR_HASH)' "$SMARTDNS_DIR/Makefile" || echo "(no PKG_* source line matched -> 非常规变量, 把原始行贴出来)"

# 5) 校验 UI 子包仍在
if grep -q 'BuildPackage,smartdns-ui' "$SMARTDNS_DIR/Makefile"; then
  echo "OK: BuildPackage,smartdns-ui 仍在 -> 可在 .config 开 INCLUDE_smartdns_ui"
else
  echo "WARN: 该 feed 版本没有 smartdns-ui 子包, 若开 INCLUDE_smartdns_ui 会 no such package"
fi

# 6) (可选) 若也想把 luci-app-smartdns 拉最新, 取消下面注释。
#    注意: 同样绝不整仓 clone; 只 bump 它打包 Makefile 里的源码版本。
LUCI_SMARTDNS="feeds/luci/applications/luci-app-smartdns"
LUCI_UPSTREAM="https://github.com/smartdns/luci-app-smartdns.git"
if [ -f "$LUCI_SMARTDNS/Makefile" ]; then
  LC=$(git ls-remote "$LUCI_UPSTREAM" HEAD 2>/dev/null | awk '{print $1}')
  sed -i "s@https://github.com/pymumu/luci-app-smartdns@https://github.com/smartdns/luci-app-smartdns@g" "$LUCI_SMARTDNS/Makefile"
  [ -n "$LC" ] && sed -i "s@^PKG_SOURCE_VERSION.*@PKG_SOURCE_VERSION:=${LC}@" "$LUCI_SMARTDNS/Makefile" && \
               sed -i "s@^PKG_MIRROR_HASH.*@PKG_MIRROR_HASH:=skip@" "$LUCI_SMARTDNS/Makefile"
  echo "luci-app-smartdns bumped to ${LC:-<none>}"
fi

echo "=== diy3 done ==="
