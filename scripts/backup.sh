#!/usr/bin/env bash
# Respaldo de la bóveda: copia consistente de la base SQLite (en caliente)
# más el resto de /etc/bitwarden (claves del servidor, adjuntos) y la CA de Caddy.
#
# Uso: sudo scripts/backup.sh [directorio_destino]   (por defecto ./backups)
#
# El contenido del vault ya está cifrado del lado del cliente, pero el archivo
# también incluye claves del servidor: guardarlo con permisos 600 y fuera del repo.

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATOS="$REPO/data"
DESTINO="${1:-$REPO/backups}"
FECHA="$(date +%Y%m%d-%H%M%S)"

[[ $EUID -eq 0 ]] || { echo "ejecutar con sudo" >&2; exit 1; }
[[ -f "$DATOS/bitwarden/vault.db" ]] || { echo "no se encontró vault.db" >&2; exit 1; }

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# .backup usa la API de respaldo de SQLite: copia coherente aunque el servidor escriba.
sqlite3 "$DATOS/bitwarden/vault.db" ".backup '$tmp/vault.db'"

umask 077
install -d -m 700 "$DESTINO"
archivo="$DESTINO/boveda-$FECHA.tar.gz"
tar -czf "$archivo" \
	--exclude='bitwarden/vault.db' --exclude='bitwarden/vault.db-*' \
	-C "$DATOS" bitwarden caddy \
	-C "$tmp" vault.db
sha256sum "$archivo" > "$archivo.sha256"

echo "Respaldo: $archivo"
cat "$archivo.sha256"
