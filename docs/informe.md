+++
title: Gestor de contraseñas autoalojado con defensa en profundidad
course: Auditoría y Seguridad de Sistemas · ARyS · IF046
institution: UNPSJB — Sede Trelew
author: Soler, Franco Martín
date: Diciembre 2026
note: El desarrollo de este trabajo de laboratorio fue asistido por la IA Claude (Anthropic). La infraestructura se automatizó con contenedores Docker y scripts para facilitar la reproducibilidad de las pruebas.
+++

# 1. Introducción y objetivos

La mayoría de las personas usa decenas de servicios en línea y, para no tener que recordar una contraseña distinta por cada uno, termina reutilizando la misma en muchos sitios. Esa reutilización es, según la Unidad 7, una de las mayores debilidades del factor "algo que se sabe": una sola filtración expone todas las cuentas que comparten la contraseña. La respuesta práctica a este problema es un gestor de contraseñas, que permite generar y guardar una contraseña única y fuerte por sitio, y recordar una sola: la contraseña maestra.

Ahora bien, un gestor de contraseñas concentra en un único lugar los secretos más sensibles de una persona. Confiarlos a un servicio en la nube de un tercero es una opción válida, pero traslada la custodia de esos datos a una empresa. Este trabajo explora la alternativa opuesta: **alojar el gestor en infraestructura propia**, de modo que la bóveda viva en un servidor bajo control del usuario. Esa decisión gana en soberanía sobre los datos, pero agrega una responsabilidad nueva: asegurar ese servidor es ahora tarea de quien lo administra.

El objetivo del trabajo es, entonces, **implementar un gestor de contraseñas autoalojado y protegerlo aplicando una estrategia de defensa en profundidad**. La defensa en profundidad es el principio, visto desde la Unidad 1, de no confiar la seguridad a un único control, sino de disponer varias capas independientes: si una falla, las demás siguen conteniendo al atacante. No alcanza con instalar la herramienta y mostrarla funcionando; el trabajo investiga y explica cómo funciona cada mecanismo de seguridad y, sobre todo, **valida en un laboratorio que cada control es efectivo**, mediante pruebas que demuestran su comportamiento ante un intento de abuso.

Concretamente, los objetivos son:

- Montar una bóveda de contraseñas con cifrado del lado del cliente (modelo de conocimiento cero), de forma que el servidor nunca vea los datos en claro.
- Protegerla con autenticación fuerte: contraseña maestra más un segundo factor.
- Exponer el servicio únicamente a los dispositivos autorizados, sin publicarlo en internet, mediante una red privada virtual.
- Cifrar todo el transporte con TLS y una autoridad certificante propia.
- Detectar y frenar los intentos de fuerza bruta, y registrar los eventos de autenticación para su auditoría.
- Diseñar y ejecutar un conjunto de pruebas que demuestren la efectividad de cada capa, usando exclusivamente cuentas y contraseñas ficticias.

Queda explícitamente fuera del alcance la federación de identidades y el inicio de sesión único (SSO) con herramientas como Authelia o Keycloak, que exceden el objetivo de un gestor de un solo usuario. El laboratorio se monta sobre una notebook con Kali Linux, que luego queda como servidor real de uso personal.

# 2. Marco teórico

Esta sección reúne los conceptos en los que se apoya la solución. Cada uno se vincula con la unidad de la materia donde se estudió, para dejar claro el fundamento teórico detrás de cada decisión de implementación.

## 2.1 Cifrado de la bóveda y conocimiento cero

El corazón de un gestor de contraseñas es cómo protege los datos que guarda. La propiedad que se busca es el **conocimiento cero** (zero-knowledge): el servidor almacena la bóveda, pero no puede leerla, porque el cifrado y el descifrado ocurren únicamente en el cliente (la aplicación, la extensión del navegador o el vault web).

El mecanismo se apoya en los conceptos de la Unidad 6. Cuando el usuario escribe la contraseña maestra, el cliente no la envía a ningún lado; hace dos cosas distintas con ella, y conviene no confundirlas, porque esa distinción —**autenticar no es lo mismo que descifrar**— atraviesa todo el trabajo. Por un lado, deriva una clave maestra pasando la contraseña y el correo por una función de derivación de clave (ver 2.2); esa clave nunca abandona el dispositivo. Por otro lado, calcula a partir de ella un hash de autenticación, y eso —no la contraseña— es lo único que viaja al servidor para probar la identidad.

La clave maestra no cifra directamente cada contraseña guardada. Protege, en cambio, a otra clave: una clave simétrica generada al azar cuando se crea la cuenta, que es la que cifra todos los ítems de la bóveda. Esta indirección tiene una razón práctica: si el usuario cambia su contraseña maestra, solo hay que volver a cifrar esa única clave, no los miles de ítems. En el servidor queda guardada esa clave ya cifrada, inútil sin la contraseña maestra.

El cifrado de cada ítem usa **AES-256 en modo CBC** para la confidencialidad más **HMAC-SHA256** para la integridad (un esquema de cifrar-y-luego-autenticar). AES es el estándar de cifrado simétrico (FIPS 197) y SHA-256 la función de hash (FIPS 180-4), ambos vistos en la Unidad 6. Vale una observación honesta para la defensa: la Unidad 6 marca como estándar actual los modos AEAD (como AES-GCM o ChaCha20-Poly1305), que cifran y autentican en una sola operación; la combinación AES-CBC más HMAC que usa Bitwarden es anterior, pero, implementada correctamente, sigue siendo segura.

