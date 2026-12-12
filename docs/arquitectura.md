# Arquitectura

Documento de trabajo. Insumo para la sección 5 del informe (Diseño y arquitectura).

## Diagrama

```mermaid
flowchart LR
    subgraph cliente["Dispositivo enrolado (celular / notebook)"]
        app["App Bitwarden<br/>(cifra y descifra localmente)"]
        wgc["WireGuard<br/>10.8.0.x"]
        app --> wgc
    end

    subgraph red["LAN / hotspot"]
        net(("UDP 51820"))
    end

    subgraph host["Notebook servidor (Kali)"]
        fw["nftables<br/>tabla inet arys<br/>+ fail2ban"]
        wgs["wg0<br/>10.8.0.1"]
        caddy["Caddy<br/>TLS (CA interna)<br/>10.8.0.1:443"]
        subgraph docker["Docker · red boveda 172.30.0.0/24"]
            bw["Bitwarden lite<br/>127.0.0.1:8080<br/>SQLite: vault.db"]
        end
        logs[("Logs<br/>/var/log/caddy<br/>/var/log/bitwarden<br/>journald")]
        f2b["fail2ban"]

        fw --> wgs --> caddy --> bw
        caddy -.-> logs
        bw -.-> logs
        logs -.-> f2b -.->|"bloquea IP"| fw
    end

    wgc -->|"túnel cifrado"| net --> fw
```

## Capas y qué protege cada una

| Capa | Componente | Amenaza que mitiga | Si falla, ¿qué queda? |
|---|---|---|---|
| Red | nftables (política drop) | Escaneo y acceso desde la LAN | WireGuard sigue sin responder a quien no tiene clave |
| Acceso | WireGuard | Dispositivos no enrolados | TLS + login + 2FA |
| Transporte | Caddy + TLS | Captura o modificación del tráfico | Dentro del túnel ya hay cifrado WireGuard |
| Autenticación | Contraseña maestra + TOTP / FIDO2 | Robo de la contraseña | fail2ban limita los intentos |
| Fuerza bruta | fail2ban | Prueba masiva de contraseñas o códigos | El KDF hace caro cada intento |
| Datos | Cifrado del lado del cliente (zero-knowledge) | Robo de la base o del servidor completo | La base solo contiene texto cifrado |
| Auditoría | Logs de Caddy, Bitwarden, fail2ban, journald | Ataques no detectados | — |

## Flujo de un login

1. La app arma el túnel WireGuard: handshake Noise IK con claves Curve25519 y PSK.
2. Dentro del túnel abre HTTPS a `boveda.arys.internal` desde la notebook, o directamente a `10.8.0.1` desde el celular (10.8.0.1:443 en los dos casos). Caddy presenta un certificado de su CA interna y el cliente lo valida contra la raíz instalada.
3. El cliente deriva la clave maestra con un KDF (PBKDF2 o Argon2id) a partir de la contraseña maestra y el email. Al servidor manda solo un **hash de autenticación** derivado de esa clave, nunca la contraseña.
4. Caddy registra el `POST /identity/connect/token` y lo reenvía a Bitwarden por 127.0.0.1:8080.
5. Bitwarden compara el hash y pide el segundo factor (TOTP o FIDO2). Si todo es correcto, emite el token y entrega la *protected symmetric key* y los ítems, todo cifrado.
6. El cliente descifra localmente con la clave derivada en el paso 3: **autenticar ≠ descifrar**.

## Puertos y exposición

| Puerto | Escucha en | Accesible desde |
|---|---|---|
| UDP 51820 | todas las interfaces | cualquiera (responde solo a peers con clave válida) |
| TCP 443 | 10.8.0.1 (wg0) | solo peers de la VPN |
| TCP 8080 | 127.0.0.1 | solo el host (Caddy) |
| TCP 2019 | 127.0.0.1 | API de administración de Caddy, local |

## Decisiones de diseño

