#!/usr/bin/env bash
# Da de alta un dispositivo en la VPN: genera sus claves, lo agrega a wg0
# (en caliente y en el archivo) e imprime su configuración y un QR.
#
# Uso: sudo scripts/agregar-peer.sh <nombre> [endpoint]
#   endpoint: IP o nombre de la notebook en la red actual (por defecto, la IP
#             de la interfaz con ruta por defecto).

set -euo pipefail

WG_DIR=/etc/wireguard
WG_CONF="$WG_DIR/wg0.conf"
WG_PORT=51820
PREFIJO=10.8.0

die() { printf 'error: %s\n' "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "ejecutar con sudo"
[[ $# -ge 1 ]] || die "uso: $0 <nombre> [endpoint]"
nombre="$1"
[[ "$nombre" =~ ^[a-z0-9-]+$ ]] || die "nombre: solo minúsculas, números y guiones"
[[ -f "$WG_CONF" ]] || die "no existe $WG_CONF (correr setup.sh wireguard)"

dir="$WG_DIR/peers/$nombre"
[[ ! -e "$dir" ]] || die "el peer '$nombre' ya existe"

endpoint="${2:-$(ip -4 route get 1.1.1.1 | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}')}"

# Primera IP libre entre .2 y .254.
ip=""
for n in $(seq 2 254); do
	if ! grep -q "AllowedIPs *= *$PREFIJO.$n/32" "$WG_CONF"; then
		ip="$PREFIJO.$n"
		break
	fi
done
[[ -n "$ip" ]] || die "no quedan IPs libres"

umask 077
install -d -m 700 "$dir"
wg genkey | tee "$dir/privada.key" | wg pubkey > "$dir/publica.key"
wg genpsk > "$dir/psk.key"

cat >> "$WG_CONF" <<EOF

[Peer]
# $nombre
PublicKey    = $(cat "$dir/publica.key")
PresharedKey = $(cat "$dir/psk.key")
AllowedIPs   = $ip/32
EOF

# Aplicar sin cortar los túneles activos.
wg set wg0 peer "$(cat "$dir/publica.key")" \
	preshared-key "$dir/psk.key" allowed-ips "$ip/32"

cat > "$dir/$nombre.conf" <<EOF
[Interface]
PrivateKey = $(cat "$dir/privada.key")
Address    = $ip/32

[Peer]
PublicKey    = $(cat "$WG_DIR/servidor.pub")
PresharedKey = $(cat "$dir/psk.key")
Endpoint     = $endpoint:$WG_PORT
AllowedIPs   = 10.8.0.1/32
PersistentKeepalive = 25
EOF

echo "Peer '$nombre' → $ip"
echo "Configuración: $dir/$nombre.conf"
if command -v qrencode >/dev/null; then
	qrencode -t ansiutf8 < "$dir/$nombre.conf"
fi
