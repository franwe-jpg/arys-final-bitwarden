# HANDOFF — Trabajo final ARyS

Traspaso de contexto de la sesión de planificación (2026-12-08). Leerlo completo
antes de trabajar. Todo el trabajo sigue en la **notebook** que va a funcionar
como servidor; la máquina de planificación ya no se usa.

## 1. Estado del proyecto

- **Tema aprobado** por el prof. Bruno Zappellini.
- **Fecha del examen:** ~2026-12-15 (una semana después de la planificación).
- **Entrega del informe:** se envía *antes* del examen para que los tres
  profesores lo revisen y pidan correcciones. Fecha exacta todavía desconocida →
  consultar al profesor.
- **Responsable:** Franco Soler (GitHub `franwe-jpg`).

## 2. Alcance aprobado

> Implementación y hardening de un gestor de contraseñas autoalojado, aplicando
> una estrategia de defensa en profundidad.

| Capa | Herramienta | Propósito |
|---|---|---|
| Bóveda | **Bitwarden lite** (oficial, un solo contenedor) | Bóveda cifrada del lado del cliente; el servidor guarda solo texto cifrado (zero-knowledge) |
| Autenticación | 2FA de Bitwarden: **TOTP** + **FIDO2/WebAuthn (passkeys)** | Segundo factor para el login a la bóveda |
| Transporte | **TLS** mediante proxy inverso (Caddy) | Canal cifrado y autenticado; el web vault exige HTTPS (WebCrypto necesita un contexto seguro) |
| Acceso de red | VPN **WireGuard** | El servicio nunca se expone a internet; solo llegan los dispositivos enrolados |
| Defensa contra fuerza bruta | **fail2ban** | Detectar logins fallidos en los logs y bloquear IPs en el firewall |
| Registro | journald/syslog, log de acceso del proxy, log de fail2ban | Auditoría de intentos de autenticación y acceso |

Extensiones explícitamente **fuera de alcance**: SSO (Authelia/Keycloak).

## 3. Requisitos del profesor (según su respuesta)

El trabajo **no** debe ser un tutorial de instalación. Tiene que investigar y
explicar cómo funciona cada mecanismo, y validarlo en el laboratorio.

Temas que el informe debe explicar:

1. Cómo se cifra y descifra la bóveda, qué algoritmos se usan, cómo se generan y
   protegen las claves.
2. Cómo se usa la contraseña maestra y la diferencia entre **autenticar al
   usuario** y **descifrar los datos**.
3. Cómo funcionan los KDF: **PBKDF2** y **Argon2id**.
4. Cómo funcionan **TOTP, FIDO2, WebAuthn y passkeys** y en qué se diferencian.
5. Cómo funcionan **TLS**, los certificados digitales y las cadenas de confianza.
6. Cómo funciona **WireGuard**, sus mecanismos criptográficos y cómo se
   autentican los dispositivos.
7. Cómo se restringe el acceso al servidor y cómo se detectan y bloquean los
   intentos de autenticación fallidos.
8. Alternativas (**Vaultwarden**, **KeePassXC**, otras) y justificación de la
   solución elegida.

Laboratorio: preparar **pruebas que demuestren la efectividad** de cada control,
no solo mostrar herramientas funcionando. Usar **solo cuentas y contraseñas
ficticias**.

Estructura obligatoria del informe:

1. Introducción y objetivos
2. Marco teórico
3. Estado del arte
4. Análisis de alternativas y justificación de herramientas
5. Diseño y arquitectura de la solución
6. Implementación del laboratorio
7. Pruebas realizadas y análisis de resultados
8. Limitaciones y posibles mejoras
9. Conclusiones
10. Bibliografía y referencias

Día del examen: presentar, defender, demo en vivo y responder preguntas sobre
conceptos relacionados de la materia.

## 4. Decisiones tomadas (no volver a discutirlas)

- **Bitwarden lite en lugar de Vaultwarden:** oficial y con soporte (salió de beta
  en dic. 2025, antes "Bitwarden Unified"), ~200 MB de RAM, un solo contenedor,
  SQLite/PostgreSQL/MariaDB. Vaultwarden no es oficial (no lo audita Bitwarden) →
  se discute como alternativa en el informe.
- **Host:** la notebook del responsable (i3, 8 GB de RAM) con **Kali Linux**. Es
  elección del responsable. No sugerir cambiar el sistema operativo ni
  mencionarlo como limitación en los entregables.
- **Sin VM:** se monta directamente en la notebook (se lleva al examen y después
  queda como servidor real). Docker aporta el aislamiento.