- **Caddy en la red del host y Bitwarden en una red de Docker.** Caddy ve directamente la IP real del peer (10.8.0.x). Así fail2ban bloquea en la cadena `input` del host y no hay que lidiar con `DOCKER-USER` ni con el DNAT de Docker. Bitwarden no publica nada hacia afuera: solo `127.0.0.1:8080`.
- **fail2ban lee el log de Caddy, no el de Bitwarden.** Así no dependemos de que el log de identidad de Bitwarden lite incluya la IP del cliente, algo que no está documentado. Un login fallido es un `POST /identity/connect/token` con respuesta 400. Si el log de Bitwarden resulta útil, queda como segunda fuente.
- **Logs montados en el host** (`/var/log/caddy`, `/var/log/bitwarden`), para que fail2ban los lea y queden como evidencia.
- **Logs legibles sin privilegios de Docker.** El usuario no está en el grupo `docker`, porque eso equivale a ser root. La salida de los contenedores va a journald (`journalctl CONTAINER_NAME=caddy`). `/var/log/caddy` es `root:adm` con setgid y el log se crea con modo 0640, así que alcanza con pertenecer al grupo `adm`.
- **`/var/log/bitwarden` cerrada para "otros".** El nginx interno de Bitwarden registra la URL del WebSocket de notificaciones, que lleva el token de acceso (JWT, 1 h, con email y nombre). La carpeta queda en 750 y el grupo `adm` la lee por una ACL (también por defecto, para los archivos nuevos), porque el contenedor le cambia el dueño a uid 911 en cada arranque y pisaría un `chgrp`. No protege de un programa que corra como el propio usuario (que está en `adm`); sí de las cuentas de servicio del sistema.
- **Firewall en una tabla nftables propia** (`inet arys`). Docker y fail2ban gestionan sus propias tablas; no se usa `nftables.service` porque su configuración por defecto hace `flush ruleset`.
- **VPN de túnel dividido sin reenvío.** `AllowedIPs = 10.8.0.1/32` en los clientes y sin `ip_forward` en el host: la VPN da acceso al servidor y a nada más.
- **PresharedKey en cada peer.** Agrega una capa simétrica al handshake, una protección frente a un futuro adversario cuántico que es opcional en WireGuard.
- **CA interna de Caddy (`tls internal`).** El nombre `.internal` no es público, así que no puede haber un certificado de Let's Encrypt. La cadena queda raíz (larga duración) → intermedia (7 días) → hoja (12 h), con renovación automática. La raíz se instala a mano en cada cliente: es el ancla de confianza.
- **El celular entra por IP, sin DNS.** iOS no deja editar `hosts`, y la app de WireGuard para iOS manda *todas* las consultas DNS al servidor del túnel: con un DNS en 10.8.0.1, si la notebook está apagada el celular se queda sin navegación. Por eso el sitio tiene dos direcciones (`{$VAULT_HOST}, {$WG_SERVER_IP}`) y Caddy emite también un certificado con la IP como SAN; `default_sni` le da ese certificado a quien entra por IP sin mandar SNI. El túnel del celular no lleva `DNS =` y puede quedar siempre activo. Costo: WebAuthn exige un dominio, así que desde el celular no hay passkey (queda TOTP).
- **SQLite.** Un solo usuario: no hace falta un servidor de base de datos, y el respaldo se reduce a un archivo.

## Pendientes a resolver en el laboratorio

- ~~Resolución del nombre en los clientes.~~ Resuelto: la notebook usa `/etc/hosts` y el celular entra por IP (ver *Decisiones de diseño*).
- ~~¿La app de Bitwarden para iOS acepta la CA instalada en el iPhone?~~ Sí: con la raíz instalada como perfil y la confianza total activada, Safari y la app la aceptan sin advertencias.
- **Endpoint WireGuard variable.** La IP de la notebook cambia entre la casa, el hotspot y la facultad, así que el `Endpoint` del peer tiene que editarse para cada red. No se usa reserva DHCP: se edita el `Endpoint` cuando cambia, y antes del examen se ensaya en el aula.
- **Orden de arranque.** Caddy se enlaza a 10.8.0.1: si arranca antes que `wg0`, falla y Docker lo reintenta (`restart: unless-stopped`). Verificar que se recupere solo al reiniciar.
- **Confirmar el código HTTP** de una contraseña incorrecta y de un 2FA incorrecto (se espera 400 en ambos). Ya confirmado: un login correcto con 2FA suma un único 400 (login desde el iPhone: 400 y después 200).
