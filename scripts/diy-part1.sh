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

echo "diy-part1.sh 完成（QModem feed + rust 修复；无 SSR Plus / OpenClash）"
