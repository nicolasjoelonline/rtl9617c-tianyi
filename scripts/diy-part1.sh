#!/bin/bash
# ================================================
# diy-part1.sh —— 拉取 QModem 源码 + 修正上游 Rust 构建
# 运行目录：上游源码根目录；时机：feeds install 之后、加载 .config 之前
#
# 2026-12-29：本仓库不再使用 SSR Plus / OpenClash，
#             因此不再从 fw876/helloworld 与 vernesong/OpenClash 拉源码，
#             减少索引冲突与无谓的克隆/编译时间。
# ================================================

set -u

PKG_DIR="package/custom"
mkdir -p "$PKG_DIR"

# ---- QModem：整个仓库作为 feed 拉取（多包子目录结构）----
QMODEM_DIR="$PKG_DIR/qmodem-feed"
if [ ! -d "$QMODEM_DIR/application/qmodem" ]; then
  rm -rf "$QMODEM_DIR"
  if git clone --depth 1 -b main https://github.com/FUjr/QModem.git "$QMODEM_DIR" >/dev/null 2>&1; then
    echo "✅ qmodem feed -> $QMODEM_DIR"
  else
    echo "::warning::QModem 拉取失败，跳过"
  fi
else
  echo "跳过 qmodem：已存在"
fi

# ---- rust host 构建修复 ----
# ImmortalWrt packages feed 的 rust Makefile 使用
# --set=llvm.download-ci-llvm=true，会从 ci-artifacts.rust-lang.org 下载
# 预编译 LLVM；该 commit 的 CI 产物已被清理，返回 404 导致编译失败。
# OpenWrt 官方已改为 false（本地从源码构建 LLVM），这里同步该修复。
RUST_MK="feeds/packages/lang/rust/Makefile"
if [ -f "$RUST_MK" ]; then
  if grep -q 'llvm.download-ci-llvm=true' "$RUST_MK"; then
    sed -i 's/llvm\.download-ci-llvm=true/llvm.download-ci-llvm=false/' "$RUST_MK"
    echo "✅ rust Makefile 已修正：download-ci-llvm=true -> false（避免 CI 产物 404）"
  else
    echo "rust Makefile 无需修正（已是 false 或字段不存在）"
  fi
else
  echo "::warning::未找到 $RUST_MK，跳过 rust 修复"
fi

# ---- Rust 离线 crates 修复 ----
# 上游 include/rust-package.mk 强制 cargo --offline；
# 编译不带 vendor 的 Rust 包会报 crates.io 索引缺失，这里去掉全局 --offline。
RUST_PKG_MK="include/rust-package.mk"
if [ -f "$RUST_PKG_MK" ] && grep -q 'CARGO_PKG_ARGS = $(if $(PKG_SKIP_DOWNLOAD),,--offline)' "$RUST_PKG_MK"; then
  sed -i 's|CARGO_PKG_ARGS = $(if $(PKG_SKIP_DOWNLOAD),,--offline)|CARGO_PKG_ARGS =|' "$RUST_PKG_MK"
  echo "✅ rust-package.mk 已去掉全局 --offline（允许在线拉取 crates.io 依赖）"
else
  echo "::warning::未找到 rust-package.mk 的 --offline 定义，跳过 Rust 修复"
fi

# ---- MaoFan（猫点饭）主题与家庭网络仪表盘 v1.3.6 ----
# 三件套均为架构无关纯文件包（PKGARCH:=all），依赖 luci-base / ucode /
# rpcd 已在固件中；maofan-stun 为预编译 aarch64 二进制，静态固化进
# maofan-data，NAT 类型检测开箱即用，无需开机在线下载。
MAOFAN_VER="v1.3.6"
MAOFAN_TMP="$(mktemp -d)/maofan"
if git clone --depth 1 -b "$MAOFAN_VER" https://github.com/huladabang/luci-theme-maofan.git "$MAOFAN_TMP" >/dev/null 2>&1; then
  for pkg in luci-theme-maofan luci-app-maofan maofan-data; do
    if [ -f "$MAOFAN_TMP/packages/$pkg/Makefile" ]; then
      rm -rf "package/feeds"/*/"$pkg" 2>/dev/null || true
      rm -rf "$PKG_DIR/$pkg"
      cp -r "$MAOFAN_TMP/packages/$pkg" "$PKG_DIR/$pkg"
      echo "✅ $pkg -> $PKG_DIR/$pkg ($MAOFAN_VER)"
    else
      echo "::warning::MaoFan 缺少包目录 $pkg"
    fi
  done
  STUN="$PKG_DIR/maofan-data/root/usr/libexec/maofan-stun"
  if curl -fsSL --retry 3 "https://github.com/huladabang/luci-theme-maofan/releases/download/$MAOFAN_VER/maofan-stun-linux-arm64" -o "$STUN" 2>/dev/null; then
    chmod 0755 "$STUN"
    echo "✅ maofan-stun (aarch64) 已静态固化"
  else
    echo "::warning::maofan-stun 下载失败，将回退 ucode-mod-socket 实现"
  fi
  rm -rf "$MAOFAN_TMP"
else
  echo "::warning::MaoFan $MAOFAN_VER 拉取失败，跳过"
fi

echo "diy-part1.sh 完成（QModem feed + MaoFan 主题 + rust 修复；无 SSR Plus / OpenClash）"
