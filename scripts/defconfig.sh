#!/usr/bin/env bash
# Run make defconfig once, then verify target/subtarget/profile selection
# and that proxy plugin cores are NOT selected (user downloads them himself).
set -euo pipefail

SRC="${1:-$(pwd)}"
cd "$SRC"

make defconfig

grep -q '^CONFIG_TARGET_rtl9617c=y' .config || {
  echo "::error::目标平台未选中 CONFIG_TARGET_rtl9617c"; exit 1; }
grep -q '^CONFIG_TARGET_rtl9617c_generic=y' .config || {
  echo "::error::Subtarget 未选中 CONFIG_TARGET_rtl9617c_generic"; exit 1; }

N=$(grep -c '^CONFIG_TARGET_rtl9617c_generic_DEVICE_.*=y' .config || true)
if [ "$N" -ne 1 ]; then
  echo "::error::应只选中 1 个机型，实际 $N 个"
  grep '^CONFIG_TARGET_rtl9617c_generic_DEVICE_' .config || true
  exit 1
fi

echo "配置校验通过: $(grep '^CONFIG_TARGET_rtl9617c_generic_DEVICE_.*=y' .config)"

# ---- 代理核心检查：这些不该被编进固件，体积大头 ----
# luci-app-openclash 只装界面，clash 核心本来就不在固件里
# passwall 的 INCLUDE_* 若被打开会带入 xray/sing-box 等核心，这里强制校验
CORE_SYMS=(
  "PACKAGE_luci-app-passwall_INCLUDE_Xray"
  "PACKAGE_luci-app-passwall_INCLUDE_SingBox"
  "PACKAGE_luci-app-passwall_INCLUDE_Shadowsocks_Rust_Client"
  "PACKAGE_luci-app-passwall_INCLUDE_ShadowsocksR_Libev_Client"
  "PACKAGE_luci-app-passwall_INCLUDE_V2ray_Plugin"
  "PACKAGE_luci-app-passwall_INCLUDE_Simple_Obfs"
  "PACKAGE_luci-app-passwall_INCLUDE_Geoview"
  "PACKAGE_luci-app-passwall_INCLUDE_SmartDNS"
  "PACKAGE_luci-app-passwall_INCLUDE_Haproxy"
)
BAD=""
for s in "${CORE_SYMS[@]}"; do
  if grep -q "^CONFIG_${s}=y" .config; then
    BAD="${BAD} ${s}"
  fi
done
if [ -n "$BAD" ]; then
  echo "::warning::以下 PassWall 核心被意外选中（会增大固件）:${BAD}"
  echo "::warning::如需精简，请确认 configs/common.config 中对应 INCLUDE_*=n"
else
  echo "代理核心校验通过：passwall/openclash 均未编译核心（用户自行下载）"
fi

# 确认两个界面包本身已启用
grep -q '^CONFIG_PACKAGE_luci-app-passwall=y' .config || \
  echo "::warning::luci-app-passwall 界面未启用"
grep -q '^CONFIG_PACKAGE_luci-app-openclash=y' .config || \
  echo "::warning::luci-app-openclash 界面未启用"
# ---- RTL9617C 全栈界面包校验 ----
# 这些包决定后台有没有 ONU / PE / 硬件流控 / FTTR 菜单。
# feed 未装好或包名变更时，defconfig 会把对应 CONFIG 静默丢弃，
# 编出来的固件就是“只有驱动没有界面”，所以这里直接判失败。
REQUIRED_PKGS=(
  luci-app-rtl9617c-pon
  luci-app-rtl9617c-pe
  luci-app-rtl9617c-qos-v2
  luci-app-rtl9617c-fxs
  luci-app-fttr
  openwrt-fttr
  rtl9617c-wfo-firmware
  luci-app-nikki
  luci-app-upnp
  luci-app-autoreboot
  umdns
  luci-app-lucky
  luci-app-samba4
  samba4-server
  squashfs-tools-unsquashfs
  luci-i18n-base-zh_Hans
)
MISSING=""
for p in "${REQUIRED_PKGS[@]}"; do
  if ! grep -q "^CONFIG_PACKAGE_${p}=y" .config; then
    MISSING="${MISSING} ${p}"
  fi
done
if [ -n "${MISSING}" ]; then
  echo "::error::以下全栈包未进入 .config（feed 未安装或包名已变更）:${MISSING}"
  exit 1
fi
echo "RTL9617C 全栈包校验通过（ONU / PE / QoS v2 / FTTR / FXS）"
