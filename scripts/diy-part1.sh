#!/bin/bash
# ================================================
# diy-part1.sh —— 拉取可选包源码到 package/custom
# 运行目录：上游源码根目录；时机：feeds install 之后、加载 .config 之前
#
# 2026-12-19 起：PassWall / OpenClash 已整体移除，不再从第三方仓库拉界面；
# HomeProxy、sing-box、zerotier、ksmbd、vsftpd 等都来自上游官方
# packages / luci feed，无需额外 src-git，也不需要本地 feed。
#
# 本脚本现在只做两件事：
#   1) QModem 多包仓库整仓拉取（application/qmodem 子目录结构，需本地 feed 索引）
#   2) 修正 rust Makefile 的 LLVM CI 下载参数（上游 commit 的 CI 产物已 404）
# ================================================

set -u

PKG_DIR="package/custom"
mkdir -p "$PKG_DIR"

# ---- 第三方插件列表（当前为空：代理只用官方 feed 的 HomeProxy）----
PLUGINS="
"

clone() {
  local url="$1" dir="$2" br="$3"
  if [ -n "$br" ]; then
    git clone --depth 1 -b "$br" "$url" "$dir" >/dev/null 2>&1
  else
    git clone --depth 1 "$url" "$dir" >/dev/null 2>&1
  fi
}

add_plugin() {
  local name="$1" url="$2" br="$3" sub="$4"

  if find package -maxdepth 5 -type d -name "$name" 2>/dev/null | grep -q .; then
    echo "跳过 $name：源码树已存在同名包"
    return 0
  fi

  local tmp src=""
  tmp="$(mktemp -d)/src"
  if ! clone "$url" "$tmp" "$br"; then
    echo "::warning::$name 拉取失败，跳过"
    return 0
  fi

  if [ -n "$sub" ] && [ -f "$tmp/$sub/Makefile" ]; then
    src="$tmp/$sub"
  elif [ -f "$tmp/$name/Makefile" ]; then
    src="$tmp/$name"
  elif [ -f "$tmp/Makefile" ]; then
    src="$tmp"
  fi

  if [ -z "$src" ]; then
    echo "::warning::$name 未找到 Makefile，跳过"
    return 0
  fi

  rm -rf "$PKG_DIR/$name"
  cp -r "$src" "$PKG_DIR/$name"
  echo "✅ $name -> $PKG_DIR/$name"
}

while IFS='|' read -r name url br sub; do
  [ -z "$name" ] && continue
  add_plugin "$name" "$url" "$br" "$sub"
done <<EOF
$PLUGINS
EOF

# ---- luci-app-UUGameAcc（网易 UU 加速器）：从 kenzok8/small-package 稀疏拉单包 ----
# 该仓库极大（1000+ 个包、含预编译二进制），只用 sparse-checkout 取一个目录
UU_DIR="$PKG_DIR/luci-app-UUGameAcc"
if [ ! -f "$UU_DIR/Makefile" ]; then
  rm -rf "$UU_DIR"
  TMPUU="$(mktemp -d)/uu"
  if git clone --depth 1 --filter=blob:none --sparse -b main \
       https://github.com/kenzok8/small-package.git "$TMPUU" >/dev/null 2>&1 \
     && ( cd "$TMPUU" && git sparse-checkout set luci-app-UUGameAcc >/dev/null 2>&1 ); then
    if [ -f "$TMPUU/luci-app-UUGameAcc/Makefile" ]; then
      cp -r "$TMPUU/luci-app-UUGameAcc" "$UU_DIR"
      # (1) 原包 postinst 用 $(uname -m) 选二进制，构建机上会取到 x86_64，
      #     这里直接写死目标架构 aarch64
      sed -i 's/\$(uname -m)/aarch64/' "$UU_DIR/root/files/uuplugin.sh"
      # (2) 原包没声明 host 构建依赖，po2lmo 可能尚未生成，补一条
      grep -q 'PKG_BUILD_DEPENDS:=' "$UU_DIR/Makefile" || \
        sed -i '/^PKG_MAINTAINER/a PKG_BUILD_DEPENDS:=luci-base/host' "$UU_DIR/Makefile"
      echo "✅ luci-app-UUGameAcc -> $UU_DIR（架构已写死 aarch64）"
    else
      echo "::warning::UUGameAcc 稀疏拉取后未见 Makefile，跳过"
    fi
  else
    echo "::warning::UUGameAcc 拉取失败，跳过"
  fi
else
  echo "跳过 UUGameAcc：已存在"
fi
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
# ImmortalWrt packages feed (7a34fbb) 的 rust 1.96.1 Makefile 使用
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

echo "diy-part1.sh 完成（UUGameAcc + QModem + rust 修复）"
