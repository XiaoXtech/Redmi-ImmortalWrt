#!/bin/bash
# ============================================================
# diy3.sh - smartdns 相关调整
# 运行位置：feeds update -a 之后、feeds install -a 之前
# 运行目录：openwrt/（由 workflow 步骤中的 `cd openwrt` 保证）
# 说明：本脚本不修改 .config，ui 开关已写入 $CONFIG_FILE
# ============================================================
set -e

# ------------------------------------------------------------
# [1] smartdns 主程序：使用官方 48.5 配方，git 取源段已停用
# ------------------------------------------------------------
# 停用原因（2026-12-31 诊断结论）：
#   1) 官方 feeds/packages/net/smartdns 配方自带完整 smartdns-ui 子包
#      （PKG_BUILD_DEPENDS 含 node/host、rust-bindgen/host，
#        从 plugin/smartdns-ui 编出 libsmartdns_ui.so），
#      无需换源即可获得 WebUI。
#   2) 原 sed 手术删掉了 PKG_BUILD_DIR 等变量，而官方 tar 顶层目录是
#      smartdns-Release48.5，映射被削掉后 build_dir 解不出源码，
#      导致 make -C .../smartdns-48.5/src 报 No such file or directory。
#   3) 追浮动 HEAD 会让 PKG_SOURCE_VERSION 漂移，构建不可复现。
# 结论：主程序完全交给官方 48.5 配方，本段不再执行任何换源操作。
echo "[diy3][1] smartdns 主程序使用官方配方,git 取源段已停用"

# ------------------------------------------------------------
# [2] luci-app-smartdns：用上游仓库覆盖 feeds 内界面包
#     仓库：https://github.com/smartdns/luci-app-smartdns
#     在 update 之后、install 之前执行，
#     随后 feeds install -a 会 symlink 到覆盖后的目录。
# ------------------------------------------------------------
LUCI_REPO="https://github.com/smartdns/luci-app-smartdns"
LUCI_REF="master"        # 建议改成与主程序 48.5 匹配的 tag，见下方注释
LUCI_DEST="feeds/luci/applications/luci-app-smartdns"
TMP_LUCI="$(mktemp -d)"

# 查 tag 的方法（本地跑一次即可）：
#   git ls-remote --tags --refs https://github.com/smartdns/luci-app-smartdns | tail -20
# 看到形如 Release48.5 / v48.5 的 tag 后，把上面 LUCI_REF 改成该 tag。

echo "[diy3][2] 克隆上游 luci-app-smartdns (${LUCI_REF}) ..."
git clone --depth 1 --branch "$LUCI_REF" "$LUCI_REPO" "$TMP_LUCI"

# 用 git archive 导出（不带 .git），彻底替换 feeds 内原包
rm -rf "$LUCI_DEST"
mkdir -p "$LUCI_DEST"
git -C "$TMP_LUCI" archive HEAD | tar -x -C "$LUCI_DEST"
rm -rf "$TMP_LUCI"

# 覆盖后校验：根目录必须存在 Makefile，否则说明仓库结构不是"根即包"
if [ ! -f "$LUCI_DEST/Makefile" ]; then
    echo "[diy3][2] 覆盖失败：$LUCI_DEST 下无 Makefile"
    exit 1
fi
echo "[diy3][2] 已用上游 luci-app-smartdns 覆盖界面包"

# ------------------------------------------------------------
# [3] 清理前几轮 git 取源留下的脏缓存
#     glob 版，兼容 smartdns-48.5 / smartdns-Release48.5 两种命名
# ------------------------------------------------------------
rm -rf build_dir/target-*/smartdns-* 2>/dev/null || true
rm -f  dl/smartdns-*.tar.gz 2>/dev/null || true
rm -f  staging_dir/target-*/stamp/.*smartdns* 2>/dev/null || true
echo "[diy3][3] 已清理 smartdns 相关 build_dir / dl / stamp"

echo "[diy3] 完成"
