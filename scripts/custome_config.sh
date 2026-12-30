#!/bin/bash
set -euo pipefail

# Official Actions-FriendlyWrt build speed optimizations (unchanged from upstream)
for cfg in configs/rockchip/01-nanopi configs/rockchip-docker/01-nanopi; do
    if [ -f "$cfg" ]; then
        sed -i -e '/CONFIG_MAKE_TOOLCHAIN=y/d' "$cfg"
        sed -i -e 's/CONFIG_IB=y/# CONFIG_IB is not set/g' "$cfg"
        sed -i -e 's/CONFIG_SDK=y/# CONFIG_SDK is not set/g' "$cfg"
    fi
done

# Software-only customization flags (all hardware/kernel/U-Boot/DTS/kmod configs remain stock)
FW_VERSION="${FRIENDLYWRT_VERSION:-25.12}"
ROUTER_IP="${CUSTOM_ROUTER_IP:-192.168.2.254}"
ENABLE_OPENCLASH="${ENABLE_OPENCLASH:-true}"
ENABLE_ADGUARDHOME="${ENABLE_ADGUARDHOME:-true}"
ENABLE_LUCKY="${ENABLE_LUCKY:-true}"
ENABLE_EXTRA_APPS="${ENABLE_EXTRA_APPS:-true}"
ENABLE_ALPHA_THEME="${ENABLE_ALPHA_THEME:-true}"
FAST_BUILD="${FAST_BUILD:-true}"
ENABLE_PPPOE="${ENABLE_PPPOE:-no}"
PPPOE_ACCOUNT="${PPPOE_ACCOUNT:-}"
PPPOE_PASSWORD="${PPPOE_PASSWORD:-}"

# (A) Prune unused FriendlyWrt default userspace packages (NEVER touch kmod-*, CONFIG_ALL_KMODS, CONFIG_TARGET_*, 05-wifi)
PRUNE_PKGS=(
    adblock
    aria2
    aria2-openssl
    collectd
    ddns-scripts
    ddns-scripts-services
    hd-idle
    minidlna
    miniupnpd
    miniupnpd-nftables
    nlbwmon
    samba4-libs
    samba4-server
    smartdns
    sqm-scripts
    vsftpd
    watchcat
    luci-app-adblock
    luci-app-aria2
    luci-app-commands
    luci-app-ddns
    luci-app-hd-idle
    luci-app-minidlna
    luci-app-nlbwmon
    luci-app-samba4
    luci-app-smartdns
    luci-app-sqm
    luci-app-statistics
    luci-app-upnp
    luci-app-watchcat
    luci-theme-material
    luci-theme-openwrt-2020
)

# Additional packages explicitly disabled in 06-user-custom
EXPLICIT_DISABLE_PKGS=(
    "${PRUNE_PKGS[@]}"
    cpufreq
    luci-app-cpufreq
    luci-app-passwall
    luci-app-filemanager
    luci-app-argon-config
)

