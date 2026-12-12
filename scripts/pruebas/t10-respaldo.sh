#!/usr/bin/env bash
# T10 — Respaldo y restauración.
# 1) respalda, 2) verifica el hash del respaldo, 3) simula pérdida borrando un
# ítem, 4) restaura, 5) comprueba que la bóveda volvió igual.
# Doble red de seguridad: el respaldo se verifica ANTES de tocar nada, y
# restaurar.sh además guarda una copia del estado previo.
set -u

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DB="$REPO/data/bitwarden/vault.db"

echo "== Estado inicial"
N0=$(sqlite3 "$DB" "SELECT count(*) FROM Cipher;")
echo "   ítems en la bóveda: $N0"

echo
echo "== 1) Respaldo (scripts/backup.sh)"
"$REPO/scripts/backup.sh"
ARCH=$(ls -t "$REPO/backups"/boveda-*.tar.gz | head -1)

echo
echo "== 2) Verificación de integridad del respaldo (sha256)"
( cd "$(dirname "$ARCH")" && sha256sum -c "$(basename "$ARCH").sha256" )

echo
echo "== 3) Simulamos una pérdida de datos: borramos un ítem"
VICTIMA=$(sqlite3 "$DB" "SELECT Id FROM Cipher LIMIT 1;")
(cd "$REPO" && docker compose stop bitwarden >/dev/null 2>&1)
sqlite3 "$DB" "DELETE FROM Cipher WHERE Id='$VICTIMA';"
N1=$(sqlite3 "$DB" "SELECT count(*) FROM Cipher;")
echo "   borrado el ítem $VICTIMA -> ahora hay $N1 (había $N0)"

echo
echo "== 4) Restauración (scripts/restaurar.sh)"
"$REPO/scripts/restaurar.sh" "$ARCH"

echo
echo "== 5) Estado después de restaurar"
sleep 3
N2=$(sqlite3 "$DB" "SELECT count(*) FROM Cipher;")
VUELVE=$(sqlite3 "$DB" "SELECT count(*) FROM Cipher WHERE Id='$VICTIMA';")
echo "   ítems ahora: $N2 (inicial: $N0)"
if [[ "$N2" -eq "$N0" && "$VUELVE" -eq 1 ]]; then
	echo "   RESULTADO: la bóveda volvió intacta y el ítem borrado reapareció. OK"
else
	echo "   RESULTADO: algo no coincide; revisar (hay copia en data.antes-de-restaurar-*)"
fi
