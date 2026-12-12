# Resultados de las pruebas

Registro de lo que se fue corriendo. El procedimiento de cada prueba está en
`plan-de-pruebas.md`. Formato: esperado / obtenido / conclusión.

Evidencia: las imágenes de consola (T4, T5, T9, T10) están en
`docs/img/pruebas/`. Las capturas del iPhone (T1, T6, T11) las tiene el
responsable fuera del repo (`~/Descargas/temporal/<prueba>/`), porque pueden
mostrar datos de las cuentas de prueba.

Nota sobre la captura de T1 "sin VPN": se escribió la URL completa
(`https://10.8.0.1`); Chrome oculta el `https://` en la barra y muestra solo
`10.8.0.1`. Con la VPN apagada el sitio no carga. La evidencia fuerte de T1 es
el log de Caddy (sin VPN no hay ningún pedido; con VPN, la ráfaga del web vault).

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

**Por qué en el navegador y no en la app:** la app, una vez iniciada la sesión,
trabaja sobre su caché local y no vuelve a hacer el login completo contra el
servidor en cada apertura. Para ejercitar de verdad la capa de red (y el 2FA de
T6) se usa el web vault en `https://10.8.0.1`, que sí contacta al servidor.

## T6 — Segundo factor (2FA) · HECHA (2026-12-12)

**Procedimiento:** desde el iPhone (Chrome, con el túnel activo), login con la
cuenta principal: contraseña correcta + código TOTP incorrecto, y luego el
código correcto.

**Obtenido (log de Caddy, 10.8.0.2):** con la contraseña correcta pero sin el
segundo factor válido, el servidor responde `400` (pide / rechaza el 2FA); con
el código correcto, `200`. Secuencia observada: varios `400` seguidos de `200`.
No hubo bloqueo de fail2ban (quedó por debajo de 5 fallos; los `200` posteriores
lo confirman).

**Conclusión:** la contraseña por sí sola no abre la bóveda: el servidor exige el
TOTP. Es MFA real (algo que se sabe + algo que se tiene). **Evidencia:** capturas
del iPhone (rechazo y acceso) + líneas del log.

**Desbloquear ≠ iniciar sesión (importante):** al abrir la app solo pide la
contraseña maestra, no el TOTP, porque eso es *desbloquear* la caché local (una
operación del cliente, sin contactar al servidor). El TOTP se exige en el *login
completo*, que ocurre en el navegador o al enrolar un dispositivo nuevo. Por eso
la prueba del 2FA se hace en el web vault. (La última captura de T6 es dentro de
la app, mostrando la sesión ya abierta.)

## T11 — Disponibilidad con el servidor caído · HECHA (2026-12-12)

**Procedimiento:** sincronizar la app, `docker compose stop` (simula la notebook
apagada), y en la app probar ver, editar y guardar; luego `docker compose start`
y reintentar.

**Obtenido:**
- **Ver** la contraseña de GitHub de prueba: funcionó (desde la caché).
- **Editar** la contraseña localmente: se pudo.
- **Guardar** con el servidor caído: queda esperando y termina en *"No se puede
  guardar, se agotó el tiempo de espera"*, con opciones **Reintentar / Cancelar**.
- Tras **levantar el servidor** y tocar Reintentar: se guardó correctamente.

**Conclusión:** con el servidor caído la bóveda es de **solo lectura**: ver y
autocompletar andan desde la caché, pero guardar necesita el servidor. El cambio
no se pierde: queda pendiente y se sincroniza al reconectar. Confirma la
limitación documentada (HANDOFF §7: la notebook no está encendida 24/7).
**Evidencia:** capturas del iPhone (ver OK, editar, error al guardar, guardado OK
tras reconectar).

## T7 — Fuerza bruta y fail2ban · HECHA (2026-12-12)

**Procedimiento:** 6 logins fallidos (contraseña incorrecta) desde la notebook
(`10.8.0.1` en la VPN) contra `/identity/connect/token`; observar fail2ban y
luego desbloquear.

**Obtenido:**
- Intentos: el 1.º no completó (`HTTP 000`) y los otros 5 dieron `400`. fail2ban
  registró 5 "Found 10.8.0.1" (18:57:04–13).
- Al 5.º fallo: **Ban 10.8.0.1**. `Currently banned: 1`, y en nftables
  `elements = { 10.8.0.1 }`.
- `curl` a la bóveda **estando bloqueada**: `000` (sin respuesta; el firewall
  descarta el tráfico de esa IP al 443).
- Tras `unbanip`: `curl` → `200`.

**Conclusión:** fail2ban detecta la fuerza bruta leyendo el log de Caddy y
bloquea la IP en nftables tras 5 fallos en 10 min; mientras dura el bloqueo esa
IP no llega al 443. Es la defensa **en vivo**, complementaria del KDF (la defensa
**offline** de T8). La notebook no está en `ignoreip` a propósito, por eso se
pudo bloquear a sí misma. **Evidencia:** imagen de consola + log de fail2ban.