for cfg_dir in configs/rockchip configs/rockchip-docker; do
    [ -d "$cfg_dir" ] || continue

    if [ -f "${cfg_dir}/01-nanopi" ]; then
        echo "==> Pruning unused userspace packages from ${cfg_dir}/01-nanopi..."
        for pkg in "${PRUNE_PKGS[@]}"; do
            sed -i -E "/^CONFIG_PACKAGE_${pkg}(=y| is not set)?$/d" "${cfg_dir}/01-nanopi"
            sed -i -E "/^# CONFIG_PACKAGE_${pkg} is not set$/d" "${cfg_dir}/01-nanopi"
        done
        # Remove collectd-mod-* lines without touching any kmod-* or kernel lines
        sed -i -E '/^#? ?CONFIG_PACKAGE_collectd-mod-/d' "${cfg_dir}/01-nanopi"
        if [ "$FAST_BUILD" = "true" ]; then
            echo "==> Fast build: pruning CONFIG_ALL_KMODS=y, CONFIG_ALL_NONSHARED=y, and LLVM BPF toolchain from ${cfg_dir}/01-nanopi..."
            sed -i -E '/^CONFIG_ALL_KMODS=y$/d' "${cfg_dir}/01-nanopi"
            sed -i -E '/^CONFIG_ALL_NONSHARED=y$/d' "${cfg_dir}/01-nanopi"
            sed -i -E '/^CONFIG_BPF_TOOLCHAIN_BUILD_LLVM=y$/d' "${cfg_dir}/01-nanopi"
            sed -i -E '/^CONFIG_HAS_BPF_TOOLCHAIN=y$/d' "${cfg_dir}/01-nanopi"
            sed -i -E '/^CONFIG_NEED_BPF_TOOLCHAIN=y$/d' "${cfg_dir}/01-nanopi"
            sed -i -E '/^CONFIG_USE_LLVM_BUILD=y$/d' "${cfg_dir}/01-nanopi"
            sed -i -E '/^CONFIG_SDK_LLVM_BPF=y$/d' "${cfg_dir}/01-nanopi"
        fi
    fi

    if [ -f "${cfg_dir}/02-luci_lang" ]; then
        echo "==> Keeping only zh_Hans and en in ${cfg_dir}/02-luci_lang..."
        sed -i -E '/^CONFIG_LUCI_LANG_/ { /zh_Hans=y$/! { /en=y$/! d } }' "${cfg_dir}/02-luci_lang"
    fi

    if [ -f "${cfg_dir}/03-custom" ]; then
        echo "==> Pruning diskman and smartmontools from ${cfg_dir}/03-custom..."
        sed -i -E '/^#? ?CONFIG_PACKAGE_luci-app-diskman/d' "${cfg_dir}/03-custom"
        sed -i -E '/^#? ?CONFIG_PACKAGE_luci-i18n-diskman-zh-cn/d' "${cfg_dir}/03-custom"
        sed -i -E '/^#? ?CONFIG_PACKAGE_smartmontools(=y| is not set)?$/d' "${cfg_dir}/03-custom"
    fi
done

if [ "$FAST_BUILD" = "true" ] && [ -f "scripts/mk-friendlywrt.sh" ]; then
    echo "==> Fast build: disabling forced CONFIG_ALL_KMODS=y in scripts/mk-friendlywrt.sh..."
    sed -i -E 's|^([[:space:]]*)(echo[[:space:]]+CONFIG_ALL_KMODS=y[[:space:]]*>>[[:space:]]*\.config)|\1# \2|' scripts/mk-friendlywrt.sh
fi

CUSTOM_PKG_DIR="friendlywrt/package/custom"
mkdir -p "$CUSTOM_PKG_DIR"

pick_immortalwrt_branch() {
    local repo_url="$1"
    local fw_ver="$2"
    local candidate="openwrt-${fw_ver}"
    if git ls-remote --heads "$repo_url" "$candidate" | grep -q .; then
        echo "$candidate"
    elif git ls-remote --heads "$repo_url" "openwrt-25.12" | grep -q .; then
        echo "openwrt-25.12"
    else
        echo "master"
    fi
}

# (B) Clone only the required third-party software packages (NO cpufreq / passwall / filemanager / argon-config)
if [ "$ENABLE_OPENCLASH" = "true" ]; then
    echo "==> Cloning luci-app-openclash (vernesong/OpenClash master)..."
    rm -rf /tmp/openclash-src "$CUSTOM_PKG_DIR/luci-app-openclash"
    git clone --depth=1 -b master https://github.com/vernesong/OpenClash.git /tmp/openclash-src
    cp -a /tmp/openclash-src/luci-app-openclash "$CUSTOM_PKG_DIR/luci-app-openclash"
    rm -rf /tmp/openclash-src
fi

