# Resultados de las pruebas

Registro de lo que se fue corriendo. El procedimiento de cada prueba está en
`plan-de-pruebas.md`. Formato: esperado / obtenido / conclusión. Las capturas y
salidas completas se guardan aparte (carpeta `evidencias/`, fuera del repo).

## T4 — Cadena de confianza TLS · HECHA (2026-12-12)

**Procedimiento:** `openssl s_client` contra `10.8.0.1:443` con SNI
`boveda.arys.internal`, sin y con la raíz (`~/arys-raiz.crt`).

**Obtenido:**
- Sin la raíz: `Verify return code: 20 (unable to get local issuer certificate)`.
- Con la raíz: `Verify return code: 0 (ok)`.
- Cadena: hoja (SAN `boveda.arys.internal`) → `Caddy Local Authority - ECC
  Intermediate` → `Caddy Local Authority - 2026 ECC Root`.
- Hoja válida 12 h (ej.: emitida 19:00, vence 07:00 del día siguiente).

**Conclusión:** la cadena valida solo contra nuestra raíz. Un certificado que no
termine en esa raíz es rechazado (sirve de base para el punto MITM de T3/T4). La
vida corta de la hoja limita la ventana si se filtrara su clave.

**Pendiente del mismo tema:** repetir por IP (`-connect 10.8.0.1 -servername
10.8.0.1`, SAN `IP Address:10.8.0.1`), que es como entra el iPhone; ya verificado
informalmente que da `0 (ok)`.

## T5 — Zero-knowledge · HECHA (2026-12-12)

**Procedimiento:** abrir `data/bitwarden/vault.db` con `sqlite3` y mirar la
columna `Data` de `Cipher`. Buscar con `grep` un valor que sí está cargado.

**Obtenido:**
- Cada campo es una cadena `2.<iv>==|<texto cifrado>|<mac>=`. Ejemplo de una URI:
  `2.RlsfscufU9rE3QLtebF8xg==|p/+jnO2TXlNaC1/VnQoz…|sJg9fBPUiaQeAmUfjPhZsz…`.
  El `2.` indica AES-256-CBC + HMAC-SHA256; el `==` del medio es el IV y el final
  es el MAC.
- Hasta la **URL del sitio** (`Uri`) y su checksum están cifrados, no solo la
  contraseña.
- `grep -c "prueba-arys"` sobre toda la tabla `Cipher` devolvió **0**: el usuario
  del ítem no aparece en texto plano en ningún lado.

**Conclusión:** el servidor guarda solo texto cifrado. Quien robe `vault.db`
entero se lleva ruido: ni las contraseñas, ni los usuarios, ni las URLs son
legibles. Lo único que abre esto es la contraseña maestra (de ahí la importancia
de T8). Es la prueba directa del zero-knowledge.

## T9 — Autenticación de dispositivos · HECHA (2026-12-12)

**Procedimiento:** interfaz de prueba `wgtest` con una clave que el servidor no
conoce, apuntada a `wg0` por loopback. Se intenta el handshake antes y después
de registrar esa clave en `wg0`. No se toca el peer del iPhone (script
autocontenido, con limpieza al salir).

**Obtenido:**
- Clave del intruso no registrada → `latest handshake: (ninguno)` → **rechazado**.
  El servidor no responde nada a una clave que no tiene.
- La misma interfaz, tras registrar la clave en `wg0` → `latest handshake:
  hace 3 s` → **aceptado**.
- El peer del iPhone (`I240Ae…`) siguió intacto durante toda la prueba.

**Conclusión:** lo único que decide si un dispositivo entra es que su clave
pública esté registrada en el servidor; misma interfaz, mismo endpoint, mismo
todo, y el resultado cambia solo por la clave. Es la autenticación de
dispositivos de WireGuard: criptográfica, sin usuario ni contraseña. Un peer no
enrolado no recibe ni un error (WireGuard es "mudo"), lo que además lo hace
invisible a un escaneo (se relaciona con T2).

## T10 — Respaldo y restauración · HECHA (2026-12-12)

**Procedimiento:** `backup.sh`, verificar el sha256, borrar un ítem de la base
para simular una pérdida, `restaurar.sh`, y comparar el estado.

**Obtenido:**
- Respaldo generado con su `.sha256`; `sha256sum -c` → "La suma coincide".
- Tras borrar un ítem: 1 ítem (había 2).
- `restaurar.sh` volvió a verificar el hash (coincide), bajó los contenedores,
  guardó el estado previo en `data.antes-de-restaurar-*` y levantó todo de nuevo.
- Después de restaurar: 2 ítems, y el ítem borrado reapareció.

**Conclusión:** el respaldo es consistente y restaurable. El hash detecta
corrupción antes y durante la restauración, y la copia del estado previo evita
perder datos si la restauración saliera mal. Cubre la amenaza de "perder la
notebook sin respaldo = perder la bóveda" (§7 del HANDOFF).

**Nota operativa:** el respaldo contiene claves del servidor → se guarda fuera
del repo (`backups/` está en `.gitignore`) con permisos 600. Tras confirmar la
prueba se puede borrar la carpeta `data.antes-de-restaurar-*`.

## T1 — La VPN como única puerta · HECHA (2026-12-12)

**Procedimiento:** desde el iPhone, en Safari (no en la app, para evitar la
caché), abrir `https://10.8.0.1` con el túnel apagado y luego encendido.

**Obtenido:**
- Túnel apagado: Safari no puede conectarse al servidor. En el log de Caddy, cero
  pedidos desde `10.8.0.2` (el anterior era de más de una hora antes).
- Túnel encendido: carga el login del web vault. En el log aparece la ráfaga
  desde `10.8.0.2` (wasm, locales, `/api/config` → 200) a las 18:30.

**Conclusión:** sin WireGuard el servicio es inalcanzable (no hay puerto que
responda en la IP de la LAN); con WireGuard, funciona. La VPN es la única puerta.
**Evidencia:** capturas del iPhone + líneas del log de Caddy.

## Resto de pruebas

Pendientes. Varias necesitan sudo (las corre el responsable) o el cliente de
prueba (iPhone / Android):

- T2 firewall (nmap), T3 captura (tcpdump), T6 MFA, T7 fuerza bruta,
  T8 KDF, T11 disponibilidad.
