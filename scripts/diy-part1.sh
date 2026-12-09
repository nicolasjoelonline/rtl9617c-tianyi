#!/bin/bash
# ================================================
# diy-part1.sh —— 拉取可选 LuCI 插件到 package/custom
# 运行目录：上游源码根目录；时机：feeds install 之后、加载 .config 之前
#
# 本仓库固定拉取：
#   luci-app-passwall  —— 只装 LuCI 界面，代理核心由用户自行下载
#   luci-app-openclash —— 只装 LuCI 界面，clash 核心由用户自行下载
#
# ⚠ 拉进 package/custom 只是让包可被索引；还需要
#   CONFIG_PACKAGE_<包名>=y 写进 configs/common.config 才会真正编译。
#   PassWall 的核心开关在 common.config 里显式设为 n（见该文件说明）。
# ================================================

set -u

PKG_DIR="package/custom"
mkdir -p "$PKG_DIR"

# name|repo|branch|subdir(可空)
PLUGINS="
luci-app-passwall|https://github.com/Openwrt-Passwall/openwrt-passwall|main|luci-app-passwall
luci-app-openclash|https://github.com/vernesong/OpenClash|master|luci-app-openclash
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

echo "diy-part1.sh 完成（passwall / openclash 界面 + QModem feed）"
# ================================================
# 内核补丁：ESMT 2Gbit SPI-NAND（JEDEC ID 8c a1）
# 部分批次天邑 TYFZA1 用 ESMT 2Gbit 颗粒（2K 页 / 128B OOB / 128K 块 / 2048 块），
# 其 ID 0x8c 0xa1 不在 linux-6.18 的 drivers/mtd/nand/spi/esmt.c 器件表内：
# spi-nand probe 返回 -EOPNOTSUPP -> 无 MTD/UBI -> 内核 VFS panic 无限重启。
# 注入后该颗粒按 F50D2G41KA 同规格（MEMORG + 8bit/512B ECC）注册。
# ================================================
KP_DIR="target/linux/rtl9617c/patches-6.18"
if [ -d "$KP_DIR" ]; then
  cat > "$KP_DIR/403-mtd-spinand-esmt-8ca1.patch" <<'PATCH_EOF'
--- a/drivers/mtd/nand/spi/esmt.c
+++ b/drivers/mtd/nand/spi/esmt.c
@@ -187,6 +187,15 @@
 
 
 static const struct spinand_info esmt_8c_spinand_table[] = {
+	SPINAND_INFO("F50D2G41LB",
+		     SPINAND_ID(SPINAND_READID_METHOD_OPCODE_ADDR, 0xa1),
+		     NAND_MEMORG(1, 2048, 128, 64, 2048, 40, 1, 1, 1),
+		     NAND_ECCREQ(8, 512),
+		     SPINAND_INFO_OP_VARIANTS(&read_cache_variants,
+					      &write_cache_variants,
+					      &update_cache_variants),
+		     0,
+		     SPINAND_ECCINFO(&f50l1g41lb_ooblayout, NULL)),
 	SPINAND_INFO("F50L1G41LC",
 		     SPINAND_ID(SPINAND_READID_METHOD_OPCODE_ADDR, 0x2C),
 		     NAND_MEMORG(1, 2048, 64, 64, 1024, 20, 1, 1, 1),
PATCH_EOF
  echo "✅ 已注入 403-mtd-spinand-esmt-8ca1.patch（ESMT 8c a1 2Gbit SPI-NAND）"
else
  echo "::warning::未找到 $KP_DIR，跳过 ESMT SPI-NAND 补丁"
fi


# ---- nikki（mihomo 内核 + LuCI 界面，多包子目录结构，整仓作为 feed）----
NIKKI_DIR="$PKG_DIR/nikki-feed"
if [ ! -d "$NIKKI_DIR/luci-app-nikki" ]; then
  rm -rf "$NIKKI_DIR"
  if git clone --depth 1 -b main https://github.com/nikkinikki-org/OpenWrt-nikki.git "$NIKKI_DIR" >/dev/null 2>&1; then
    echo "✅ nikki feed -> $NIKKI_DIR"
  else
    echo "::warning::nikki 拉取失败，跳过"
  fi
else
  echo "跳过 nikki：已存在"
fi

# ---- Lucky（内网穿透/反代/DDNS，多包子目录结构，整仓作为 feed）----
LUCKY_DIR="$PKG_DIR/lucky-feed"
if [ ! -d "$LUCKY_DIR/luci-app-lucky" ]; then
  rm -rf "$LUCKY_DIR"
  if git clone --depth 1 -b main https://github.com/gdy666/luci-app-lucky.git "$LUCKY_DIR" >/dev/null 2>&1; then
    echo "✅ lucky feed -> $LUCKY_DIR"
  else
    echo "::warning::Lucky 拉取失败，跳过"
  fi
else
  echo "跳过 Lucky：已存在"
fi

echo "diy-part1.sh 追加部分完成（nikki / lucky）"