if [ "$ENABLE_LUCKY" = "true" ]; then
    echo "==> Cloning lucky + luci-app-lucky (gdy666/luci-app-lucky main, v3.x)..."
    rm -rf /tmp/lucky-src "$CUSTOM_PKG_DIR/lucky" "$CUSTOM_PKG_DIR/luci-app-lucky"
    git clone --depth=1 https://github.com/gdy666/luci-app-lucky.git /tmp/lucky-src
    cp -a /tmp/lucky-src/lucky "$CUSTOM_PKG_DIR/lucky"
    cp -a /tmp/lucky-src/luci-app-lucky "$CUSTOM_PKG_DIR/luci-app-lucky"
    rm -rf /tmp/lucky-src
fi

# Fetch missing LuCI apps from immortalwrt/luci (openwrt-25.12) via sparse-checkout
IMMORTAL_LUCI_APPS=()
if [ "$ENABLE_ADGUARDHOME" = "true" ]; then
    IMMORTAL_LUCI_APPS+=("applications/luci-app-adguardhome")
fi
if [ "$ENABLE_EXTRA_APPS" = "true" ]; then
    IMMORTAL_LUCI_APPS+=(
        "applications/luci-app-rtp2httpd"
        "applications/luci-app-vlmcsd"
        "applications/luci-app-openvpn-server"
    )
fi

if [ "${#IMMORTAL_LUCI_APPS[@]}" -gt 0 ]; then
    LUCI_BRANCH="$(pick_immortalwrt_branch "https://github.com/immortalwrt/luci.git" "$FW_VERSION")"
    echo "==> Sparse-cloning ImmortalWrt LuCI apps (${LUCI_BRANCH}): ${IMMORTAL_LUCI_APPS[*]}..."
    rm -rf /tmp/immortalwrt-luci
    git clone --depth=1 --filter=blob:none --sparse -b "$LUCI_BRANCH" \
        https://github.com/immortalwrt/luci.git /tmp/immortalwrt-luci
    git -C /tmp/immortalwrt-luci sparse-checkout set "${IMMORTAL_LUCI_APPS[@]}"
    for app_path in "${IMMORTAL_LUCI_APPS[@]}"; do
        app_name="$(basename "$app_path")"
        rm -rf "${CUSTOM_PKG_DIR}/${app_name}"
        cp -a "/tmp/immortalwrt-luci/${app_path}" "${CUSTOM_PKG_DIR}/${app_name}"
        if [ -f "${CUSTOM_PKG_DIR}/${app_name}/Makefile" ]; then
            sed -i 's|include \.\./\.\./luci\.mk|include $(TOPDIR)/feeds/luci/luci.mk|g' \
                "${CUSTOM_PKG_DIR}/${app_name}/Makefile"
        fi
        # Avoid apk file-ownership conflict with openvpn-openssl (both ship /etc/config/openvpn)
        if [ "$app_name" = "luci-app-openvpn-server" ]; then
            rm -f "${CUSTOM_PKG_DIR}/${app_name}/root/etc/config/openvpn"
            rmdir "${CUSTOM_PKG_DIR}/${app_name}/root/etc/config" 2>/dev/null || true
        fi
    done
    rm -rf /tmp/immortalwrt-luci
fi

# Fetch missing userland packages from immortalwrt/packages (openwrt-25.12) via sparse-checkout
if [ "$ENABLE_EXTRA_APPS" = "true" ]; then
    PKG_BRANCH="$(pick_immortalwrt_branch "https://github.com/immortalwrt/packages.git" "$FW_VERSION")"
    echo "==> Sparse-cloning ImmortalWrt packages (${PKG_BRANCH}): net/rtp2httpd net/vlmcsd..."
    rm -rf /tmp/immortalwrt-packages
    git clone --depth=1 --filter=blob:none --sparse -b "$PKG_BRANCH" \
        https://github.com/immortalwrt/packages.git /tmp/immortalwrt-packages
    git -C /tmp/immortalwrt-packages sparse-checkout set net/rtp2httpd net/vlmcsd
    for pkg_path in net/rtp2httpd net/vlmcsd; do
        pkg_name="$(basename "$pkg_path")"
        rm -rf "${CUSTOM_PKG_DIR}/${pkg_name}"
        cp -a "/tmp/immortalwrt-packages/${pkg_path}" "${CUSTOM_PKG_DIR}/${pkg_name}"
    done
    rm -rf /tmp/immortalwrt-packages
