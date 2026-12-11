# Plan de pruebas — validación de controles

Documento de trabajo. Insumo para la sección 7 del informe.

Convenciones:
- **Cuentas ficticias únicamente**, por ejemplo `prueba@arys.internal`, con contraseñas de laboratorio.
- **Cliente de prueba:** un segundo equipo o el celular conectado a la VPN. **Nunca** se usa la cuenta real.
- **Evidencia:** cada prueba guarda capturas y salidas en `evidencias/Tn/` (fuera del repo si contienen datos sensibles).
- **Formato del resultado:** esperado / obtenido / conclusión.

| # | Control | Procedimiento | Resultado esperado | Evidencia |
|---|---|---|---|---|
| T1 | VPN | Desde el cliente con WireGuard **apagado**: `curl -kv https://192.168.1.47` y `curl -kv https://10.8.0.1`. Luego con WireGuard **encendido**: abrir `https://boveda.arys.internal` | Sin VPN: timeout. Con VPN: carga el web vault | Salidas de curl, captura del navegador |
| T2 | Firewall | Desde otro equipo de la LAN: `nmap -sS -p- 192.168.1.47` y `nmap -sU -p 51820 192.168.1.47` | TCP: todos los puertos *filtered*. UDP 51820: *open\|filtered*, porque WireGuard no responde sin un handshake válido. Los descartes aparecen en `journalctl -k \| grep arys-drop` | Salida de nmap, log del kernel |
| T3 | Cifrado en tránsito | `tcpdump -i wlan0 -w t3-wlan0.pcap udp port 51820` y `tcpdump -i wg0 -w t3-wg0.pcap tcp port 443` durante un login | En wlan0 solo hay paquetes WireGuard opacos. En wg0 solo TLS 1.3 (el ClientHello con SNI `boveda.arys.internal` y nada más legible) | Capturas de Wireshark |
| T4 | Cadena de confianza | `openssl s_client -connect 10.8.0.1:443 -servername boveda.arys.internal -showcerts`, y luego lo mismo con `-CAfile root.crt` | Hoja → intermedia → raíz local. Sin la raíz: error de verificación. Con la raíz: `Verify return code: 0` | Salidas de openssl, certificado visto en el navegador |
| T5 | Zero-knowledge | Crear un ítem ficticio con un valor reconocible. Copiar `vault.db` y consultar `sqlite3 vault.db "select Data from Cipher"`. Buscar el valor con `grep` | Los campos son cadenas `2.<iv>\|<ct>\|<mac>` (AES-256-CBC + HMAC-SHA256). El valor no aparece en claro | Consulta SQL, grep sin resultados |
| T6 | MFA | Login con la contraseña correcta y (a) sin el segundo factor, (b) con un TOTP incorrecto, (c) con TOTP correcto, (d) con passkey FIDO2 | (a) y (b) son rechazados y queda un 400 en el log de Caddy. (c) y (d) son aceptados | Capturas y líneas de log |
| T7 | Fuerza bruta | Desde el cliente de prueba, 6 o más logins fallidos seguidos, a mano o con un script curl contra `/identity/connect/token`. Mirar `fail2ban-client status bitwarden-caddy` y `nft list table inet f2b-table` | Al 5.º fallo la IP 10.8.0.x queda bloqueada. El cliente deja de conectar al 443. Pasado `bantime`, o con `unbanip`, vuelve a funcionar | Estado de fail2ban, regla nft, `/var/log/fail2ban.log` |
| T8 | KDF | Crear dos cuentas de prueba, una con contraseña maestra débil y otra fuerte. Extraer los parámetros del KDF y el hash de la base o la exportación. Intentar recuperarlas offline (hashcat o un script con diccionario) con PBKDF2 600 000 iteraciones y con Argon2id | La débil se recupera rápido. La fuerte resulta inviable: se estima el tiempo por intento × el espacio de claves. Se compara el costo de PBKDF2 con el de Argon2id (se relaciona con el TP7, parte B) | Salida de la herramienta, tabla de tiempos |
| T9 | Autenticación de dispositivos | Generar un peer con claves que **no** están en wg0 e intentar conectar. Revocar un peer existente (`wg set wg0 peer <pub> remove`) | Sin handshake (`latest handshake` vacío) y sin respuesta. El host no responde nada, ni siquiera un error | `wg show`, ping/curl fallidos |
| T10 | Respaldo | `scripts/backup.sh`. Modificar o borrar un ítem. `scripts/restaurar.sh <archivo>`. Iniciar sesión otra vez | El ítem vuelve a estar como antes. El sha256 se verifica | Salidas de los scripts, capturas antes y después |
| T11 | Disponibilidad | Con clientes ya sincronizados, `docker compose stop` (o apagar la notebook). Probar ver un ítem, autocompletar, crear uno y editar uno | Ver y autocompletar funcionan. Crear y editar fallan, porque la caché es de solo lectura. Se documenta para Limitaciones | Capturas en el celular y en la extensión |

## Preparación previa

- [ ] Instalar el certificado raíz en el cliente de prueba (T1, T4).
- [ ] Crear las cuentas ficticias y activar TOTP y passkey (T6).
- [ ] Antes de T7, confirmar con `fail2ban-regex /var/log/caddy/access.log /etc/fail2ban/filter.d/bitwarden-caddy.conf` que el filtro detecta los fallos reales.
- [ ] Verificar si el cliente de prueba de T7 tiene que ser distinto del de la demo, porque un bloqueo deja sin acceso durante 1 h.
- [ ] Probar la red de la facultad y el hotspot (UDP 51820).
