#!/bin/bash
# diy3.sh - smartdns 相关调整
# 运行时机：feeds install 之后、make defconfig 之前
set -e

cd "$(dirname "$0")/.."   # 若你原本就在 openwrt 目录下调用，可删掉这行

# ============================================================
# [1] smartdns 主程序：改用上游 git 取源  ——  已停用
# ------------------------------------------------------------
# 停用原因（2026-12-31 诊断结论）：
#   1) 官方 feeds/packages/net/smartdns 配方自带完整 smartdns-ui 子包
#      （PKG_BUILD_DEPENDS 含 node/host、rust-bindgen/host，
#        从 plugin/smartdns-ui 编出 libsmartdns_ui.so），
#      无需换源即可获得 WebUI。
#   2) 原 sed 手术删掉了 PKG_BUILD_DIR 等变量，而官方 tar 顶层目录是
#      smartdns-Release48.5，映射被削掉后 build_dir 解不出源码，
#      导致 make -C .../smartdns-48.5/src 报 No such file or directory。
#   3) 追浮动 HEAD 会让 PKG_SOURCE_VERSION 漂移（29493df -> f63f22d），
#      构建不可复现。
# 结论：主程序完全交给官方 48.5 配方，本段不再执行。
# ============================================================
# cat > /dev/null <<'DISABLED_SMARTDNS_GIT_SOURCE'
# rm -rf feeds/packages/net/smartdns
# git clone --depth 1 https://github.com/smartdns/smartdns feeds/packages/net/smartdns
# sed -i '/PKG_SOURCE_VERSION/d; /PKG_HASH/d; /PKG_BUILD_DIR/d' feeds/packages/net/smartdns/Makefile
# DISABLED_SMARTDNS_GIT_SOURCE
echo "[diy3][1] smartdns 主程序使用官方配方，git 取源段已停用"

# ============================================================
# [2] luci-app-smartdns：使用上游界面文件覆盖  ——  保留
#     （此段已验证成功，保持原样）
# ============================================================
### >>> 保留你已验证的第 [2] 段 <<< ###
# 例如：clone 上游 luci-app-smartdns 到临时目录，
#       把文件原位覆盖进 feeds/luci/applications/luci-app-smartdns/
### >>> 第 [2] 段结束 <<< ###

# ============================================================
# [3] 开启 WebUI（smartdns-ui）
# ------------------------------------------------------------
# 官方配方里 ui 是独立子包，由界面包的 INCLUDE 开关带出：
#   feeds/luci/applications/luci-app-smartdns/Makefile:
#     +PACKAGE_$(PKG_NAME)_INCLUDE_smartdns_ui:smartdns-ui
#     config PACKAGE_$(PKG_NAME)_INCLUDE_smartdns_ui  bool "Include smartdns-ui"
# 这里写一份 .config 片段，随后 make defconfig 会沿用这些取值。
# 注意：启用后编译会串起 node/host 与 rust-bindgen/host，耗时明显变长。
# ============================================================
touch .config
cat >> .config <<'UI_CONFIG'
CONFIG_PACKAGE_luci-app-smartdns=y
CONFIG_PACKAGE_luci-app-smartdns_INCLUDE_smartdns_ui=y
CONFIG_PACKAGE_smartdns-ui=y
UI_CONFIG
echo "[diy3][3] 已写入 ui 开关：INCLUDE_smartdns_ui / smartdns-ui"

# ============================================================
# [4] 清理前几轮 git 取源留下的脏缓存
#     （glob 版，顺带清掉 smartdns-48.5 / smartdns-Release48.5 两种命名）
# ============================================================
rm -rf build_dir/target-*/smartdns-* 2>/dev/null || true
rm -f  dl/smartdns-*.tar.gz 2>/dev/null || true
rm -f  staging_dir/target-*/stamp/.*smartdns* 2>/dev/null || true
echo "[diy3][4] 已清理 smartdns 相关 build_dir / dl / stamp"

echo "[diy3] 完成"
