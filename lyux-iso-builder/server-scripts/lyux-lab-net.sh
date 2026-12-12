#!/usr/bin/env bash
# Réseau lab VirtualBox : IP fixe 192.168.10.1, Samba AD = DNS (port 53),
# dnsmasq = DHCP uniquement (port=0). Idempotent.
set -euo pipefail

# shellcheck source=../lib/lyux-shlib.sh
if [[ -f /usr/local/lib/lyux/lyux-shlib.sh ]]; then
    # shellcheck disable=SC1091
    source /usr/local/lib/lyux/lyux-shlib.sh
elif [[ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/lyux-shlib.sh" ]]; then
    # shellcheck disable=SC1091
    source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/lyux-shlib.sh"
else
    echo "ERREUR : lyux-shlib.sh introuvable" >&2
    exit 1
fi

lyux_need_root

LAB_IP="${LYUX_LAB_IP:-192.168.10.1}"
LAB_PREFIX="${LYUX_LAB_PREFIX:-24}"
LAB_POOL_START="${LYUX_LAB_POOL_START:-192.168.10.100}"
LAB_POOL_END="${LYUX_LAB_POOL_END:-192.168.10.200}"

detect_lab_if() {
    if [[ -n "${LYUX_LAB_IF:-}" ]]; then
        printf '%s\n' "${LYUX_LAB_IF}"
        return 0
    fi
    local iface
    iface="$(ip -4 -o addr show | awk -v ip="${LAB_IP}" '$4 ~ "^" ip "/" { print $2; exit }')"
    if [[ -n "${iface}" ]]; then
        printf '%s\n' "${iface}"
        return 0
    fi
    local def
    def="$(ip -4 route show default 2>/dev/null | awk '{ print $5; exit }')"
    iface="$(ip -br link | awk -v d="${def:-}" '
        $1 == "lo" { next }
        {
            iface=$1
            sub(/@.*/, "", iface)
            if (iface == d) next
            if ($2 ~ /UP/) { print iface; exit }
        }')"
    if [[ -n "${iface}" ]]; then
        printf '%s\n' "${iface}"
        return 0
    fi
    iface="$(ip -br link | awk '
        $1 == "lo" { next }
        { iface=$1; sub(/@.*/, "", iface); print iface; exit }')"
    [[ -n "${iface}" ]] || lyux_die "aucune interface lab détectable (LYUX_LAB_IF)"
    printf '%s\n' "${iface}"
}

LAB_IF="$(detect_lab_if)"
echo "Interface lab : ${LAB_IF} → ${LAB_IP}/${LAB_PREFIX}"

mkdir -p /etc/network/interfaces.d
cat > /etc/network/interfaces.d/lyux-lab << EOF
auto ${LAB_IF}
iface ${LAB_IF} inet static
    address ${LAB_IP}
    netmask 255.255.255.0
EOF
chmod 644 /etc/network/interfaces.d/lyux-lab

if ! ip -4 addr show dev "${LAB_IF}" | grep -qF "${LAB_IP}/"; then
    ip link set "${LAB_IF}" up
    ip addr add "${LAB_IP}/${LAB_PREFIX}" dev "${LAB_IF}"
fi

# Samba AD doit posséder le port 53 : couper le stub systemd-resolved.
if [[ -d /etc/systemd ]]; then
    mkdir -p /etc/systemd/resolved.conf.d
    cat > /etc/systemd/resolved.conf.d/lyux.conf << 'EOF'
[Resolve]
DNSStubListener=no
EOF
    chmod 644 /etc/systemd/resolved.conf.d/lyux.conf
    if systemctl list-unit-files systemd-resolved.service >/dev/null 2>&1; then
        systemctl restart systemd-resolved 2>/dev/null || true
    fi
fi

if [[ -L /etc/resolv.conf ]] && [[ "$(readlink -f /etc/resolv.conf)" == *systemd* ]]; then
    rm -f /etc/resolv.conf
fi
cat > /etc/resolv.conf << 'EOF'
search lyux.lan
nameserver 127.0.0.1
EOF
chmod 644 /etc/resolv.conf

mkdir -p /etc/dnsmasq.d
if [[ -f /etc/dnsmasq.conf ]] && grep -q '^#conf-dir=/etc/dnsmasq.d' /etc/dnsmasq.conf; then
    sed -i 's|^#conf-dir=/etc/dnsmasq.d,*.conf|conf-dir=/etc/dnsmasq.d,*.conf|' /etc/dnsmasq.conf
fi
cat > /etc/dnsmasq.d/lyux-lab.conf << EOF
# DHCP seul — le DNS est Samba AD (port 53).
port=0
interface=${LAB_IF}
bind-interfaces
domain=lyux.lan
dhcp-range=${LAB_POOL_START},${LAB_POOL_END},255.255.255.0,12h
dhcp-option=3,${LAB_IP}
dhcp-option=6,${LAB_IP}
EOF
chmod 644 /etc/dnsmasq.d/lyux-lab.conf

if command -v ufw >/dev/null 2>&1; then
    ufw allow in on "${LAB_IF}" proto udp port 67 comment 'DHCP lab' || true
    ufw allow in on "${LAB_IF}" proto udp port 53 comment 'DNS AD' || true
    ufw allow in on "${LAB_IF}" proto tcp port 53 comment 'DNS AD' || true
    ufw allow in on "${LAB_IF}" proto tcp port 8091 comment 'provision lab' || true
fi

if command -v dnsmasq >/dev/null 2>&1; then
    systemctl enable dnsmasq
    systemctl restart dnsmasq
    lyux_check "dnsmasq DHCP actif" systemctl is-active --quiet dnsmasq
else
    echo "ℹ️ dnsmasq absent : DHCP lab non démarré (paquet à installer)."
fi

ip -4 addr show dev "${LAB_IF}" | grep -qF "${LAB_IP}/" || lyux_die "IP ${LAB_IP} absente sur ${LAB_IF}"
lyux_ok "réseau lab ${LAB_IF} ${LAB_IP}/${LAB_PREFIX}"
echo "Critère : ip -4 addr show | grep -q '${LAB_IP}/' && echo OK || echo KO"