## 2.2 Contraseña maestra y funciones de derivación de clave (KDF)

Toda la seguridad de la bóveda descansa, en última instancia, en la contraseña maestra. Por eso importa cómo se la procesa. La Unidad 7, al tratar el almacenamiento seguro de contraseñas, establece que nunca se guarda una contraseña en texto plano, sino un hash, y que ese hash debe cumplir dos condiciones: una **sal** única por usuario, que anula las *rainbow tables*, y una **función lenta y costosa en memoria**, que encarece el intento por intento en un ataque offline.

Una función de derivación de clave (KDF) es precisamente eso: una función de hash hecha lenta a propósito. El trabajo contempla las dos que menciona la Unidad 7:

- **PBKDF2** (RFC 2898) repite un HMAC-SHA256 muchas veces —en este despliegue, 600.000 iteraciones, el valor por defecto de la herramienta y la recomendación vigente de OWASP— usando el correo como sal. Su limitación conocida es que consume poca memoria, por lo que una GPU o un ASIC pueden probar muchas contraseñas en paralelo.

- **Argon2id** (RFC 9106), ganador de la *Password Hashing Competition* y recomendado por defecto por la Unidad 7, es *memory-hard*: además de tiempo, obliga a usar mucha memoria por intento. Esto es lo que una GPU no puede paralelizar bien, porque tiene muchos núcleos pero poca memoria por núcleo. Su ventaja no es ser más lento en una CPU, sino resistir mejor al hardware masivo.

La diferencia entre estas dos funciones, y el hecho de que el KDF solo protege si la contraseña no es adivinable, se demuestran empíricamente en la prueba de recuperación offline (T8).

## 2.3 Autenticación y segundo factor

La Unidad 7 distingue el trío AAA: autenticación (probar quién es), autorización (qué puede hacer) y *accounting* o registro (qué hizo). También ordena los factores de autenticación en categorías: algo que se sabe (la contraseña), algo que se tiene (un dispositivo, una llave) y algo que se es (biometría). La autenticación multifactor (MFA) combina factores de **categorías distintas**; por eso contraseña más código del teléfono es MFA, mientras que dos contraseñas no lo son.

El segundo factor elegido es **TOTP** (RFC 6238), la contraseña de un solo uso basada en el tiempo. Al activarlo, servidor y cliente comparten un secreto; cada 30 segundos, ambos calculan de forma independiente el mismo código de seis dígitos con un HMAC-SHA1 sobre la hora, sin necesidad de comunicarse. El teléfono genera el código incluso sin conexión. Su límite, señalado por la Unidad 7, es que **no resiste el phishing**: un código interceptado por una página falsa puede reusarse en el sitio real dentro de su ventana de validez, porque el código no sabe en qué sitio se lo está escribiendo.

La alternativa superior es **FIDO2 / WebAuthn**, con sus credenciales sincronizables llamadas *passkeys*. En lugar de un secreto compartido, el dispositivo guarda una clave privada por sitio y firma un desafío del servidor; la firma está ligada al dominio de origen, de modo que una web falsa no puede reutilizarla. Es resistente al phishing por diseño, y como el servidor solo guarda la clave pública, un robo de la base no entrega ningún secreto de autenticación. Más adelante se explica por qué, en este despliegue, el teléfono quedó con TOTP y no con passkey.

## 2.4 TLS, certificados y cadenas de confianza

Para que el tráfico entre el cliente y el servidor no pueda ser leído ni alterado se usa **TLS 1.3** (RFC 8446), el protocolo que la Unidad 6 describe como el candado de la web, que solo admite cifradores AEAD y exige *forward secrecy*. El TLS no es opcional en este caso: el vault web usa la API WebCrypto del navegador, que solo está disponible en un contexto seguro (una página HTTPS).

Un certificado liga una identidad (un nombre de servidor) a una clave pública, y está firmado por una Autoridad Certificante (CA). La Unidad 6, al tratar la PKI, explica la **cadena de confianza**: si se confía en una raíz y cada eslabón firma al siguiente (raíz → intermedia → hoja), se puede verificar la identidad de un servidor desconocido mediante certificados X.509 (RFC 5280). Como el nombre interno elegido no existe en internet, no puede obtenerse un certificado de una CA pública como Let's Encrypt; por eso el proxy genera su **propia CA interna**, cuya raíz se instala manualmente en cada dispositivo. Esa raíz es el ancla de confianza, y su verificación —comparar su huella por un canal aparte— es el único punto que un sistema no puede automatizar.

## 2.5 WireGuard y la autenticación de dispositivos

El acceso al servidor se restringe con una VPN. Se eligió **WireGuard**, que la Unidad 6 presenta como la VPN moderna y minimalista, basada en Curve25519 para el intercambio de claves y ChaCha20-Poly1305 para el cifrado autenticado, incorporada al kernel de Linux. WireGuard no usa usuario y contraseña: cada dispositivo tiene un par de claves (pública y privada), igual que SSH. El servidor solo conversa con los dispositivos cuya clave pública tiene registrada. Durante el *handshake* (protocolo Noise), cada parte demuestra poseer la clave privada correspondiente a la pública que la otra conoce, sin transmitirla nunca, y de ahí surgen las claves de sesión, que se renuevan cada dos minutos.

