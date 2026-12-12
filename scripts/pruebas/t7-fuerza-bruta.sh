#!/usr/bin/env bash
# T7 — Fuerza bruta y fail2ban.
# Dispara varios logins fallidos contra el servidor desde la propia notebook
# (IP 10.8.0.1 en la VPN). fail2ban lee el log de Caddy y bloquea esa IP.
# Al final la desbloquea para no quedar sin acceso.
#
# OJO: bloquea a 10.8.0.1 (la notebook), no al iPhone (10.8.0.2).
set -u

JAIL=bitwarden-caddy
IP=10.8.0.1
CERT=/home/fsoler/arys-raiz.crt
TOKEN=https://10.8.0.1/identity/connect/token

desbloquear() {
	echo
	echo "== Desbloqueo final (por las dudas)"
	fail2ban-client set "$JAIL" unbanip "$IP" 2>/dev/null
}
trap desbloquear EXIT

echo "== Estado inicial de fail2ban"
fail2ban-client status "$JAIL" | grep -E 'Currently banned|Banned IP|Total failed'

echo
echo "== Disparamos 6 logins fallidos (contraseña incorrecta)"
for i in $(seq 1 6); do
	code=$(curl -s -o /dev/null -w '%{http_code}' --cacert "$CERT" --max-time 5 \
		--data 'grant_type=password&username=test@arys.internal&password=incorrecta123&scope=api%20offline_access&client_id=web' \
		"$TOKEN" 2>/dev/null)
	echo "   intento $i -> HTTP $code"
done

echo
echo "== Esperamos a que fail2ban procese el log..."
for _ in $(seq 1 25); do
	if fail2ban-client get "$JAIL" banip 2>/dev/null | grep -q "$IP"; then break; fi
	sleep 1
done

echo "== Estado de fail2ban tras los intentos"
fail2ban-client status "$JAIL" | grep -E 'Currently banned|Banned IP|Total failed'
echo "== Regla de bloqueo en nftables (tabla de fail2ban)"
nft list ruleset 2>/dev/null | grep -iE "$IP" | head -3

echo
echo "== ¿La IP bloqueada puede llegar al 443?"
code=$(curl -s -o /dev/null -w '%{http_code}' --cacert "$CERT" --max-time 5 https://10.8.0.1/alive 2>/dev/null)
echo "   curl a la bóveda -> ${code:-sin respuesta (bloqueado)}"

echo
echo "== Desbloqueamos la IP"
fail2ban-client set "$JAIL" unbanip "$IP" 2>/dev/null
sleep 1
code=$(curl -s -o /dev/null -w '%{http_code}' --cacert "$CERT" --max-time 5 https://10.8.0.1/alive 2>/dev/null)
echo "   curl a la bóveda tras el desbloqueo -> $code"
trap - EXIT