## T3 — Cifrado en tránsito · HECHA (2026-12-12)

**Procedimiento:** capturar a la vez en `wlan0` (la Wi-Fi) y en `wg0` (el túnel)
con tcpdump mientras el iPhone sincroniza; analizar con tshark / Wireshark.

**Obtenido:**
- **wlan0:** 56 paquetes, **todos WireGuard** sobre UDP (`eth:ip:udp:wg`), 0 que
  no lo sean, 0 TLS/HTTP. Los paquetes solo dicen "Transport Data" con contadores
  (`192.168.1.45 → 192.168.1.47`): contenido opaco.
- **wg0:** TLS sobre TCP; versión negociada `0x0304` = **TLS 1.3**. Sin SNI en el
  ClientHello (el iPhone entra por IP, así que ni el nombre del sitio viaja).

**Conclusión:** quien esté en la misma Wi-Fi solo ve WireGuard cifrado: ni el
sitio, ni el login, ni los datos. Dentro del túnel hay una segunda capa, TLS 1.3.
Es cifrado en dos capas (WireGuard + TLS). **Evidencia:** imagen de consola + los
dos `.pcap` (`evidencias/T3/`) para abrir en Wireshark.

**Filtros útiles en Wireshark:** en `t3-wlan0.pcap`, `wireguard` (todo es eso);
en `t3-wg0.pcap`, `tls.handshake` (ver el ClientHello/ServerHello) y
`tls.record.version`.

## T8 — Fuerza del KDF (ataque offline) · HECHA (2026-12-12)

**Procedimiento:** `scripts/pruebas/t8-kdf.py` deriva el hash con el mismo
algoritmo que Bitwarden (PBKDF2-SHA256, 600k, sal = email), mide el costo por
intento, crackea la cuenta débil por diccionario y estima la fuerte; compara
PBKDF2 con Argon2id. Simula a un atacante que robó la base (relaciona T5).

**Obtenido (en el i3 del laboratorio):**
- Costo por intento: PBKDF2 600k = **0,35 s** (~3/s); Argon2id 64MB = **0,17 s**
  (~6/s) **+ 64 MB de RAM por intento**.
- Débil `123456789012`: **recuperada en el intento 19 (6,7 s)**. Está en rockyou
  (puesto 114.294): es una filtración conocida.
- Fuerte (12 caracteres al azar, 95^12): ~5,9e15 años en esta CPU, ~1,7e10 con
  una GPU optimista (1e6/s), ~1,7e7 con una granja (1e9/s). La edad del universo
  es ~1,4e10 años: inviable en todos los casos.
- Argon2id es *memory-hard*: la GPU no tiene memoria para correr miles de
  intentos en paralelo, cosa que con PBKDF2 sí puede. En CPU el tiempo por
  intento es parecido; la ventaja de Argon2id aparece contra GPU/ASIC.

**Conclusión:** el KDF encarece cada intento, pero **solo protege si la
contraseña no es adivinable**. La débil cae igual porque está en los diccionarios;
la fuerte es inviable. Es la defensa **offline** (complementa a fail2ban, T7, que
es la defensa *online*). Se relaciona con el TP7 parte B. **Evidencia:** imagen de
consola + el script.

## T2 — Firewall (escaneo de puertos) · HECHA (2026-12-12)

**Procedimiento:** desde otra notebook (Ubuntu, `192.168.1.50`) en la misma LAN,
pero **fuera de la VPN**, escanear la notebook servidor (`192.168.1.47`) con nmap.

**Obtenido:**
- `nmap -sS` a 22, 80, 443, 8080 y 51820: **los cinco `filtered`**. Ni el 443 de
  la bóveda ni el 8080 se ven desde la LAN.
- `nmap -sS -F` (top 100): **los 100 `filtered`** (no-response).
- `nmap -sU -p 51820`: **`open|filtered`** (WireGuard no responde sin handshake
  válido, así que nmap no puede distinguirlo de un puerto filtrado).
- En el servidor, el firewall registró y descartó el escaneo: los drops subieron
  de 992 a 1046, con paquetes de `192.168.1.50` a los puertos 22/80/8080/… en
  `arys-drop` (el log está limitado a ~10/min a propósito, así que es una
  muestra).

**Conclusión:** desde la red local la notebook no expone **nada**: todo cae en la
política `drop` del firewall, sin siquiera un RST que confirme que el puerto
existe. La bóveda (443) solo vive dentro de la VPN. El único indicio es el UDP de
WireGuard, y aun ese no responde a quien no tiene clave (se relaciona con T9).
**Evidencia:** imagen de consola (nmap) + los drops del firewall.

## Estado

**Las 11 pruebas (T1–T11) están hechas.** Evidencia: imágenes de consola en
`docs/img/pruebas/`, capturas del iPhone (T1, T6, T11) y los `.pcap` de T3 fuera
del repo.