Dos propiedades resultan centrales para la defensa. Primero, WireGuard es "silencioso": a un paquete que no viene firmado por una clave conocida no le responde nada, ni siquiera un error, de modo que desde afuera su puerto no se distingue de uno filtrado. Segundo, mediante el *cryptokey routing*, la dirección interna de cada par queda atada a su clave; por eso, dentro del túnel, una dirección IP no se puede falsificar, lo que permite que las capas superiores confíen en ella. A esto se le agrega una clave precompartida (PSK) por dispositivo, una capa simétrica adicional que aporta resistencia frente a un futuro adversario con cómputo cuántico.

## 2.6 Firewall, detección de intrusiones y monitoreo

La capa de red se apoya en la Unidad 5. El firewall del host se implementa con **nftables**, el framework moderno de netfilter que reemplazó a iptables. Es un firewall de host (corre en la propia máquina) y con inspección de estado (recuerda las conexiones establecidas). Lo esencial es su **política**: la Unidad 5 contrapone *default deny* —bloquear todo y habilitar solo lo necesario, alineado con el principio de menor privilegio— contra *default allow*, y marca la primera como la correcta. La configuración de este trabajo es exactamente esa: política de descarte, con apenas dos excepciones.

La defensa contra la fuerza bruta se construye con **fail2ban**, que en los términos de la Unidad 5 funciona como un IDS de host (HIDS): vigila el equipo observando sus logs y, además, actúa bloqueando. Su método es por firmas: una expresión regular que describe el patrón de un intento de autenticación fallido. Cuando detecta varios en poco tiempo desde una misma dirección, ordena al firewall bloquearla.

Finalmente, los registros de eventos se encuadran en la Unidad 7 (son la tercera A, el *accounting*) y en la Unidad 8. Esta última advierte que un log que vive solo en el equipo sirve de poco, porque un intruso puede borrarlo, y describe como paso siguiente su centralización vía syslog y su correlación en un SIEM. En un despliegue de un solo host y un solo usuario no se montó un SIEM, pero sí se protegieron los logs y se dejó señalado ese camino como mejora.

# 3. Estado del arte

Los gestores de contraseñas modernos comparten un modelo común: cifrado del lado del cliente con conocimiento cero, un generador de contraseñas y, cada vez más, soporte de passkeys. Se los puede agrupar en tres familias según dónde viven los datos.

La primera son los **servicios en la nube** (Bitwarden, 1Password, Dashlane y otros), donde la bóveda cifrada se sincroniza a través de los servidores del proveedor. Son los más cómodos y los que mejor resuelven el acceso multidispositivo y la recuperación, a cambio de confiar la custodia del dato cifrado —y la disponibilidad del servicio— a un tercero.

La segunda son los **gestores basados en archivo**, como KeePassXC, que guardan una base cifrada local (formato KDBX) sin ningún servidor, y que el usuario sincroniza por su cuenta con una herramienta como Syncthing o un disco en la nube. Su gran virtud es que funcionan completamente sin conexión, incluso para editar.

La tercera, en la que se inscribe este trabajo, son los **gestores autoalojados**: el mismo modelo cliente-servidor de la nube, pero con el servidor bajo control del usuario. Bitwarden ofrece una versión autoalojable, y existe además Vaultwarden, una reimplementación comunitaria de su servidor. Esta familia busca combinar la comodidad del modelo sincronizado con la soberanía sobre los datos.

En paralelo, la tendencia de fondo que marca la Unidad 7 es el movimiento hacia lo *passwordless*: las passkeys (FIDO2), al eliminar el secreto compartido y resistir el phishing, se perfilan como el reemplazo de la contraseña. Los gestores actuales ya actúan como repositorio de passkeys, además de contraseñas, lo que los posiciona como pieza central de ese tránsito.

# 4. Análisis de alternativas y justificación de herramientas

La elección concreta se dio entre tres opciones: Bitwarden en su edición ligera (Bitwarden lite), Vaultwarden y KeePassXC.

**KeePassXC** se descartó primero, no por deficiente, sino por no corresponder al objetivo. Al ser basado en archivo y sin servidor, no hay nada que asegurar en el sentido de este trabajo, cuyo eje es endurecer un servidor. De todos modos es el punto de comparación correcto para discutir la disponibilidad: KeePassXC funciona sin conexión para editar, justo lo que un servidor autoalojado no puede ofrecer cuando está apagado. Esa comparación reaparece en las limitaciones.

La decisión real fue entre **Bitwarden lite y Vaultwarden**, y es la más interesante, porque ambos usan exactamente las mismas aplicaciones oficiales de Bitwarden: Vaultwarden reimplementa en Rust la API del servidor. Vaultwarden tienta porque ofrece gratis varias funciones que en Bitwarden son premium (adjuntos cifrados, autenticador integrado, acceso de emergencia). Sin embargo, hay una diferencia de fondo que conecta directamente con el **principio de Kerckhoffs** de la Unidad 6: un sistema debe ser seguro aunque todo sea público excepto la clave, razón por la cual los algoritmos sólidos son los que están auditados por la comunidad. "Código abierto" no es sinónimo de "auditado". Bitwarden publica auditorías de terceros; Vaultwarden es un proyecto comunitario que se desliga explícitamente de la responsabilidad por pérdida de datos.