fi

if [ "$ENABLE_ALPHA_THEME" = "true" ]; then
    echo "==> Cloning luci-theme-alpha and luci-app-alpha-config..."
    rm -rf "$CUSTOM_PKG_DIR/luci-theme-alpha" "$CUSTOM_PKG_DIR/luci-app-alpha-config"
    git clone --depth=1 https://github.com/derisamedia/luci-theme-alpha.git "$CUSTOM_PKG_DIR/luci-theme-alpha"
    git clone --depth=1 https://github.com/animegasan/luci-app-alpha-config.git "$CUSTOM_PKG_DIR/luci-app-alpha-config"
fi

# (C) Generate software selection fragment (06-user-custom) without touching hardware/kernel/kmod flags
write_user_config() {
    local out_file="$1"
    {
        echo "# Generated by scripts/custome_config.sh (software-only selection)"
        echo "# Explicitly disabled default/unused packages"
        for pkg in "${EXPLICIT_DISABLE_PKGS[@]}"; do
            echo "# CONFIG_PACKAGE_${pkg} is not set"
        done

        if [ "$ENABLE_OPENCLASH" = "true" ]; then
            cat <<'EOF'
# OpenClash + Mihomo Smart dependencies
# CONFIG_PACKAGE_dnsmasq is not set
CONFIG_PACKAGE_dnsmasq-full=y
CONFIG_PACKAGE_luci-app-openclash=y
CONFIG_PACKAGE_luci-compat=y
CONFIG_PACKAGE_kmod-tun=y
CONFIG_PACKAGE_kmod-inet-diag=y
CONFIG_PACKAGE_kmod-nft-tproxy=y
CONFIG_PACKAGE_ruby=y
CONFIG_PACKAGE_ruby-yaml=y
# CONFIG_RUBY_ENABLE_YJIT is not set
CONFIG_PACKAGE_bash=y
CONFIG_PACKAGE_curl=y
CONFIG_PACKAGE_ip-full=y
CONFIG_PACKAGE_unzip=y
CONFIG_PACKAGE_ca-bundle=y
CONFIG_PACKAGE_libuci-lua=y
EOF
        fi

        if [ "$ENABLE_ADGUARDHOME" = "true" ]; then
            cat <<'EOF'
# AdGuard Home
CONFIG_PACKAGE_adguardhome=y
CONFIG_PACKAGE_luci-app-adguardhome=y
CONFIG_PACKAGE_luci-i18n-adguardhome-zh-cn=y
EOF
        fi

        if [ "$ENABLE_LUCKY" = "true" ]; then
            cat <<'EOF'
# Lucky 3.x
CONFIG_PACKAGE_lucky=y
CONFIG_PACKAGE_luci-app-lucky=y
CONFIG_PACKAGE_luci-i18n-lucky-zh-cn=y
EOF
        fi

        if [ "$ENABLE_EXTRA_APPS" = "true" ]; then
            cat <<'EOF'
# R3S extra apps
CONFIG_PACKAGE_rclone=y
CONFIG_PACKAGE_openssh-sftp-server=y
CONFIG_PACKAGE_ca-bundle=y
CONFIG_PACKAGE_curl=y
CONFIG_PACKAGE_bash=y
CONFIG_PACKAGE_ip-full=y
CONFIG_PACKAGE_unzip=y
CONFIG_PACKAGE_kmod-wireguard=y
CONFIG_PACKAGE_wireguard-tools=y
CONFIG_PACKAGE_luci-proto-wireguard=y
CONFIG_PACKAGE_openvpn-openssl=y
CONFIG_PACKAGE_openvpn-easy-rsa=y
CONFIG_PACKAGE_luci-app-openvpn-server=y
CONFIG_PACKAGE_luci-i18n-openvpn-server-zh-cn=y
CONFIG_PACKAGE_rtp2httpd=y
CONFIG_PACKAGE_luci-app-rtp2httpd=y
CONFIG_PACKAGE_luci-i18n-rtp2httpd-zh-cn=y
CONFIG_PACKAGE_vlmcsd=y
CONFIG_PACKAGE_luci-app-vlmcsd=y
CONFIG_PACKAGE_luci-i18n-vlmcsd-zh-cn=y
CONFIG_PACKAGE_ttyd=y
CONFIG_PACKAGE_luci-app-ttyd=y
CONFIG_PACKAGE_luci-i18n-ttyd-zh-cn=y
CONFIG_PACKAGE_luci-i18n-firewall-zh-cn=y
EOF
            if [ "${FW_VERSION%%.*}" -ge 25 ]; then
                echo "CONFIG_PACKAGE_luci-i18n-package-manager-zh-cn=y"
            else
                echo "CONFIG_PACKAGE_luci-i18n-opkg-zh-cn=y"
            fi
        fi

        if [ "$ENABLE_ALPHA_THEME" = "true" ]; then
            cat <<'EOF'
# Alpha theme
CONFIG_PACKAGE_luci-theme-alpha=y
CONFIG_PACKAGE_luci-app-alpha-config=y
EOF
        fi

        if [ "$FAST_BUILD" = "true" ]; then
            cat <<'EOF'
# Fast build: disable unselected =m kmods (all =y R3S hardware/app kmods remain intact) & enable ccache
# CONFIG_ALL_KMODS is not set
# CONFIG_ALL_NONSHARED is not set
# Skip building host LLVM BPF toolchain (~3h saved on GitHub runner); libbpf only needs libelf
CONFIG_BPF_TOOLCHAIN_NONE=y
# CONFIG_BPF_TOOLCHAIN_BUILD_LLVM is not set
# CONFIG_SDK_LLVM_BPF is not set
# CONFIG_USE_LLVM_BUILD is not set
CONFIG_CCACHE=y
EOF
        fi
    } > "$out_file"
    echo "==> Wrote $out_file"
}

