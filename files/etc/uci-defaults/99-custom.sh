#!/bin/sh
# FriendlyWrt first-boot customization script (/etc/uci-defaults/99-custom.sh)
# NOTE: Intentionally does NOT modify FriendlyElec hardware interface mappings
# (eth0/eth1/br-lan ports, u-boot, kernel, or DTB). Only applies LAN IP,
# optional PPPoE, NTP/Android domain helper, and management access settings.

LOGFILE="/etc/config/uci-defaults-log.txt"
echo "Starting 99-custom.sh at $(date)" >>"$LOGFILE"

# Android connectivity check domain mapping
uci add dhcp domain >/dev/null
uci set "dhcp.@domain[-1].name=time.android.com"
uci set "dhcp.@domain[-1].ip=203.107.6.88"
uci commit dhcp

# Custom LAN static IP (keep FriendlyElec default br-lan/eth port bindings untouched)
IP_VALUE_FILE="/etc/config/custom_router_ip.txt"
if [ -f "$IP_VALUE_FILE" ]; then
    CUSTOM_IP="$(tr -d ' \r\n' < "$IP_VALUE_FILE")"
else
    CUSTOM_IP="192.168.2.254"
fi
if [ -n "$CUSTOM_IP" ]; then
    uci set network.lan.proto='static'
    uci set network.lan.ipaddr="$CUSTOM_IP"
    uci set network.lan.netmask='255.255.255.0'
    echo "Set LAN IP to $CUSTOM_IP (preserving official port mapping)" >>"$LOGFILE"
fi

# Optional PPPoE settings (written by build workflow only when enabled)
SETTINGS_FILE="/etc/config/pppoe-settings"
if [ -f "$SETTINGS_FILE" ]; then
    # shellcheck disable=SC1090
    . "$SETTINGS_FILE"
    if [ "${enable_pppoe:-no}" = "yes" ] && [ -n "${pppoe_account:-}" ] && [ -n "${pppoe_password:-}" ]; then
        uci set network.wan.proto='pppoe'
        uci set network.wan.username="$pppoe_account"
        uci set network.wan.password="$pppoe_password"
        uci set network.wan.peerdns='1'
        uci set network.wan.auto='1'
        uci -q set network.wan6.proto='none'
        echo "PPPoE configured for WAN" >>"$LOGFILE"
    fi
fi
uci commit network

# Allow ttyd and SSH access from all interfaces
uci -q delete ttyd.@ttyd[0].interface || true
uci -q commit ttyd || true
uci -q set dropbear.@dropbear[0].Interface='' || true
uci -q commit dropbear || true

echo "Finished 99-custom.sh at $(date)" >>"$LOGFILE"
exit 0
