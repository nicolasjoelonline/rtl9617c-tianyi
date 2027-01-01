#!/usr/bin/env bash
# Run make defconfig once, then verify target/subtarget/profile selection
# and that the requested plugin set really landed in the final .config.
set -euo pipefail

SRC="${1:-$(pwd)}"
cd "$SRC"

make defconfig

grep -q '^CONFIG_TARGET_taurus=y' .config || {
  echo "::error::目标平台未选中 CONFIG_TARGET_taurus"; exit 1; }
grep -q '^CONFIG_TARGET_taurus_generic=y' .config || {
  echo "::error::Subtarget 未选中 CONFIG_TARGET_taurus_generic"; exit 1; }

N=$(grep -c '^CONFIG_TARGET_taurus_generic_DEVICE_.*=y' .config || true)
if [ "$N" -ne 1 ]; then
  echo "::error::应只选中 1 个机型，实际 $N 个"
  grep '^CONFIG_TARGET_taurus_generic_DEVICE_' .config || true
  exit 1
fi

echo "配置校验通过: $(grep '^CONFIG_TARGET_taurus_generic_DEVICE_.*=y' .config)"

# ---- 代理：HomeProxy 界面 + sing-box 核心必须一起进固件 ----
grep -q '^CONFIG_PACKAGE_luci-app-homeproxy=y' .config && \
  echo "HomeProxy 界面校验通过" || \
  echo "::warning::luci-app-homeproxy 未启用（检查 luci feed）"
grep -q '^CONFIG_PACKAGE_sing-box=y' .config && \
  echo "sing-box 核心校验通过" || \
  echo "::warning::sing-box 核心未启用（HomeProxy 无法启动）"
grep -q '^CONFIG_PACKAGE_kmod-nft-tproxy=y' .config || \
  echo "::warning::kmod-nft-tproxy 未启用（HomeProxy 透明代理不可用）"
grep -q '^CONFIG_PACKAGE_ucode-mod-digest=y' .config || \
  echo "::warning::ucode-mod-digest 未启用（HomeProxy 规则功能异常）"

# ---- 已移除的代理方案：若又被选中说明配置回退 ----
for p in luci-app-passwall luci-app-ssr-plus luci-app-openclash xray-core \
         luci-app-nikki mihomo mihomo-meta shadowsocks-rust-sslocal; do
  if grep -q "^CONFIG_PACKAGE_${p}=y" .config; then
    echo "::warning::${p} 仍被选中（应已移除）"
  fi
done

# ---- DDNS：标准 ddns-scripts ----
for p in luci-app-ddns ddns-scripts; do
  grep -q "^CONFIG_PACKAGE_${p}=y" .config || \
    echo "::warning::${p} 未启用（检查 feed 索引与包名）"
done
for p in luci-app-ddns-go ddns-go luci-app-ddnsto ddnsto; do
  if grep -q "^CONFIG_PACKAGE_${p}=y" .config; then
    echo "::warning::${p} 仍被选中（应已移除）"
  fi
done

# ---- 远程组网：Tailscale 替代 ZeroTier ----
grep -q '^CONFIG_PACKAGE_tailscale=y' .config && \
  echo "Tailscale 核心校验通过" || \
  echo "::warning::tailscale 未启用（检查 packages feed 的 net/tailscale）"
grep -q '^CONFIG_PACKAGE_luci-app-tailscale-community=y' .config && \
  echo "Tailscale 界面校验通过" || \
  echo "::warning::luci-app-tailscale-community 未启用（检查 luci feed）"
grep -q '^CONFIG_PACKAGE_kmod-tun=y' .config || \
  echo "::warning::kmod-tun 未启用（Tailscale 需要 TUN 设备）"
for p in zerotier luci-app-zerotier; do
  if grep -q "^CONFIG_PACKAGE_${p}=y" .config; then
    echo "::warning::${p} 仍被选中（已用 Tailscale 替代）"
  fi
done

# ---- 天邑专用：FTTR 面板 ----
grep -q "^CONFIG_PACKAGE_luci-app-fttr=y" .config || \
  echo "::warning::luci-app-fttr 未启用"

# ---- 专用界面插件 + FXS 底层依赖 ----
for p in luci-app-rtl9617c-pe luci-app-rtl9617c-pon luci-app-rtl9617c-fxs \
         kmod-rtl9617c-fxs rtl9617c-fxs-tools kmod-sound-core; do
  grep -q "^CONFIG_PACKAGE_${p}=y" .config || \
    echo "::warning::${p} 未在最终 .config 中启用（依赖不满足或 feed 未索引）"
done

# ---- 简体中文 ----
grep -q "^CONFIG_LUCI_LANG_zh_Hans=y" .config || \
  echo "::warning::简体中文语言未启用（缺少 CONFIG_LUCI_LANG_zh_Hans=y）"
grep -q 'luci-i18n-base-zh-cn' .config && \
  echo "简体中文语言包校验通过：base-zh-cn 已在 .config" || \
  echo "::warning::luci-i18n-base-zh-cn 未进入 .config"

# ---- QoS v2 面板与 DPI 引擎 ----
for p in luci-app-rtl9617c-qos-v2; do
  grep -q "^CONFIG_PACKAGE_${p}=y" .config || \
    echo "::warning::${p} 未启用（检查作者 feed 是否索引）"
done
grep -q "^CONFIG_PACKAGE_luci-app-rtl9617c-qos-v2_WITH_DPI=y" .config || \
  echo "::warning::QoS DPI 引擎未启用"

# ============================================================
# 本轮插件清单校验（缺失只告警，不 fail）
# ============================================================
for p in tailscale luci-app-tailscale-community ip-full \
         luci-app-upnp \
         xupnpd \
         luci-app-arpbind \
         msd_lite luci-app-msd_lite \
         luci-app-ksmbd ksmbd-server \
         luci-app-vsftpd vsftpd \
         luci-app-diskman luci-app-filebrowser filebrowser \
         vlmcsd luci-app-vlmcsd \
         kmod-usb-storage kmod-fs-ext4 block-mount \
         luci-app-autoreboot umdns etherwake luci-app-wol; do
  grep -q "^CONFIG_PACKAGE_${p}=y" .config || \
    echo "::warning::${p} 未启用（检查包名或 feed 是否索引）"
done

# samba4 已由 ksmbd 取代
for p in luci-app-samba4 samba4-server; do
  if grep -q "^CONFIG_PACKAGE_${p}=y" .config; then
    echo "::warning::${p} 仍被选中（SMB 已改用 ksmbd，绑 445 会冲突）"
  fi
done

# 确认 autocore 已启用
grep -q '^CONFIG_PACKAGE_autocore=y' .config || \
  echo "::warning::autocore 未启用（概览页将不显示 CPU 频率/温度）"

# 不存在/不需要的包：若又被选中说明配置回退
for p in luci-app-usb-printer p910nd kmod-usb-printer arpbind luci-app-xupnpd \
         luci-app-umdns uugamebooster luci-app-uugamebooster luci-app-filetransfer wol \
         luci-app-UUGameAcc; do
  if grep -q "^CONFIG_PACKAGE_${p}=y" .config; then
    echo "::warning::${p} 仍被选中（该包不存在或本轮已移除）"
  fi
done

# 确认 MaoFan 主题与仪表盘组件已启用
for p in luci-theme-maofan luci-app-maofan maofan-data nlbwmon; do
  grep -q "^CONFIG_PACKAGE_${p}=y" .config || \
    echo "::warning::MaoFan 组件 ${p} 未启用"
done