- **Sin redirección de puertos hacia internet.** Acceso solo a través de WireGuard.
- **Enfoque:** las pruebas se presentan como *validación de controles* en nuestro
  propio laboratorio, no como "ataques". El responsable no quiere una narrativa de
  atacante.
- **Uso real después del examen:** el responsable lo va a usar como su gestor de
  contraseñas real mediante la extensión del navegador, la app móvil, la app de
  escritorio y el web vault. La demo usa cuentas ficticias; nunca mostrar la
  cuenta real en pantalla.
- **Migración a Vaultwarden planificada para después del examen (opcional):** al
  responsable le gustan las funciones premium gratuitas de Vaultwarden para el uso
  diario. Mantener la infraestructura (Caddy, WireGuard, firewall, fail2ban)
  independiente del servidor, de modo que solo cambien el contenedor de la bóveda
  y su filtro de fail2ban. Ver §6.4.
- **La notebook no va a estar encendida 24/7.** Las consecuencias para el uso
  diario (§7) deben documentarse en la sección de limitaciones del informe.

## 5. Hechos verificados (con fuentes)

- Bitwarden autoalojado estándar: mín. 2 GB de RAM / 12 GB de disco,
  multicontenedor, solo MSSQL, solo x64. Lite: ≥200 MB de RAM, ≥1 GB de disco,
  una sola imagen, soporte ARM, pensado para uso personal/home-lab.
  <https://bitwarden.com/help/install-on-premise-linux/> ·
  <https://bitwarden.com/help/install-and-deploy-lite/>
- Ambos necesitan un **ID y una clave de instalación** gratuitos de
  <https://bitwarden.com/host/>.
- En lite, el registro de eventos, SSO y SCIM vienen desactivados por defecto
  (variables de entorno); de todos modos son funciones de Teams/Enterprise.
- 2FA **gratis para todos**: app autenticadora (TOTP), FIDO2 WebAuthn, email.
  Premium: YubiKey OTP, Duo. <https://bitwarden.com/help/setup-two-step-login/>
- Los **registros de eventos** de Bitwarden (auditoría de actividad en la bóveda)
  son solo de Teams/Enterprise. <https://bitwarden.com/help/event-logs/> →
  Nuestra auditoría se basa en los logs de infraestructura (log de identidad, log
  de acceso del proxy, fail2ban, journald).
- Línea del log de identidad para fallos: `[WRN] Failed login attempt, 2FA invalid.`
  (ruta en el despliegue estándar: `bwdata/logs/identity/Identity/*.txt`).

## 6. Investigación de alternativas (insumo para la sección 4 del informe)

### 6.1 Bitwarden lite vs Vaultwarden

| Característica | Bitwarden lite | Vaultwarden |
|---|---|---|
| Proveedor | Bitwarden Inc. (oficial) | Proyecto comunitario independiente, "no asociado con Bitwarden, Inc." (antes bitwarden_rs) |
| Clientes | Apps oficiales de Bitwarden | Las mismas apps oficiales (reimplementa la API del servidor en Rust) |
| Bóveda, cifrado zero-knowledge, generador, passkeys | Gratis | Gratis |
| 2FA TOTP / FIDO2 WebAuthn / email | Gratis | Gratis |
| 2FA YubiKey OTP / Duo | Premium | Gratis |
| Autenticador integrado (guardar semillas TOTP de sitios) | Premium | Gratis |
| Adjuntos cifrados | Premium | Gratis |
| Acceso de emergencia | Premium | Gratis |
| Registros de eventos de organización | Teams/Enterprise | Gratis |
| Panel de administración | Limitado | Incluido |
| Auditorías de seguridad | Auditorías de terceros publicadas por Bitwarden | No menciona auditorías formales; se desliga de la pérdida de datos |

Bitwarden Premium: USD 19,80/año (Families USD 47,88/año, 6 usuarios); en
autoalojado se habilita subiendo una licencia comprada.
<https://bitwarden.com/pricing/> · <https://github.com/dani-garcia/vaultwarden>

CVE recientes de Vaultwarden (buen material de discusión; Bitwarden también tuvo
CVE — el punto es el proceso de auditoría, no la perfección):

- **CVE-2025-24365** — control de acceso roto: un usuario autenticado podía
  obtener permisos de propietario sobre otra organización de la misma instancia.
  Corregido en 1.33.0. <https://nvd.nist.gov/vuln/detail/CVE-2025-24365>