Conviene ser justo con el argumento. El punto no es que Vaultwarden sea inseguro: ambos proyectos tuvieron vulnerabilidades (CVE) a lo largo del tiempo. El punto es el **proceso** que revisa el código que aplica la autenticación, el segundo factor y la autorización, que es donde el servidor sí importa. Aquí es útil separar dos planos. La confidencialidad de la bóveda no depende de la implementación del servidor, porque el cifrado ocurre en los clientes oficiales en los dos casos: una base robada entrega texto cifrado de cualquier manera. Pero el servidor sí aplica la autenticación y la autorización, y sirve el código del vault web; un bug del servidor puede saltear esos controles sin importar la configuración. En este despliegue la exposición es baja, porque solo los dispositivos enrolados en la VPN llegan al servidor y hay un único usuario, pero la elección del servidor oficial es la más defendible para un trabajo cuyo eje es la seguridad. Aplicar parches es obligatorio en cualquiera de los dos casos.

Por estas razones se eligió **Bitwarden lite**, la edición oficial de un solo contenedor (antes llamada Bitwarden Unified, salida de su etapa beta en diciembre de 2025), pensada para uso personal y entornos domésticos: requiere alrededor de 200 MB de memoria y una sola imagen, frente a la edición estándar, mucho más pesada y multicontenedor. Vaultwarden queda contemplado como posible migración posterior al examen, atractiva por sus funciones premium para el uso diario; como la infraestructura de seguridad de este trabajo (proxy, VPN, firewall y fail2ban) es independiente del contenedor de la bóveda, esa migración implicaría cambiar únicamente ese contenedor y su filtro de detección, sin rehacer el resto.

# 5. Diseño y arquitectura de la solución

La solución se organiza como una sucesión de capas, cada una pensada para contener una amenaza distinta y para seguir protegiendo aunque la anterior falle. Es la defensa en profundidad de la Unidad 1 llevada a un diseño concreto.

| Capa | Componente | Amenaza que mitiga | Si falla, qué queda |
|---|---|---|---|
| Red | nftables (política de descarte) | Escaneo y acceso desde la red local | WireGuard sigue sin responder a quien no tiene clave |
| Acceso | WireGuard | Dispositivos no autorizados | TLS más el login con segundo factor |
| Transporte | Caddy más TLS | Captura o alteración del tráfico | Dentro del túnel ya hay cifrado WireGuard |
| Autenticación | Contraseña maestra más TOTP | Robo de la contraseña | fail2ban limita los intentos |
| Fuerza bruta | fail2ban | Prueba masiva de contraseñas o códigos | El KDF encarece cada intento |
| Datos | Cifrado del lado del cliente | Robo de la base o del servidor completo | La base solo contiene texto cifrado |
| Auditoría | Logs de Caddy, Bitwarden, fail2ban y journald | Ataques que pasan inadvertidos | — |

El componente de bóveda es **Bitwarden lite**, que corre en un contenedor Docker y escucha únicamente en la dirección de loopback del host (127.0.0.1:8080), en HTTP plano, sin exponer nada hacia afuera. Delante de él se ubica **Caddy**, un proxy inverso que corre en la red del host, termina el TLS con la CA interna y escucha solo en la dirección de WireGuard (10.8.0.1:443). Desde la red local o desde internet no hay ningún puerto web accesible.

El flujo de un inicio de sesión ilustra cómo colaboran las capas. Primero, la aplicación levanta el túnel WireGuard mediante el *handshake* con claves Curve25519 y la clave precompartida. Dentro del túnel abre una conexión HTTPS hacia la bóveda; Caddy presenta un certificado de su CA interna y el cliente lo valida contra la raíz instalada. El cliente deriva entonces la clave maestra con el KDF a partir de la contraseña y el correo, y envía al servidor solo un hash de autenticación, nunca la contraseña. Caddy registra ese pedido y lo reenvía a Bitwarden por el loopback. Bitwarden compara el hash y pide el segundo factor (TOTP); si todo es correcto, emite el token y entrega la clave simétrica protegida y los ítems, todo cifrado. El cliente descifra localmente con la clave derivada: se ve una vez más que autenticar y descifrar son operaciones separadas.

En cuanto a la exposición, solo dos puertos son visibles en la red: el UDP 51820 de WireGuard, que responde únicamente a pares con clave válida, y el TCP 443, accesible solo a través del túnel. La bóveda (8080) y la API de administración del proxy quedan atadas al loopback.

Varias decisiones de diseño merecen justificarse. El proxy corre en la red del host, y no en la red de Docker, para que vea la dirección IP real del par de WireGuard; así fail2ban puede bloquear en la cadena de entrada del firewall sin tener que lidiar con la traducción de direcciones de Docker. fail2ban lee el log de acceso del proxy, y no el de Bitwarden, para no depender de que el log de identidad incluya la IP del cliente, algo que no está documentado. El firewall se define en una tabla propia de nftables, de modo de no interferir con las tablas que gestionan Docker y el propio fail2ban. La VPN es de túnel dividido y sin reenvío: los clientes enrutan por el túnel solo el tráfico hacia el servidor, y el host no reenvía, de manera que la VPN da acceso al servidor y a nada más. Para la base de datos se usa SQLite, suficiente para un único usuario y cómodo porque reduce el respaldo a un archivo.

