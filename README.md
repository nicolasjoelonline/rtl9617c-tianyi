# RTL9617C 天邑光猫固件云编译

基于 [crysister/rtl9617c-immortalwrt](https://github.com/crysister/rtl9617c-immortalwrt)（`master` 分支）源码，用 GitHub Actions 云端编译 **ImmortalWrt（Linux 6.18）** 固件。**不存放源码**，每次从上游拉取；靠缓存工具链和 `dl` 加速。

## 支持的机型

| 机型 | Profile | 网口 | 说明 |
|------|---------|------|------|
| 天邑 TYFZA1 2.5G | `tianyi_tyfza1_2p5g` | 2.5G | 标准版 |
| 天邑 TYFZA1 4GE | `tianyi_tyfza1_4ge` | 4GE | 标准版 |
| 天邑 TYFZA1 2.5G ASIC | `tianyi_tyfza1_2p5g_asic` | 2.5G | ASIC 版 |
| 天邑 TYFZA1 4GE ASIC | `tianyi_tyfza1_4ge_asic` | 4GE | ASIC 版 |

> 这 4 个机型是 crysister 源码独有的（lyq1996 主仓库没有）。ASIC 版和标准版 DTS 不同，**固件不通用**，请勿刷错。

## 内置插件

- **RTL9617C 专属**：PON/ONU 管理、PE 协处理器看板、智能硬件流控 v2（含 VPN 硬件加速、流量镜像、防火墙）、Wi-Fi 6 WFO、FTTR
- **代理插件**：`luci-app-ssr-plus`（SSR Plus 最新版 v198.8，来自 [fw876/helloworld](https://github.com/fw876/helloworld) dev 分支）+ `luci-app-openclash` 的 **LuCI 界面已内置**

> **SSR Plus 的代理核心已全部编译进固件**：Xray-core、Mihomo（Clash）、Shadowsocks-Rust（sslocal/ssserver）、ShadowsocksR-libev（ssr-local/ssr-redir/ssr-server）、ChinaDNS-NG、MosDNS、Shadow-TLS、NaiveProxy、Simple-Obfs、v2ray-plugin、3proxy（HTTP 代理）、ipt2socks、microsocks、dns2tcp、v2ray-geoip/geosite。刷机后开箱即用，无需再下载核心（仅 `kcptun-client` 无可用源码包未编入）。OpenClash 仍只装界面，clash 核心需自行下载。
## 主题与自由切换

- 内置 **MaoFan（猫点饭）v1.3.6** 主题与家庭网络仪表盘（`luci-theme-maofan` + `luci-app-maofan` + `maofan-data` + 静态固化 `maofan-stun` + `nlbwmon`），默认主题即为 MaoFan。
- 同时保留 **Argon** 与 **Bootstrap**（含深色/浅色变体）。进入 LuCI **系统 → 系统 → 语言和界面 → Design** 下拉，即可在 MaoFan / Argon / Bootstrap 之间自由切换，无需额外插件或开机脚本；选择结果保存在 `/etc/config/luci`，保留配置升级时不会被重置。


## 怎么编译

1. 打开本仓库 **Actions** → 左侧选 **Build RTL9617C 天邑固件**。
2. 点 **Run workflow**：
   - `device`：选 `all` 一次编全部 4 款，或单独选一个机型；
   - `ignore_cache`：默认 `false`（用缓存加速），想强制全量重编选 `true`；
   - `upload_release`：默认 `true`，产物发到 Release。
3. 跑完后到 **Releases** 下载对应机型的固件，或在本次 Actions 页面底部下载 Artifacts。

**Release 版本规则**：每次编译生成一条**独立 Release**（tag 带时间戳，如 `rtl9617c-tianyi-tyfza1-2p5g-20261207-1745`）。最新那条标记为**正式版**（醒目、带 Latest 标记），之前的历史版本自动转为**预发布**保留（灰色标记，仍可下载用于回退）。认准没有 "Pre-release" 标签的那条就是最新固件。

另外：每周日 18:00（UTC+8）自动全量编一次；修改 `configs/`、`scripts/` 或 workflow 也会触发。

## 缓存机制（为什么这样更快）

- **工具链缓存**：`staging_dir/host*` 和 `staging_dir/tool*`，按「源码+分支+commit」做 key，首次编译后存缓存，后续命中直接跳过工具链（省 20–40 分钟）。
- **ccache**：缓存 C/C++ 编译中间产物。
- **dl 缓存**：缓存下载的源码包，避免重复下载。
- **matrix 并行**：4 个机型同时编，总时长接近单个机型。

命中缓存后单次编译约 10–20 分钟，首次全量约 1 小时。

## 目录结构

```
.github/workflows/build.yml   # 主编译流程（matrix 4 机型 + 缓存 + Release）
scripts/prepare-config.sh      # 拼接 .config，只保留一个机型 profile
scripts/defconfig.sh           # defconfig 并校验机型唯一
scripts/diy-part2.sh           # 时区/5G WiFi/版本标记定制
configs/common.config          # 通用配置
configs/<profile>.config       # 各机型配置
configs/ucode/mac80211.uc      # 无线生成器（SSID 按机型固化）
```

## 已固化修复（无开机脚本）

- **全部机型**：默认 Wi-Fi SSID 按机型命名（`TYFZA1-2.5G_2.4G`/`_5G`、`TYFZA1-4GE-ASIC_5G` 等），国家码 CN；编译期固化 `mac80211.uc` 实现，无开机脚本。
- 天邑未固化 `/etc/config/system`，`01_leds` 正常生成网口灯 trigger，无网口灯缺失问题。

## 刷机提醒

- 第三方固件有变砖风险，刷机前**务必备份原厂 mtd 分区**。
- 可配合 [rtl9617c-uboot](https://github.com/lyq1996/rtl9617c-uboot)（带 Web 恢复页）救砖——注意确认 U-Boot 是否支持你的具体机型。
- 确认好自己的硬件版本再刷，ASIC 版与标准版固件不通用。
