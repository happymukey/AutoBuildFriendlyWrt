#!/bin/sh
# FriendlyWrt first-boot customization script (/etc/uci-defaults/99-custom.sh)
# NOTE: Pure UCI software network configuration (zero kernel/DTB/u-boot/driver edits).
# Default side-router mode (enable_pppoe != yes) matches NanoPi R3S physical cabling:
#   - Physical WAN port (eth0, fe010000.ethernet) -> br-lan static IP (192.168.2.254), DHCP server off
#   - Physical LAN port (eth1, PCIe 0000:01:00.0) -> isolated IPTV DHCP interface (no default route/DNS)
# Private IPTV parameters (macaddr/clientid/vendorid) are intentionally omitted from the public repo
# and should be restored from the user's private backup.

LOGFILE="/etc/config/uci-defaults-log.txt"
echo "Starting 99-custom.sh at $(date)" >>"$LOGFILE"

# Android connectivity check domain mapping
uci add dhcp domain >/dev/null
uci set "dhcp.@domain[-1].name=time.android.com"
uci set "dhcp.@domain[-1].ip=203.107.6.88"

# Read custom LAN IP (default 192.168.2.254)
IP_VALUE_FILE="/etc/config/custom_router_ip.txt"
if [ -f "$IP_VALUE_FILE" ]; then
    CUSTOM_IP="$(tr -d ' \r\n' < "$IP_VALUE_FILE")"
else
    CUSTOM_IP="192.168.2.254"
fi
[ -n "$CUSTOM_IP" ] || CUSTOM_IP="192.168.2.254"
GW_IP="$(echo "$CUSTOM_IP" | awk -F. '{print $1"."$2"."$3".1"}')"

# Read optional PPPoE settings
ENABLE_PPPOE="no"
PPPOE_ACCOUNT=""
PPPOE_PASSWORD=""
SETTINGS_FILE="/etc/config/pppoe-settings"
if [ -f "$SETTINGS_FILE" ]; then
    # shellcheck disable=SC1090
    . "$SETTINGS_FILE"
    ENABLE_PPPOE="${enable_pppoe:-no}"
    PPPOE_ACCOUNT="${pppoe_account:-}"
    PPPOE_PASSWORD="${pppoe_password:-}"
fi

if [ "$ENABLE_PPPOE" = "yes" ] && [ -n "$PPPOE_ACCOUNT" ] && [ -n "$PPPOE_PASSWORD" ]; then
    # Optional main-router PPPoE mode: keep FriendlyElec default wan=eth0, lan=eth1
    uci set network.wan.proto='pppoe'
    uci set network.wan.username="$PPPOE_ACCOUNT"
    uci set network.wan.password="$PPPOE_PASSWORD"
    uci set network.wan.peerdns='1'
    uci set network.wan.auto='1'
    uci -q set network.wan6.proto='none'
    uci set network.lan.proto='static'
    uci set network.lan.ipaddr="$CUSTOM_IP"
    uci set network.lan.netmask='255.255.255.0'
    echo "Main-router PPPoE mode configured (LAN=$CUSTOM_IP)" >>"$LOGFILE"
else
    # Default side-router mode: eth0 (physical WAN) -> br-lan, eth1 (physical LAN) -> isolated IPTV
    uci -q delete network.wan || true
    uci -q delete network.wan6 || true

    BR_SEC="$(uci show network | awk -F '[.=]' '/\.name=.br-lan.$/ {print $2; exit}')"
    if [ -z "$BR_SEC" ]; then
        BR_SEC="$(uci add network device)"
        uci set "network.${BR_SEC}.name=br-lan"
        uci set "network.${BR_SEC}.type=bridge"
    fi
    uci -q delete "network.${BR_SEC}.ports" || true
    uci add_list "network.${BR_SEC}.ports=eth0"

    uci set network.lan.device='br-lan'
    uci set network.lan.proto='static'
    uci set network.lan.ipaddr="$CUSTOM_IP"
    uci set network.lan.netmask='255.255.255.0'
    uci set network.lan.gateway="$GW_IP"
    uci set network.lan.delegate='0'
    uci -q delete network.lan.dns || true
    uci add_list network.lan.dns='61.139.2.69'
    uci add_list network.lan.dns='202.98.96.68'

    # Disable LAN DHCP server so first boot does not conflict with the main router
    uci -q set dhcp.lan.ignore='1' || true

    # Configure eth1 (physical LAN port) as isolated IPTV interface (igmpv2, no default route/DNS)
    ETH1_SEC="$(uci show network | awk -F '[.=]' '/\.name=.eth1.$/ {print $2; exit}')"
    if [ -z "$ETH1_SEC" ]; then
        ETH1_SEC="$(uci add network device)"
        uci set "network.${ETH1_SEC}.name=eth1"
    fi
    uci set "network.${ETH1_SEC}.igmpversion=2"

    uci set network.IPTV='interface'
    uci set network.IPTV.proto='dhcp'
    uci set network.IPTV.device='eth1'
    uci set network.IPTV.defaultroute='0'
    uci set network.IPTV.peerdns='0'
    uci set network.IPTV.metric='50'

    echo "Side-router mode configured: eth0->br-lan($CUSTOM_IP gw=$GW_IP, DHCP off), eth1->IPTV" >>"$LOGFILE"
fi

uci commit dhcp
uci commit network

# Allow ttyd and SSH access from all interfaces
uci -q delete ttyd.@ttyd[0].interface || true
uci -q commit ttyd || true
uci -q set dropbear.@dropbear[0].Interface='' || true
uci -q commit dropbear || true

echo "Finished 99-custom.sh at $(date)" >>"$LOGFILE"
exit 0