Un punto de diseño propio del teléfono merece mención. En la notebook, el nombre interno de la bóveda se resuelve con el archivo de *hosts*, pero iOS no permite editarlo. La alternativa de libro sería un servidor DNS dentro de la VPN, pero la aplicación de WireGuard para iOS envía todas las consultas DNS al servidor del túnel mientras este está activo; con el servidor apagado, el teléfono se quedaría sin navegación. Para evitar ese compromiso se optó por que el teléfono acceda **por dirección IP** (https://10.8.0.1), con la CA emitiendo un certificado que incluye esa IP. El costo de esta decisión es que WebAuthn exige un nombre de dominio y no funciona sobre una IP, por lo que el teléfono queda sin passkey y conserva TOTP como segundo factor.

# 6. Implementación del laboratorio

El laboratorio se montó sobre una notebook con Kali Linux, que cumple el doble rol de equipo de trabajo y de servidor real posterior. Toda la configuración del host está automatizada en un script idempotente (`setup.sh`), de modo que puede volver a ejecutarse sin romper nada, y los secretos (claves, certificados, base de datos, variables de entorno) se generan en la máquina y nunca se suben al repositorio, que solo contiene plantillas de ejemplo.

Los contenedores se definen con Docker Compose: el de Bitwarden lite, limitado al loopback y con la base SQLite y las claves del servidor en un volumen montado, y el de Caddy en la red del host. El proxy se configura con unas pocas directivas: escuchar solo en la IP de WireGuard, emitir certificados con su CA interna (`tls internal`) y registrar cada pedido en un log en formato JSON, que es la fuente de datos de fail2ban. Para el teléfono, el sitio se publica con dos direcciones —el nombre interno y la IP del túnel— y el proxy entrega el certificado correspondiente según cómo se lo invoque.

El usuario del sistema no se agrega al grupo `docker`, porque pertenecer a ese grupo equivale a tener privilegios de administrador sin pasar por `sudo`. Esto plantea un desafío para leer los logs de los contenedores sin privilegios, que se resuelve enviando la salida de los contenedores a journald y montando los logs del proxy en una carpeta legible por el grupo `adm`. De ese modo la auditoría no requiere acceso a Docker.

WireGuard se configura con la interfaz `wg0` en la dirección 10.8.0.1 y el puerto UDP 51820. El alta de cada dispositivo se hace con un script (`agregar-peer.sh`) que genera sus claves, lo agrega al servidor en caliente e imprime un código QR con su configuración para escanear desde la aplicación móvil. El firewall se aplica desde un archivo de reglas de nftables con política de descarte, que acepta únicamente el puerto de WireGuard desde cualquier interfaz y el 443 solo por `wg0`. fail2ban se configura con un filtro propio que reconoce en el log del proxy un intento de autenticación fallido (un POST al endpoint de token que responde con código 400) y, tras cinco fallos en diez minutos, bloquea la IP durante una hora mediante nftables.

Para las pruebas se crearon dos cuentas ficticias: una principal, con contraseña maestra fuerte y TOTP activado en una aplicación autenticadora, usada para la demostración general, y otra con contraseña maestra deliberadamente débil y sin segundo factor, destinada exclusivamente a la prueba del KDF. El registro de cuentas nuevas quedó deshabilitado en el servidor. Se complementó la infraestructura con scripts de respaldo y restauración de la bóveda, y con un conjunto de scripts que automatizan varias de las pruebas de validación.

El acceso real desde el teléfono se resolvió en cuatro pasos: el enrolamiento del dispositivo en la VPN mediante el código QR, la resolución del servicio por IP (en lugar del DNS en el túnel, por las razones ya explicadas), la instalación de la raíz de la CA como perfil de confianza en iOS —verificando su huella SHA-256 por un canal aparte— y, por último, la configuración de la aplicación de Bitwarden en modo autoalojado contra la dirección del servidor.

# 7. Pruebas realizadas y análisis de resultados

Siguiendo el requisito del enfoque, las pruebas se plantean como **validación de controles** en el propio laboratorio, no como ataques, y se ejecutan con cuentas y contraseñas ficticias. El objetivo de cada una es demostrar que una capa de defensa se comporta como se espera ante un intento de abuso. El cuadro siguiente resume las once pruebas; luego se analizan las más relevantes con su evidencia.

| # | Control | Qué se probó | Resultado |
|---|---|---|---|
| T1 | VPN | Alcanzar la bóveda con y sin WireGuard | Sin VPN no responde; con VPN funciona |
| T2 | Firewall | Escaneo de puertos desde la red local | Todos los puertos TCP filtrados; UDP de WireGuard silencioso |
| T3 | TLS | Captura de tráfico durante un login | En la Wi-Fi solo WireGuard; dentro del túnel, TLS 1.3 |
| T4 | TLS | Validación del certificado y la cadena | Válida solo contra la raíz propia |
| T5 | Conocimiento cero | Inspección de la base del servidor | Solo texto cifrado |
| T6 | MFA | Login con contraseña correcta y 2FA inválido | Acceso denegado sin el segundo factor |
| T7 | Fuerza bruta | Logins fallidos repetidos | IP bloqueada por fail2ban |
| T8 | KDF | Recuperación offline: contraseña débil vs fuerte | La débil cae; la fuerte es inviable |
| T9 | Autenticación de dispositivos | Par con clave desconocida | Handshake rechazado |
| T10 | Respaldo | Respaldo y restauración de la bóveda | Datos recuperados intactos |
| T11 | Disponibilidad | Detener el servidor y usar el cliente móvil | Lectura y autocompletado sí; guardar no |

**T1 — La VPN como única puerta.** Desde el teléfono, con el túnel apagado, el navegador no logra conectarse al servidor; con el túnel encendido, carga el vault web. Del lado del servidor, el log del proxy no muestra ningún pedido mientras la VPN está apagada, y una ráfaga de pedidos apenas se enciende. Se confirma que sin WireGuard el servicio es inalcanzable, porque no hay ningún puerto que responda en la dirección de la red local.

**T2 — El firewall no expone nada.** Desde otra notebook en la misma red, pero fuera de la VPN, se escaneó el servidor con nmap.

![Escaneo de puertos con nmap desde otro equipo de la red: todos los puertos TCP aparecen como filtrados y el UDP de WireGuard como open|filtered.](img/pruebas/T2-firewall-nmap.png)

Los puertos TCP —incluidos el 443 de la bóveda y el 8080 interno— aparecen todos como *filtered*: el firewall los descarta en silencio, sin siquiera un paquete de rechazo que confirme su existencia. El puerto UDP de WireGuard figura como *open|filtered* porque, al no responder sin un handshake válido, nmap no puede distinguirlo de un puerto filtrado. En el servidor, el firewall registró y descartó los paquetes del escaneo. Desde la red local, la notebook es prácticamente invisible.

**T3 — El cifrado en tránsito.** Se capturó el tráfico simultáneamente en la interfaz de la Wi-Fi y en la del túnel, durante una sincronización desde el teléfono.

![Captura de tráfico: en la interfaz de la Wi-Fi todos los paquetes son WireGuard; en la del túnel, TLS 1.3 sin SNI.](img/pruebas/T3-captura-trafico.png)

En la interfaz de la Wi-Fi, la totalidad de los paquetes son WireGuard, sin un solo paquete TLS o HTTP visible: lo único que vería alguien espiando la red local es tráfico cifrado opaco, sin el nombre del sitio ni el contenido. Dentro del túnel ya descifrado aparece una segunda capa, TLS 1.3, y el handshake no lleva SNI, porque el teléfono entra por IP, de modo que ni siquiera el nombre del servicio viaja. Es cifrado en dos capas.

**T4 — La cadena de confianza.** Con la herramienta openssl se validó el certificado del servidor.

![Validación del certificado TLS: sin la raíz propia la verificación falla con el error 20; con la raíz, devuelve 0 (ok); la cadena asciende de la hoja a la intermedia y a la raíz.](img/pruebas/T4-cadena-tls.png)

Sin la raíz propia la verificación falla con el error 20 (no se puede obtener el emisor); con la raíz, el resultado es 0 (ok). La cadena asciende de la hoja a la intermedia y a la raíz de la CA interna. Un certificado que no termine en esa raíz es rechazado, lo que sería la señal de un intento de interposición en el medio.

**T5 — El conocimiento cero.** Se abrió la base de datos del servidor con sqlite3 y se inspeccionó la tabla de ítems.

![Inspección de la base: cada campo es una cadena cifrada con el formato de Bitwarden, y una búsqueda del usuario de prueba en texto plano no arroja resultados.](img/pruebas/T5-zero-knowledge.png)

Cada campo es una cadena cifrada con el formato propio de Bitwarden (AES-256-CBC más HMAC-SHA256); hasta la URL del sitio está cifrada, no solo la contraseña. Una búsqueda del usuario de un ítem de prueba en texto plano sobre toda la tabla no arroja ningún resultado. Quien robe la base completa se lleva ruido: lo único que la abre es la contraseña maestra, lo que conecta directamente con la prueba del KDF.

**T6 — El segundo factor.** Desde el teléfono, en el vault web, se intentó iniciar sesión con la contraseña maestra correcta pero un código TOTP inválido, y luego con el código correcto. Con la contraseña correcta pero sin el segundo factor válido, el servidor deniega el acceso; solo con el código correcto se concede. Se verifica que la contraseña por sí sola no abre la bóveda. Cabe aquí una distinción relevante: al abrir la aplicación móvil solo se pide la contraseña maestra, no el TOTP, porque eso es *desbloquear* la caché local (una operación del cliente), no *iniciar sesión* contra el servidor; el segundo factor se exige en el login completo, que ocurre en el navegador o al enrolar un dispositivo nuevo.

**T7 — La detección de fuerza bruta.** Se dispararon varios intentos de login fallidos contra el servidor desde la propia notebook.

![Prueba de fuerza bruta: tras el quinto login fallido, fail2ban bloquea la IP en nftables; mientras dura el bloqueo el acceso al 443 queda sin respuesta, y se restablece tras desbloquear.](img/pruebas/T7-fuerza-bruta.png)

Al quinto intento fallido, fail2ban bloqueó la dirección en nftables. Mientras duró el bloqueo, un pedido a la bóveda desde esa dirección no obtuvo respuesta: el firewall la descartaba antes de llegar al proxy. Tras desbloquearla, el acceso se restableció. Esta es la defensa en vivo contra la fuerza bruta, complementaria del KDF: fail2ban frena al atacante que prueba contra el servidor en tiempo real, mientras que el KDF frena al que se llevó la base para atacarla offline.

**T8 — La fuerza del KDF.** Es la prueba que cierra la lógica del conocimiento cero. Simula a un atacante que robó la base y prueba contraseñas en su propia máquina, derivando la clave con el mismo algoritmo que Bitwarden.

![Prueba del KDF: en la CPU del laboratorio se logran unos tres intentos por segundo con PBKDF2; la contraseña débil se recupera en el intento 19, mientras que una fuerte de doce caracteres al azar tardaría del orden de 10^15 años.](img/pruebas/T8-kdf.png)

En la CPU del laboratorio, cada intento con PBKDF2 a 600.000 iteraciones cuesta alrededor de 0,35 segundos, es decir unos tres intentos por segundo. La contraseña débil, por estar en las listas de contraseñas comunes (y en la base de filtraciones rockyou, en el puesto 114.294), se recupera en el intento 19, en menos de siete segundos. En cambio, una contraseña fuerte de doce caracteres al azar implica del orden de 10^23 combinaciones: incluso una granja de GPU haciendo mil millones de intentos por segundo tardaría del orden de 10^7 años, muy por encima de la edad del universo. La comparación con Argon2id ilustra por qué esta función resiste mejor al hardware masivo: exige 64 MB de memoria por intento, algo que una GPU, con muchos núcleos pero poca memoria por núcleo, no puede paralelizar. La conclusión es la clave del trabajo: el KDF encarece cada intento, pero solo protege si la contraseña no es adivinable; la débil cae igual porque se la prueba primero.

**T9 — La autenticación de dispositivos.** Se creó una interfaz de WireGuard de prueba con una clave que el servidor no conoce, se intentó el handshake, y luego se repitió tras registrar esa clave.

![Autenticación de dispositivos: con la clave sin registrar el handshake es rechazado; con la misma interfaz, tras registrar la clave en el servidor, el handshake se completa.](img/pruebas/T9-autenticacion-dispositivos.png)

Con la clave sin registrar, el handshake no se completa y el servidor no responde nada. Con la misma interfaz, apenas se registra la clave en el servidor, el handshake se completa en segundos. El contraste es la demostración de que lo único que decide el acceso es que la clave pública esté registrada: no hay usuario ni contraseña que adivinar, y un dispositivo no autorizado ni siquiera recibe un error, lo que lo vuelve invisible a un escaneo.

**T10 — El respaldo.** Se ejecutó el respaldo, se verificó su integridad por hash, se simuló una pérdida borrando un ítem y se restauró.

![Respaldo y restauración: la bóveda parte de dos ítems, se borra uno, y tras restaurar vuelve a tener los dos, con el hash del respaldo verificado antes y durante la restauración.](img/pruebas/T10-respaldo.png)

La bóveda, que partía de dos ítems, quedó en uno tras el borrado y volvió a tener los dos luego de restaurar, con el ítem recuperado. El hash del respaldo se verificó dos veces, antes de tocar nada y durante la restauración, lo que detectaría cualquier corrupción del archivo. El respaldo es, así, consistente y restaurable, lo que cubre la amenaza de perder la notebook sin copia.

**T11 — La disponibilidad.** Con el cliente móvil ya sincronizado, se detuvo el servidor y se probó la aplicación. Ver una contraseña y autocompletar siguieron funcionando desde la caché cifrada del teléfono. Al intentar guardar un cambio, en cambio, la aplicación esperó y terminó con un aviso de que se agotó el tiempo de espera, con opciones de reintentar o cancelar; al volver a encender el servidor y reintentar, el cambio se guardó. Se confirman los dos lados del compromiso de disponibilidad: con el servidor caído la bóveda es de solo lectura, pero el cambio no se pierde, queda pendiente y se sincroniza al reconectar.

# 8. Limitaciones y posibles mejoras

La solución cumple sus objetivos, pero tiene limitaciones conocidas, varias de ellas consecuencia de decisiones deliberadas.

La más importante es la **disponibilidad**. La notebook que hace de servidor no está encendida las veinticuatro horas, y la prueba T11 mostró qué implica eso: con el servidor apagado, la bóveda queda de solo lectura. Ver contraseñas y autocompletar siguen funcionando desde la caché, pero agregar o editar ítems, y sincronizar entre dispositivos, requieren el servidor en línea. Las sesiones sin conexión, además, vencen pasado un tiempo (del orden de un mes en navegador y escritorio, y más en el móvil). Este es, justamente, el punto donde un gestor basado en archivo como KeePassXC tiene ventaja. Las mitigaciones pasan por dejar la notebook encendida en casa y mantener el túnel del teléfono siempre activo; una mejora de fondo sería alojar el servidor en un equipo de bajo consumo encendido de forma permanente.

Una segunda limitación es que el teléfono **no usa passkey**. Como accede por dirección IP y WebAuthn exige un nombre de dominio, el segundo factor allí es TOTP. Es una decisión consciente a favor de la disponibilidad, para que el teléfono no dependa del servidor para resolver nombres y no se quede sin navegación cuando aquel esté apagado. La mejora pendiente sería resolver el nombre de otra forma —por ejemplo, un perfil de DNS cifrado en iOS que solo derive el dominio interno al servidor, dejando el resto por el DNS habitual—, lo que permitiría registrar una passkey con Face ID, el segundo factor resistente al phishing que recomienda la Unidad 7.

El segundo factor actual, TOTP con una aplicación de un tercero, introduce una **dependencia externa** acotada: si esa aplicación sincroniza el secreto con la nube del proveedor, una copia del secreto reside allí. El riesgo es limitado, porque ese factor por sí solo, sin la contraseña maestra, no abre nada, y el servidor solo es accesible por la VPN. Una mejora alineada con el espíritu del proyecto sería una aplicación autenticadora de código abierto y sin acceso a internet, o una llave física FIDO2.

En el plano del monitoreo, el despliegue registra sus eventos pero **no centraliza los logs ni los correla en un SIEM**, como describe la Unidad 8. Para un host único y un solo usuario no se justifica esa infraestructura, pero queda señalada como el paso natural de crecimiento. Durante el trabajo se corrigió, además, un hallazgo propio: el log interno del servidor registraba en la URL de una conexión el token de sesión, y era legible por cualquier usuario del sistema; se restringieron sus permisos para que solo lo lea el grupo de auditoría, aplicando el principio de menor privilegio.

Otras mejoras posibles incluyen la migración a Argon2id como KDF por defecto, por su mayor resistencia al hardware masivo; la fijación de la dirección del servidor en la red doméstica mediante una reserva en el router, para no tener que editar el extremo del túnel cuando cambia; y, eventualmente, la migración a Vaultwarden para aprovechar sus funciones premium en el uso diario, manteniendo intacta la infraestructura de seguridad.

# 9. Conclusiones

El trabajo logró implementar un gestor de contraseñas autoalojado y protegerlo con una estrategia de defensa en profundidad, y —lo que más valor tiene— demostró en el laboratorio que cada capa cumple su función. Las once pruebas validaron, una por una, los controles diseñados: la VPN como única puerta, el firewall que no expone nada, el doble cifrado en tránsito, la cadena de confianza propia, el conocimiento cero de la base, la exigencia del segundo factor, el bloqueo de la fuerza bruta, la fuerza del KDF frente a una contraseña fuerte, la autenticación criptográfica de los dispositivos, la recuperación por respaldo y los límites de disponibilidad.

De todo el recorrido sobresalen dos ideas que ordenan el resto. La primera es que **autenticar no es descifrar**: el segundo factor protege la puerta (quién puede iniciar sesión), mientras que la contraseña maestra protege el contenido (quién puede leer los datos). Por eso las pruebas de conocimiento cero y del KDF van juntas: si alguien roba directamente la base, el segundo factor no lo frena, y lo único que decide si la bóveda cae es que la contraseña maestra sea fuerte. La segunda idea es que ninguna capa basta por sí sola, pero su combinación eleva mucho el costo de un ataque: para llegar a la bóveda hay que primero estar enrolado en la VPN, luego atravesar el login con segundo factor sin que fail2ban bloquee, y aun teniendo la base, vencer al KDF. Es la defensa en profundidad funcionando.

El resultado es, además, un sistema que el responsable usará como su gestor real. Eso obliga a tomar en serio las limitaciones —sobre todo la disponibilidad y la custodia de los respaldos— y confirma que la seguridad no es un estado que se alcanza una vez, sino una práctica que incluye aplicar parches, cuidar las claves y revisar los controles con regularidad.

# 10. Bibliografía y referencias

**Estándares y especificaciones**

- FIPS 197 — Advanced Encryption Standard (AES). NIST.
- FIPS 180-4 — Secure Hash Standard (SHA-2). NIST.
- RFC 8439 — ChaCha20 and Poly1305 for IETF Protocols.
- RFC 7748 — Elliptic Curves for Security (X25519).
- RFC 5280 — Internet X.509 Public Key Infrastructure Certificate and CRL Profile.
- RFC 8446 — The Transport Layer Security (TLS) Protocol Version 1.3.
- RFC 2898 / RFC 8018 — PKCS #5: Password-Based Cryptography (PBKDF2).
- RFC 9106 — Argon2 Memory-Hard Function for Password Hashing.
- RFC 4226 — HOTP: An HMAC-Based One-Time Password Algorithm.
- RFC 6238 — TOTP: Time-Based One-Time Password Algorithm.
- W3C WebAuthn Level 2 y FIDO2/CTAP (FIDO Alliance).
- NIST SP 800-63B-4 — Digital Identity Guidelines: Authentication and Authenticator Management.
- NIST SP 800-41 Rev. 1 — Guidelines on Firewalls and Firewall Policy.
- Donenfeld, J. A. — WireGuard: Next Generation Kernel Network Tunnel (NDSS 2017).

**Documentación de las herramientas**

- Bitwarden — Install and deploy Lite, Setup two-step login, Export your data, Using Bitwarden offline. https://bitwarden.com/help/
- Caddy — Documentación oficial (reverse_proxy, tls internal). https://caddyserver.com/docs/
- WireGuard — https://www.wireguard.com/
- fail2ban — https://github.com/fail2ban/fail2ban
- nftables — https://wiki.nftables.org/
- Vaultwarden — https://github.com/dani-garcia/vaultwarden
- OWASP — Password Storage Cheat Sheet (iteraciones de PBKDF2).

**Material de la cátedra (ARyS, IF046, UNPSJB)**

- Unidad 1 — Conceptos de seguridad (defensa en profundidad, CIA).
- Unidad 5 — Firewall, IDS y Honeypot.
- Unidad 6 — Criptografía.
- Unidad 7 — Sistemas de Autenticación.
- Unidad 8 — Herramientas de Monitoreo.
- W. Stallings — Fundamentos de Seguridad en Redes (bibliografía de cátedra).
