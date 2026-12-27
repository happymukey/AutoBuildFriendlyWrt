# AutoBuildFriendlyWrt (`happymukey/AutoBuildFriendlyWrt`)

本仓库为独立 GitHub 仓库 **`happymukey/AutoBuildFriendlyWrt`**（唯一默认分支 **`main`**），基于友善官方 [`friendlyarm/Actions-FriendlyWrt`](https://github.com/friendlyarm/Actions-FriendlyWrt) 的 `master` 分支同步而来，用于在**完全保留友善官方硬件配置**的前提下，按自定义软件方案自动构建最新 **FriendlyWrt** 固件（默认针对 NanoPi R3S / `rk3566` / `25.12`）。

## 原则：零硬件修改，仅更新官方源码与软件

- **完全保留官方（不改一行）**：`u-boot`、`rkbin`、`kernel-rockchip`（含 `defconfig` / DTS / OPP 电压表 / 频率表）、`device/friendlyelec/*`、`sd-fuse_*`。`scripts/custome_kernel_config.sh` 保持上游原样且工作流中**不调用**。
- **自动同步最新官方**：每次运行均从 `friendlyarm/friendlywrt_manifests`（默认 `master-v25.12`）拉取最新 `friendlywrt`、官方 `kernel-rockchip`、`uboot-rockchip`、`rkbin`，并在 Release 说明中记录各仓库 commit SHA 与镜像 SHA-256。
- **网口方案对齐当前旁路由接线（纯 UCI 软件配置，未改驱动/设备树）**：
  - 默认旁路由模式（`enable_pppoe=no`）通过 [`files/etc/uci-defaults/99-custom.sh`](files/etc/uci-defaults/99-custom.sh) 配置：
    - **机身 WAN 口（`eth0`，`fe010000.ethernet`）** → `br-lan` 静态 IP（默认 `192.168.2.254`，网关 `192.168.2.1`），并关闭 LAN DHCP 避免与主路由冲突；
    - **机身 LAN 口（`eth1`，PCIe `0000:01:00.0`）** → 独立 `IPTV` 接口（DHCP、`igmpversion=2`、`defaultroute=0`、`peerdns=0`、`metric=50`）。
  - 公开仓库**不包含**任何私有 `macaddr` / `clientid` / `vendorid` / 密钥，刷机后导入私人备份即可自动补齐 `IPTV` 鉴权参数与 `rtp2httpd` 绑定。
  - 若启用 `enable_pppoe=yes`，则保留官方主路由 `eth0=WAN`、`eth1=LAN` 默认映射。
- **精简软件栈（零硬件改动，严格排除 `cpufreq` / `Passwall` / 默认多余软件）**：
  - **保留 / 新增软件**：
    - `enable_openclash`（默认开启）：`luci-app-openclash` + **Mihomo Smart 内核**（`smart/clash-linux-arm64`）+ `GeoIP.dat` / `GeoSite.dat` + `dnsmasq-full`（禁用 `dnsmasq`）
    - `enable_adguardhome`（默认开启）：`adguardhome` + `luci-app-adguardhome`（ImmortalWrt `openwrt-25.12`）+ 中文语言包
    - `enable_lucky`（默认开启）：`lucky` + `luci-app-lucky`（Lucky 3.x `v3.5.0`）+ 中文语言包
    - `enable_extra_apps`（默认开启）：OpenVPN Server（`openvpn-openssl`、`openvpn-easy-rsa`、`luci-app-openvpn-server`）、WireGuard（`kmod-wireguard`、`wireguard-tools`、`luci-proto-wireguard`）、IPTV `rtp2httpd`（`rtp2httpd`、`luci-app-rtp2httpd`）、KMS `vlmcsd`（`vlmcsd`、`luci-app-vlmcsd`）、`rclone`、`ttyd` / `luci-app-ttyd`、`openssh-sftp-server`、`ca-bundle`、`curl`、`bash`、`ip-full`、`unzip` 及对应中文语言包（`25.x` 含中文包管理器）
    - `enable_alpha_theme`（默认开启）：`luci-theme-alpha` + `luci-app-alpha-config`（保留官方 `luci-theme-argon`）
  - **明确剔除 / 禁用软件**：
    - `cpufreq`、`luci-app-cpufreq`、`Passwall`（`luci-app-passwall`）、`filemanager`（`luci-app-filemanager`）、`argon-config`（`luci-app-argon-config`）
    - FriendlyWrt 默认内置的多余用户态软件：`samba4`、`aria2`、`minidlna`、`smartdns`、`adblock`、`collectd` / `luci-app-statistics`、`ddns`、`upnp`、`sqm`、`hd-idle`、`nlbwmon`、`watchcat`、`vsftpd`、`diskman` / `smartmontools`、`luci-app-commands`、多余语言包（仅保留 `zh_Hans` / `en`）及多余主题（`material` / `openwrt-2020`）
  - **零硬件改动保证**：所有友善官方 `u-boot`、`rkbin`、`kernel-rockchip`、DTS、`kmod-*`、`CONFIG_ALL_KMODS`、`CONFIG_TARGET_*`、`05-wifi` 均保持原样，不修改一行。

## 如何触发构建

本仓库 Actions 中仅包含 **1 个工作流**，默认分支为 **`main`**，点开即可运行：

GitHub → **Actions** → **Build FriendlyWrt (Official Hardware + Custom Software)** → **Run workflow**（默认值已匹配 NanoPi R3S）。

- **`overlay_size_mb` 输入项**：默认 `5120` MiB（`5 GiB`），可选 `10240` / `8192` / `4096` / `2048` / `1536`；构建时会自动按需放大 `TARGET_SD_IMAGESIZE`，`/opt` 仍会在首次开机自动扩容占满 TF/eMMC 剩余空间。
- **`fast_build` 加速开关（默认开启）**：关闭未选中的全量 `=m` kmod（`CONFIG_ALL_KMODS` / `CONFIG_ALL_NONSHARED`，不影响 R3S 驱动与已选软件的 `=y` kmod），并启用 `dl/` 与 `.ccache` 缓存以大幅缩短编译时间。
- **具体小版本号显示与自动核对**：`friendlywrt_version` 下拉框直接显示 `25.12.5` / `24.10.4`，工作流自动提取前两段映射到上游 `master-v25.12` / `master-v24.10` 分支，并在构建时实时核对上游 `rockchip/03-custom` 中的 `CONFIG_VERSION_NUMBER`（用于 Release 标题、tag、最终镜像文件名及说明）。

## 自动同步 FriendlyWrt 小版本号

仓库内置 [`sync-friendlywrt-versions.yml`](.github/workflows/sync-friendlywrt-versions.yml)（**Sync FriendlyWrt Patch Versions**），每天北京时间 `11:00`（UTC `03:00`）通过 GitHub API 自动发现最新 `master-vX.Y` 分支（含未来 `v26+` 大版本），校验 `rk3566.xml` 存在且 `rockchip/03-custom` 中的 `CONFIG_VERSION_NUMBER` 合法后，取最新 2 个版本同步更新 `Run workflow` 下拉框及本 README 中的示例版本号。

**默认免配置即可全自动运行**：发现上游 `25.12.x` / `v26.xx` 新版本时，会自动更新 `README.md` 并创建去重的 GitHub Issue 提醒（直接点 **Run workflow** 仍会自动编译最新小版本）。

如希望连同 `Run workflow` 下拉框文字一起自动改写，再可选在仓库 **Settings → Secrets and variables → Actions** 中新增 Secret `WORKFLOW_SYNC_TOKEN`（Fine-grained PAT，仅授权本仓库），所需最小权限：
- `Contents`: `Read and write`
- `Workflows`: `Read and write`

## 如何同步上游更新

```bash
git checkout main
git fetch friendlywrt-upstream master && git merge friendlywrt-upstream/master
```

## 关键文件

- [`.github/workflows/build-friendlywrt.yml`](.github/workflows/build-friendlywrt.yml)：唯一工作流（`workflow_dispatch`），含软件开关与版本/SHA-256 发布说明
- [`scripts/custome_config.sh`](scripts/custome_config.sh)：拉取第三方软件源码、生成 `06-user-custom`、注入 `99-custom.sh` 与 Mihomo/Geo 文件
- [`files/etc/uci-defaults/99-custom.sh`](files/etc/uci-defaults/99-custom.sh)：旁路由默认网口映射、可选 PPPoE、开放 SSH/ttyd

# 上游原说明：使用 GitHub Actions 编译 FriendlyWrt
[English](README_en.md)
### 基本信息 
- 用户名：root
- 密码：password
- 后台IP：192.168.2.1
- 固件下载地址： https://github.com/friendlyarm/Actions-FriendlyWrt/releases
- 更多使用说明: https://wiki.friendlyelec.com/wiki/index.php/Template:FriendlyWrt21/zh
### 固件文件说明
- XYZ.img.gz：固件镜像，可写入 SD 卡或 eMMC 启动。
- images-XYZ.tgz：升级包，仅供 "eMMC 刷机助手" 使用，不能直接写入 SD 卡启动。
### 如何刷入 eMMC
- 首次安装：先将 XYZ.img.gz 写入 SD 卡并启动系统，进入 FriendlyWrt 后台 → "系统" → "eMMC 刷机助手"，上传固件直接刷入（无需解压）。完成后弹出 SD 卡，设备会自动重启并从 eMMC 启动。
- 小版本升级（如 25.12.2 → 25.12.3）：在 "eMMC 刷机助手" 中刷入 images-XXYYZZ.tgz，可选择保留数据，但兼容性需自行评估。
- 大版本升级（如 24.10 → 25.12）：建议先[备份配置](https://openwrt.org/docs/guide-user/troubleshooting/backup_restore)，然后使用 XYZ.img.gz 全量安装，以避免兼容性问题。
### 更新说明
* 2026/10/13
    *  修正 NanoPi-R28S 网络 LED 状态显示
* 2026/08/07
    *  增加 NanoPi-R28S 支持
    *  修正 RTL8125 相关问题 [#130](https://github.com/friendlyarm/Actions-FriendlyWrt/issues/130)
* 2026/07/22
    *  更新RTL8125驱动, 提升2.5G网卡性能，降低待机功耗
* 2026/07/08
    *  更新到新版本 openwrt-25.12.5
* 2026/06/25
    *  新增对 NanoPC-T4 和 NanoPi-M4v2 板载 WiFi 的支持
* 2026/06/09
    *  RK33xx内核更新至6.6.134, 优化内核配置，修复重启后 USB 设备偶发无法工作的问题
    *  增加 NanoPi-M6V2 支持
* 2026/06/05
    *  更新到新版本 openwrt-25.12.4
* 2026/04/29
    *  更新到新版本 openwrt-25.12.2
    *  更新了"eMMC 刷机助手"，加强稳定性，支持更多格式
    *  内核启用内置fq_codel队列调度以改善网络延迟
* 2026/03/06
    *  增加 NanoPi-NEO3-Plus 支持
* 2025/12/31
    *  更新到新版本 openwrt-24.10.4
    *  RK35xx内核更新至6.1.141
* 2025/08/04
    *  RK35xx内核更新至6.1.118
* 2025/07/09
    *  增加 NanoPi-R76S 支持
    *  修复 PWM 风扇控制问题 (使用pwm-fan驱动模块)
* 2025/06/30
    *  更新到新版本 openwrt-24.10.2
    *  更新了内核网络部分的配置
* 2025/06/25
    *  增加 NanoPi-R3S-LTS 支持
* 2025/06/06
    *  增加 NanoPi-M5 支持
    *  增加 RTL8851BU 无线网卡的支持
* 2025/03/24
    *  修正opt分区inode过小的问题
    *  从eMMC启动时，为内存超1G设备重新启用eMMC刷机助手
* 2025/02/28
    *  更新到新版本 openwrt-24.10.0
    *  RK33xx内核更新至6.6.78+
    *  调整分区：固定根分区大小，增加独立分区以提升 Docker 存储性能，恢复出厂设置后该分区数据仍会得到保留
* 2025/02/11
    *  RK35xx内核更新至6.1.99
* 2024/12/09
    *  修正luci-app-diskman插件的显示问题 (thanks [helmx](https://github.com/helmx))
* 2024/10/16
    *  更新到新版本 openwrt-23.05.5
    *  增加 NanoPi-Zero2 支持
* 2024/09/14 增加NanoPi-R3S支持
* 2024/08/30
    *  更新到新版本 openwrt-23.05.4
    *  增加 NanoPi-M6 支持
* 2024/07/03
    *  修复因固件丢失而导致的WIFI问题
* 2024/06/06
    *  RK35xx内核更新至6.1.57
* 2024/03/29
    *  更新到新版本 openwrt-23.05.3
* 2024/02/02
    *  为模块rtl8822ce增加无线中继模式的支持,[设置方法](https://wiki.friendlyelec.com/wiki/index.php/NanoPi_R5C/zh#.E6.97.A0.E7.BA.BF.E4.B8.AD.E7.BB.A7.E6.A8.A1.E5.BC.8F)
* 2023/12/22
    *  更新到新版本 openwrt-23.05.2
    *  修正eMMC刷机工具对大容量eMMC的兼容性问题
* 2023/10/31
    *  更新到新版本 openwrt-23.05.0
    *  内核更新至6.1
* 2023/07/04
    *  内核更新至5.10.160 (rk3568/rk3588)
* 2023/06/10
    *  增加 MediaTek MT7921 无线网卡的支持
* 2023/05/31
    *  增加 NanoPC-T6 支持
    *  更新 v22.03 到新版本 openwrt-22.03.5
    *  更新 v21.02 到新版本 openwrt-21.02.7
* 2023/04/26
    *  增加 R5C-2GB 支持
    *  更新 v22.03 到新版本 openwrt-22.03.4
    *  更新 v21.02 到新版本 openwrt-21.02.6
* 2023/03/15
    *  增加R6C支持
    *  更新initramfs,[可禁用OverlayFS或者创建额外的分区](https://wiki.friendlyelec.com/wiki/index.php/How_to_use_overlayfs_on_Linux/zh)
* 2023/03/01
    *  更新到新版本 openwrt-22.03.3
    *  为rk3568/rk3588的5.10内核增加ntfs3驱动
    *  更新内核小版本
    *  更新网卡驱动
* 2022/12/04
    *  增加R5C支持
    *  修正存储空间某些情况下无法扩展的问题
    *  加强eMMC刷机工具的刷机稳定性
* 2022/11/24
    *  修正R6S 1G网口不可用问题  
    *  eMMC刷机工具现可以在eMMC启动时使用  
* 2022/11/01 增加R6S支持
* 2022/10/09 首次发布
### Thanks / 致谢
- [luci-app-diskman](https://github.com/lisaac/luci-app-diskman)
- [luci-theme-argon](https://github.com/jerrykuku/luci-theme-argon)
- [P3TERX](https://github.com/P3TERX/Actions-OpenWrt)
- [NanoPi-R1S-Build-By-Actions](https://github.com/skytotwo/NanoPi-R1S-Build-By-Actions)
- [QiuSimons](https://github.com/QiuSimons/YAOF)
