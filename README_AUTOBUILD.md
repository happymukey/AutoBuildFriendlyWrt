# `autobuild_friendlywrt` 分支说明

本分支基于友善官方 [`friendlyarm/Actions-FriendlyWrt`](https://github.com/friendlyarm/Actions-FriendlyWrt) 的 `master` 分支同步而来，用于在**完全保留友善官方硬件配置**的前提下，按你的 ImmortalWrt 软件方案自动构建最新 **FriendlyWrt** 固件（默认针对 NanoPi R3S / `rk3566` / `25.12`）。

## 原则：零硬件修改，仅更新官方源码与软件

- **完全保留官方（不改一行）**：`u-boot`、`rkbin`、`kernel-rockchip`（含 `defconfig` / DTS / OPP 电压表 / 频率表）、`device/friendlyelec/*`、`sd-fuse_*`、`eth0/eth1/br-lan` 网口映射。`scripts/custome_kernel_config.sh` 保持上游原样且工作流中**不调用**。
- **自动同步最新官方**：每次运行均从 `friendlyarm/friendlywrt_manifests`（默认 `master-v25.12`）拉取最新 `friendlywrt`、官方 `kernel-rockchip`、`uboot-rockchip`、`rkbin`，并在 Release 说明中记录各仓库 commit SHA 与镜像 SHA-256。
- **对齐你的 ImmortalWrt 软件方案（不含 Passwall）**：
  - `enable_openclash`（默认开启）：`luci-app-openclash` + 最新 Mihomo `clash_meta`（`arm64`）+ `GeoIP.dat` / `GeoSite.dat`
  - `enable_adguardhome`（默认开启）：`adguardhome` + `luci-app-adguardhome`
  - `enable_lucky`（默认开启）：`lucky` + `luci-app-lucky` + 中文语言包
  - `enable_extra_apps`（默认开启）：`rclone`、`wireguard-tools`、`luci-proto-wireguard`、`openvpn-openssl`、`luci-app-ttyd`、`luci-app-argon-config`、`openssh-sftp-server`、`ruby`、`ruby-yaml`、`libuci-lua`、`luci-compat`、`curl`、`bash`、`ip-full`、`unzip`；`25.12` 额外含 `luci-app-filemanager` 与中文包管理器
  - `custom_router_ip`（默认 `192.168.2.254`）：首次开机通过 [`files/etc/uci-defaults/99-custom.sh`](files/etc/uci-defaults/99-custom.sh) 设置 LAN IP，**不改动官方网口绑定**

## 如何触发构建

GitHub → **Actions** → 选择分支 **`autobuild_friendlywrt`** → **Build FriendlyWrt (Official Hardware + Custom Software)** → **Run workflow**（默认值已匹配 NanoPi R3S）。

## 如何同步上游更新

```bash
git checkout autobuild_friendlywrt
git fetch friendlywrt-upstream master
git merge friendlywrt-upstream/master
```

## 改动文件

- [`.github/workflows/build.yml`](.github/workflows/build.yml)：改为 `workflow_dispatch`，新增软件开关与版本/SHA-256 发布说明
- [`scripts/custome_config.sh`](scripts/custome_config.sh)：拉取第三方软件源码、生成 `06-user-custom`、注入 `99-custom.sh` 与 Mihomo/Geo 文件
- [`files/etc/uci-defaults/99-custom.sh`](files/etc/uci-defaults/99-custom.sh)：仅设 LAN IP、可选 PPPoE、开放 SSH/ttyd