- **CVE-2026-27801** — evasión del 2FA en acciones protegidas (limitación de
  intentos defectuosa). Corregido en 1.35.0.
  <https://nvd.nist.gov/vuln/detail/CVE-2026-27801>

### 6.2 Argumento de seguridad para la defensa (razonamiento acordado)

- La confidencialidad de la bóveda **no** depende de la implementación del
  servidor: el cifrado y descifrado ocurren en los clientes oficiales en ambos
  casos; una base robada da texto cifrado de cualquier forma.
- El servidor **sí** aplica la autenticación, el 2FA y la autorización, y sirve el
  código del web vault. Los bugs del servidor (como los CVE anteriores) saltean
  esos controles sin importar nuestra configuración → "código abierto" ≠
  "auditado".
- En este despliegue la exposición es baja porque solo los peers WireGuard
  enrolados llegan al servidor y hay un único usuario. La elección es defendible
  **gracias a la defensa en profundidad**, no porque el origen del software sea
  irrelevante. Aplicar parches es obligatorio en cualquier caso.

### 6.3 KeePassXC

Basado en archivo (base KDBX cifrada local, sincronizada p. ej. con Syncthing),
sin servidor. Permite editar sin conexión — justo lo que un servidor autoalojado
no puede ofrecer cuando está apagado (§7). No sirve para el objetivo del proyecto
(asegurar un servidor), pero es el punto de comparación correcto para el
compromiso de disponibilidad.

### 6.4 Camino de migración (Bitwarden lite → Vaultwarden)

Verificado en <https://bitwarden.com/help/export-your-data/>:

1. Exportar como **`.json` (Encrypted, Password-protected)** o `.zip` (incluye
   adjuntos). **Nunca "Account-restricted"**: solo se importa en la misma cuenta.
   No dejar exportaciones `.json`/`.csv` en texto plano.
2. Cambiar el contenedor de la bóveda; crear la cuenta; importar.
3. Reactivar el 2FA (la configuración de la cuenta no se exporta).
4. Los clientes mantienen la misma URL del servidor.

No se exporta: papelera, Sends, datos de organizaciones (exportación aparte). Las
passkeys sí se incluyen (las creadas antes de 2024.3.1 no deberían usarse como
respaldo a largo plazo).

## 7. Restricciones de uso diario (servidor no siempre encendido)

Verificado en <https://bitwarden.com/help/using-bitwarden-offline/>:

| Con la notebook apagada | ¿Funciona? |
|---|---|
| Ver contraseñas | Sí — los clientes guardan en caché la bóveda cifrada |
| Autocompletar | Sí |
| Guardar ítems nuevos / editar | **No** — la bóveda sin conexión es de solo lectura |
| Iniciar sesión en un dispositivo nuevo | No |
| Uso sin conexión indefinido | No — las sesiones sin conexión vencen a los 30 días (navegador/escritorio) y 90 días (móvil) |

Hay reportes de la comunidad de apps que cierran sesión cuando el servidor no
responde — probarlo. Mitigaciones: dejar la notebook encendida en casa (bajo
consumo; la batería hace de UPS), WireGuard siempre activo en el celular,
**respaldos periódicos** (perder la notebook sin respaldo es perder la bóveda).
Idea futura: usar la CLI `bw` para inyectar secretos en los proyectos de
desarrollo del responsable en lugar de archivos `.env` en texto plano.

## 8. Pendientes a validar en el laboratorio

- [x] **Ruta de logs en Bitwarden lite:** `/var/log/bitwarden` (compose del repo
      oficial), montada en el host. Falta inspeccionar el contenido.
- [x] **IP del cliente / fuente para fail2ban:** decidido por diseño → fail2ban lee
      el **log de acceso JSON de Caddy** (HTTP 400 en `POST /identity/connect/token`),
      así no depende del log de identidad. Verificar con `fail2ban-regex`.
- [x] **Cadena de bloqueo:** Caddy corre con `network_mode: host`, así que ve la IP
      real del peer y los bloqueos van en `input` (nftables), no en `DOCKER-USER`.
- [x] **TLS:** Caddy `tls internal`, raíz instalada en los clientes. Ver
      `docs/arquitectura.md`.
- [x] Resolución del nombre en el celular (**iPhone**): **se descartó el DNS**.
      La app de WireGuard para iOS manda *todas* las consultas al DNS del
      túnel, así que con la notebook apagada el iPhone se quedaría sin
      navegación. El iPhone entra **por IP**: `https://10.8.0.1`. Caddy sirve el
      mismo sitio con las dos direcciones (`{$VAULT_HOST}, {$WG_SERVER_IP}`) y
      emite un certificado con la IP como SAN; `default_sni` cubre a los
      clientes que entran por IP sin mandar SNI. Contra: **sin passkey en el
      iPhone** (WebAuthn exige un dominio). El 2FA queda en TOTP.
