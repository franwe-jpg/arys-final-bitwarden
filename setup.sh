#!/usr/bin/env bash
# Configuración del host (Kali): paquetes, WireGuard, firewall, fail2ban y
# contenedores. Idempotente: se puede volver a ejecutar sin romper nada.
#
# Uso: sudo ./setup.sh [paso...]
#   pasos: paquetes wireguard firewall fail2ban servicios   (por defecto, todos)

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WG_DIR=/etc/wireguard
WG_CONF="$WG_DIR/wg0.conf"
WG_ADDR=10.8.0.1/24
WG_PORT=51820

log() { printf '\n==> %s\n' "$*"; }

# Carpetas de logs montadas en los contenedores. /var/log/caddy queda root:adm
# con setgid: los archivos nuevos heredan el grupo adm y se leen sin sudo.
#
# /var/log/bitwarden: el contenedor la pasa a su propio usuario (uid 911) y
# escribe los archivos con 644. El log de nginx guarda URLs con el token de
# acceso de la sesión, así que nadie fuera del dueño puede entrar a la carpeta
# (750). Al grupo adm se le da lectura con una ACL, que sobrevive al chown que
# hace el contenedor al arrancar; la "d:" es la ACL por defecto, que heredan
# los archivos nuevos.
carpetas_logs() {
	install -d -m 2750 -o root -g adm /var/log/caddy
	install -d -m 750 /var/log/bitwarden
	chmod -R o-rwx /var/log/bitwarden
	setfacl -R -m g:adm:rX -m d:g:adm:rX /var/log/bitwarden
	touch /var/log/caddy/access.log
	chgrp adm /var/log/caddy/access.log*
	chmod 640 /var/log/caddy/access.log*
}
die() { printf 'error: %s\n' "$*" >&2; exit 1; }

[[ $EUID -eq 0 ]] || die "ejecutar con sudo"

paquetes() {
	log "Instalando paquetes"
	apt-get update
	apt-get install -y docker.io docker-compose wireguard-tools fail2ban \
		nftables sqlite3 qrencode acl
	systemctl enable --now docker
	# No se agrega el usuario al grupo docker: equivale a dar root sin sudo.
}

wireguard() {
	log "Configurando WireGuard (wg0)"
	install -d -m 700 "$WG_DIR"
	if [[ -f "$WG_CONF" ]]; then
		echo "$WG_CONF ya existe, no se toca"
	else
		umask 077
		wg genkey | tee "$WG_DIR/servidor.key" | wg pubkey > "$WG_DIR/servidor.pub"
		cat > "$WG_CONF" <<-EOF
		[Interface]
		Address    = $WG_ADDR
		ListenPort = $WG_PORT
		PrivateKey = $(cat "$WG_DIR/servidor.key")
		EOF
		echo "Clave pública del servidor: $(cat "$WG_DIR/servidor.pub")"
	fi
	systemctl enable --now wg-quick@wg0
}

firewall() {
	log "Aplicando firewall (tabla inet arys)"
	install -d /etc/arys
	install -m 644 "$REPO/firewall/arys.nft" /etc/arys/arys.nft
	nft -f /etc/arys/arys.nft
	# Unidad propia: no se usa nftables.service porque su configuración por
	# defecto hace "flush ruleset" y borraría las reglas de Docker.
	cat > /etc/systemd/system/arys-firewall.service <<-'EOF'
	[Unit]
	Description=Firewall ARyS (nftables, tabla inet arys)
	Before=network-pre.target
	Wants=network-pre.target

	[Service]
	Type=oneshot
	ExecStart=/usr/sbin/nft -f /etc/arys/arys.nft
	ExecStop=/usr/sbin/nft delete table inet arys
	RemainAfterExit=yes

	[Install]
	WantedBy=multi-user.target
	EOF
	systemctl daemon-reload
	systemctl enable arys-firewall.service
	systemctl start arys-firewall.service
}

fail2ban() {
	log "Configurando fail2ban"
	carpetas_logs
	install -m 644 "$REPO/fail2ban/filter.d/bitwarden-caddy.conf" /etc/fail2ban/filter.d/
	install -m 644 "$REPO/fail2ban/jail.d/bitwarden.local" /etc/fail2ban/jail.d/
	systemctl enable fail2ban
	systemctl restart fail2ban
	# El servidor tarda un momento en crear su socket después del restart.
	for _ in $(seq 1 15); do
		fail2ban-client ping >/dev/null 2>&1 && break
		sleep 1
	done
	fail2ban-client status bitwarden-caddy
}

servicios() {
	log "Levantando contenedores"
	[[ -f "$REPO/.env" ]] || die "falta .env (copiar .env.example y completar)"
	carpetas_logs
	install -d -m 700 "$REPO/data"
	(cd "$REPO" && docker compose up -d)
	docker compose -f "$REPO/docker-compose.yml" ps
	echo
	echo "Certificado raíz para instalar en los clientes:"
	echo "  $REPO/data/caddy/caddy/pki/authorities/local/root.crt"
	echo "(aparece después de la primera conexión HTTPS o unos segundos tras el arranque)"
}

pasos=("$@")
[[ ${#pasos[@]} -gt 0 ]] || pasos=(paquetes wireguard firewall fail2ban servicios)

for paso in "${pasos[@]}"; do
	case "$paso" in
		paquetes|wireguard|firewall|fail2ban|servicios) "$paso" ;;
		*) die "paso desconocido: $paso" ;;
	esac
done

log "Listo"
