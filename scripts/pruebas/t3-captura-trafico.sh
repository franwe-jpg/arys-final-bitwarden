#!/usr/bin/env bash
# T3 — Cifrado en tránsito.
# Captura a la vez en wlan0 (lo que ve la Wi-Fi) y en wg0 (dentro del túnel)
# mientras se hace un login desde el iPhone. Genera dos .pcap para abrir en
# Wireshark y muestra un resumen con tshark.
set -u

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="$REPO/evidencias/T3"
install -d -m 755 "$OUT"
PW="$OUT/t3-wlan0.pcap"   # lo que ve la Wi-Fi
PG="$OUT/t3-wg0.pcap"     # dentro del túnel
SEG=25

echo "== Capturando $SEG s en wlan0 (Wi-Fi) y wg0 (túnel)"
tcpdump -i wlan0 -w "$PW" "udp port 51820" >/dev/null 2>&1 &  P1=$!
tcpdump -i wg0   -w "$PG" "tcp port 443"    >/dev/null 2>&1 &  P2=$!
sleep 2
echo
echo "  >>> AHORA: en el iPhone, hacé un login en el web vault (o abrí la app y"
echo "      deslizá para sincronizar). Tenés unos $((SEG-2)) segundos."
sleep $((SEG-2))
kill "$P1" "$P2" 2>/dev/null; wait 2>/dev/null

echo
echo "===================== wlan0 (lo que ve la Wi-Fi) ====================="
echo "-- Jerarquía de protocolos (todo debería ser WireGuard sobre UDP):"
tshark -r "$PW" -q -z io,phs 2>/dev/null | sed -n '/Protocol Hierarchy/,/^$/p'
echo "-- ¿Aparece el nombre del sitio (SNI) o algo de HTTP/TLS?"
n=$(tshark -r "$PW" -Y 'tls || http' 2>/dev/null | wc -l)
echo "   paquetes TLS/HTTP visibles en wlan0: $n  (debería ser 0)"

echo
echo "===================== wg0 (dentro del túnel) ========================="
echo "-- Jerarquía de protocolos (debería verse TLS sobre TCP):"
tshark -r "$PG" -q -z io,phs 2>/dev/null | sed -n '/Protocol Hierarchy/,/^$/p'
echo "-- Versión de TLS y SNI del saludo (si se entró por nombre):"
tshark -r "$PG" -Y 'tls.handshake.type==1' -T fields \
	-e tls.handshake.version -e tls.handshake.extensions_server_name 2>/dev/null | head -3

echo
echo "pcaps para abrir en Wireshark:"
echo "  $PW"
echo "  $PG"