- [x] Raíz de Caddy instalada en el iPhone como perfil (huella SHA-256
      verificada a mano: `1D:9C:42:8F…4F:64:B5:15`) y con confianza total. Safari
      y la app de Bitwarden para iOS la aceptan sin advertencias.
- [x] Login desde la app de iOS por la VPN: en el log de Caddy queda un `400`
      (pide el segundo factor) y un `200`. Un login correcto con 2FA suma un
      único 400 para fail2ban, como se esperaba.
- [x] **IP de la notebook en la Wi-Fi:** no se hace reserva DHCP en el router.
      Si la IP cambia, se edita el `Endpoint` del túnel en el iPhone
      (`ip -4 -br addr show wlan0` para verla).
- [x] **Permisos de `/var/log/bitwarden`:** el log de nginx guarda el token de
      acceso en la URL del WebSocket y era legible por cualquiera (755/644).
      Ahora 750 + ACL de lectura para `adm` (`setup.sh`); verificado después de
      reiniciar el contenedor.
- [x] **Arranque después de reiniciar la notebook:** wg0, firewall, fail2ban,
      Caddy y Bitwarden vuelven solos (verificado el 2026-12-12).
- [x] **fail2ban no excluye a la notebook (decidido):** `ignoreip` no incluye
      `10.8.0.1`, a propósito. Excluirla dejaría intentos ilimitados a cualquier
      programa o persona que use la notebook. Costo: 5 errores en 10 minutos
      bloquean a la propia notebook 1 h (cada login correcto con 2FA suma un
      400). Desbloqueo: `sudo fail2ban-client set bitwarden-caddy unbanip 10.8.0.1`.
      En la demo, correr T7 al final o tener el desbloqueo a mano.
- [ ] El Wi-Fi de la facultad puede aislar clientes o bloquear UDP → **hotspot del
      celular como red de respaldo** para la demo. **Plan:** ir al aula del
      examen unos días antes y probarlo ahí (que el iPhone llegue a la notebook
      por UDP 51820). En otra red la notebook tiene otra IP: editar el
      `Endpoint` del túnel en el iPhone (y agregar ese SSID a la activación a
      pedido, o prender el túnel a mano). El día del examen la IP puede ser
      otra que la del ensayo: volver a mirarla.

## 9. Borrador del plan de pruebas (validación de controles)

Versión detallada: `docs/plan-de-pruebas.md`.

| # | Control | Prueba | Resultado esperado |
|---|---|---|---|
| T1 | VPN | Llegar al servicio con y sin WireGuard activo | Sin VPN no responde; con VPN funciona |
| T2 | Firewall | Escaneo de puertos de la notebook desde la LAN | Solo el puerto UDP de WireGuard abierto |
| T3 | TLS | Capturar tráfico (Wireshark/tcpdump) durante un login | Solo se ve texto cifrado TLS/WireGuard |
| T4 | TLS | Inspeccionar el certificado y la cadena | Cadena válida hasta la raíz configurada |
| T5 | Zero-knowledge | Inspeccionar la base del servidor | Ítems guardados solo como texto cifrado |
| T6 | MFA | Login con la contraseña correcta y sin 2FA o con 2FA incorrecto | Acceso denegado; queda registrado |
| T7 | Fuerza bruta | Logins fallidos repetidos desde un cliente de prueba | IP bloqueada por fail2ban; bloqueo registrado en los logs |
| T8 | KDF | Adivinanza offline sobre una bóveda de prueba: contraseña maestra débil vs fuerte | La débil se recupera rápido; la fuerte es inviable (se relaciona con el TP7, parte B) |
| T9 | Autenticación de dispositivos | Un peer WireGuard con clave desconocida intenta conectar | Handshake rechazado |
| T10 | Respaldo | Respaldo y restauración de la bóveda | Datos recuperados intactos |
| T11 | Disponibilidad | Detener el servidor; usar los clientes móvil y de navegador | Bóveda legible y autocompletado funcionando; guardar/editar falla (documenta §7) |

Guardar evidencia (capturas, salidas de comandos) de cada prueba → sección 7 del
informe.

## 10. Plan de la semana sugerido

