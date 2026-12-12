#!/usr/bin/env bash
# T9 — Autenticación de dispositivos en WireGuard.
# Crea una interfaz de prueba (wgtest) con una clave que el servidor NO conoce,
# intenta el handshake (debe fallar), registra la clave en wg0 y reintenta
# (debe funcionar). No toca el peer del iPhone. Limpia todo al salir.
set -u

SRV_PUB=$(cat /etc/wireguard/servidor.pub)
INTRUSO_KEY=$(wg genkey)
INTRUSO_PUB=$(printf '%s' "$INTRUSO_KEY" | wg pubkey)

limpiar() {
	wg set wg0 peer "$INTRUSO_PUB" remove 2>/dev/null
	ip link del wgtest 2>/dev/null
}
trap limpiar EXIT

echo "== Clave del intruso (no está en el servidor):"
echo "   $INTRUSO_PUB"

# Interfaz de prueba: su clave es la del intruso; apunta al servidor por loopback.
ip link add wgtest type wireguard
wg set wgtest private-key <(printf '%s' "$INTRUSO_KEY") \
	peer "$SRV_PUB" endpoint 127.0.0.1:51820 allowed-ips 10.9.0.1/32
ip addr add 10.9.0.2/32 dev wgtest
ip link set wgtest up
ip route add 10.9.0.1/32 dev wgtest 2>/dev/null

echo
echo "== PARTE A: la clave NO está registrada en el servidor"
ping -c2 -W1 10.9.0.1 >/dev/null 2>&1   # dispara el intento de handshake
sleep 2
echo -n "   latest handshake: "
wg show wgtest latest-handshakes | awk '{print ($2==0 || $2=="")?"(ninguno) -> RECHAZADO":$2" -> aceptado"}'

echo
echo "== Registramos la clave del intruso en wg0 (como haría agregar-peer.sh)"
wg set wg0 peer "$INTRUSO_PUB" allowed-ips 10.9.0.2/32

echo "== PARTE B: la MISMA interfaz, ahora con la clave registrada"
ping -c2 -W1 10.9.0.1 >/dev/null 2>&1
sleep 2
echo -n "   latest handshake: "
ts=$(wg show wgtest latest-handshakes | awk '{print $2}')
if [[ "${ts:-0}" -gt 0 ]]; then
	echo "hace $(( $(date +%s) - ts )) s -> ACEPTADO"
else
	echo "(ninguno)"
fi

echo
echo "== Peers reales en wg0 (el del iPhone sigue intacto):"
wg show wg0 | grep -A1 '^peer' | grep -E 'peer|allowed'
echo
echo "(al salir se borran la interfaz de prueba y el peer del intruso)"