for cfg_dir in configs/rockchip configs/rockchip-docker; do
    if [ -d "$cfg_dir" ]; then
        write_user_config "${cfg_dir}/06-user-custom"
    fi
done

# Overlay software-only files into friendlywrt/files/
mkdir -p friendlywrt/files/etc/uci-defaults friendlywrt/files/etc/config
cp -f ../files/etc/uci-defaults/99-custom.sh friendlywrt/files/etc/uci-defaults/99-custom.sh
chmod 755 friendlywrt/files/etc/uci-defaults/99-custom.sh

printf '%s\n' "$ROUTER_IP" > friendlywrt/files/etc/config/custom_router_ip.txt
cat > friendlywrt/files/etc/config/pppoe-settings <<EOF
enable_pppoe=${ENABLE_PPPOE}
pppoe_account=${PPPOE_ACCOUNT}
pppoe_password=${PPPOE_PASSWORD}
EOF

# Bundle Mihomo Smart (clash_meta) core + GeoIP/GeoSite when OpenClash is enabled
if [ "$ENABLE_OPENCLASH" = "true" ]; then
    echo "==> Downloading Mihomo Smart clash_meta core and GeoIP/GeoSite..."
    mkdir -p friendlywrt/files/etc/openclash/core
    curl -fsSL --retry 3 --retry-delay 2 \
        "https://raw.githubusercontent.com/vernesong/OpenClash/core/master/smart/clash-linux-arm64.tar.gz" \
        | tar xOvz > friendlywrt/files/etc/openclash/core/clash_meta
    chmod 755 friendlywrt/files/etc/openclash/core/clash_meta
    curl -fsSL --retry 3 --retry-delay 2 \
        "https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat" \
        -o friendlywrt/files/etc/openclash/GeoIP.dat
    curl -fsSL --retry 3 --retry-delay 2 \
        "https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat" \
        -o friendlywrt/files/etc/openclash/GeoSite.dat
fi

echo "==> custome_config.sh completed (hardware/kernel/U-Boot/DTS/kmod configs untouched)."