| Día | Trabajo |
|---|---|
| 1 | Diagrama de arquitectura + esqueleto del repo (`docker-compose.yml`, `Caddyfile`, `.env.example`, `setup.sh`) |
| 2 | Bitwarden lite + Caddy/TLS funcionando; crear cuentas ficticias; activar TOTP + passkey |
| 3 | WireGuard + firewall; fail2ban (resolver los pendientes de §8) |
| 4 | Ejecutar las pruebas T1–T11, juntar evidencia |
| 5 | Informe: secciones teóricas (criptografía, KDF, autenticación, TLS, WireGuard) + alternativas |
| 6 | Informe: diseño, implementación, resultados, limitaciones, conclusiones; enviar a los profesores |
| 7 | Ensayo de la demo (con hotspot), preparación de preguntas para la defensa |

## 11. Convenciones del repositorio

- **Nunca se suben secretos:** `.env`, clave de instalación, claves privadas de
  WireGuard, claves TLS, base de datos, respaldos. Solo se suben plantillas
  `*.example` (ver `.gitignore`). Las claves se generan en la notebook.
- La configuración del host (Docker, WireGuard, fail2ban, firewall) está
  automatizada en `setup.sh` (necesita `sudo`).
- Código, configuraciones, comentarios, documentación del repo y mensajes de
  commit en **español** (cambiado el 2026-12-09); conventional commits; **sin
  líneas de atribución a IA**.
- El **informe y la demo son en español** (neutro, profesional).
- El material de la materia para consulta está en el otro repo del responsable,
  `franwe-jpg/laboratorios-RyA` (`docs/u05`–`u08`): firewall/IDS/IPS (U5),
  criptografía incl. TLS y WireGuard (U6), autenticación incl. Argon2, TOTP,
  passkeys (U7), monitoreo/syslog (U8).

## 12. Próximo paso

**Día 1 terminado** (arquitectura, plan de pruebas, esqueleto del repo).

**Día 2 terminado (2026-12-09):**
- `setup.sh` ejecutado: WireGuard (`wg0` 10.8.0.1), firewall `inet arys`,
  fail2ban y contenedores en marcha. Caddy escucha solo en 10.8.0.1:443.
- Logs legibles sin sudo vía grupo `adm` (journald + `/var/log/caddy` 0640).
- Cuenta de prueba principal con contraseña fuerte y **TOTP** (Google
  Authenticator). Cuenta débil para T8 sin 2FA.
- **Passkey:** no desde la notebook (no hay autenticador y el responsable no
  quiere usar Bluetooth). El iPhone tiene **Face ID**: la passkey se puede
  registrar desde el propio iPhone una vez conectado a la VPN. Si no se hace,
  se explica en la teoría y va a Limitaciones.
- El celular de pruebas es un **iPhone**.
- Borrador informal de explicaciones en `docs/borrador.md` (se exporta a
  `docs/borrador.odt`).

Registro de cuentas nuevas deshabilitado
(`globalSettings__disableUserRegistration=true` en `.env`).

**Día 3, iPhone terminado (2026-12-11):**
- Peer `iphone` → `10.8.0.2` con `agregar-peer.sh` (QR). Handshake verificado
  con `wg show`.
- Sin DNS en el túnel: el iPhone usa `https://10.8.0.1` (ver §8). Cambio en
  `caddy/Caddyfile`.
- Raíz de la CA instalada en el iPhone; app de Bitwarden configurada como
  autoalojada en `https://10.8.0.1`, login con la cuenta de prueba principal
  (contraseña maestra + TOTP).
- Activación a pedido del túnel: **solo Wi-Fi, solo el SSID de casa**. Con
  datos móviles el `Endpoint` (IP privada) no es alcanzable.
- Notificaciones push **rechazadas** en la app: en iOS pasarían por el relay de
  Bitwarden Inc. y Apple. La app sincroniza al abrirse.
- Autocompletado de iOS activado. Probado con un ítem ficticio
  (`https://github.com/login`): lo sugiere en ese dominio, no en otro
  (`gitlab.com`), y el ítem creado desde el iPhone aparece en el web vault de la
  notebook.

**Días 3–6 terminados (2026-12-12):**
- Firewall y fail2ban verificados; logs de Bitwarden cerrados a otros usuarios.
- Pruebas **T1–T11 hechas (11/11)**, con resultado, scripts e imágenes de
  evidencia en `docs/resultados-pruebas.md` y `docs/img/`.
- **Informe final** terminado (10 secciones). Es un entregable aparte: vive en
  `docs/informe.*`, ignorado por git.

**Sigue (lo único pendiente):** el ensayo en el aula del examen, con el hotspot
como respaldo. Lista de pasos en `docs/dia-aula.md` (ver también §8).
