#!/usr/bin/env bash
# Restaura un respaldo creado por backup.sh. Detiene los contenedores,
# reemplaza ./data (dejando una copia de lo anterior) y los vuelve a levantar.
#
# Uso: sudo scripts/restaurar.sh <archivo.tar.gz>

set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DATOS="$REPO/data"

[[ $EUID -eq 0 ]] || { echo "ejecutar con sudo" >&2; exit 1; }
[[ $# -eq 1 && -f "$1" ]] || { echo "uso: $0 <archivo.tar.gz>" >&2; exit 1; }
archivo="$1"

if [[ -f "$archivo.sha256" ]]; then
	(cd "$(dirname "$archivo")" && sha256sum -c "$(basename "$archivo").sha256")
fi

cd "$REPO"
docker compose down

if [[ -d "$DATOS" ]]; then
	anterior="$DATOS.antes-de-restaurar-$(date +%Y%m%d-%H%M%S)"
	mv "$DATOS" "$anterior"
	echo "Datos anteriores movidos a $anterior"
fi

umask 077
install -d -m 700 "$DATOS"
tar -xzf "$archivo" -C "$DATOS"
mv "$DATOS/vault.db" "$DATOS/bitwarden/vault.db"

docker compose up -d
echo "Restaurado desde $archivo"
