# Guion de la presentación

## Antes de entrar

En la notebook, con el proyector ya conectado:

```
systemctl is-active wg-quick@wg0 arys-firewall fail2ban docker
sudo wg show
```

Los cuatro tienen que decir `active`, y el peer del celular tiene que tener un
`latest handshake` reciente (en el ensayo del 2026-12-17 funcionó en la red
`universidad`, con la notebook en `10.0.4.127`). Si la IP cambió, editar el
`Endpoint` en la app de WireGuard del celular (ver `dia-aula.md`).

Dejar abiertas y ordenadas tres cosas:

- Las filminas en el navegador, en pantalla completa (`F`). Para ensayar,
  pueden ir a media pantalla junto a este guion: se adaptan solas.
- Una terminal con el comando de la base ya escrito, sin ejecutar (está más
  abajo).
- Este guion impreso o en la otra mitad de la pantalla: las capturas de las
  pruebas están acá adentro, no hace falta abrir ninguna carpeta.

En el celular: túnel `arys` **apagado** en la app de WireGuard, Safari sin
pestañas abiertas, la app de Bitwarden cerrada del todo (deslizarla hacia
arriba en el selector de apps), el autenticador a mano. Nunca en pantalla: la
cuenta real, `.env`, `wireguard/`, `backups/`.

## Primera parte: el problema y la solución (5 min)

**Portada.** "Instalé un gestor de contraseñas en mi propia notebook y lo
protegí con varias capas. Voy a contar cómo funciona cada capa, y después lo
muestro andando con el celular."

**¿Por qué un gestor?** La idea es una sola: una contraseña distinta por sitio
es imposible de recordar, así que alguien tiene que guardarlas. El gestor las
guarda cifradas y se abren con una sola contraseña, la maestra.

**¿Por qué alojarlo yo?** No por desconfiar de la nube, sino porque el trabajo
es justamente asegurar un servidor. Y porque después del examen queda como mi
gestor real.

**Seis capas.** Recorrerlas con la flecha, una por una, con la misma fórmula:
"esta capa frena tal cosa; si falla, queda la siguiente". Firewall, VPN, TLS,
contraseña más código, fail2ban, bóveda cifrada. Cerrar con: "eso es defensa en
profundidad: ninguna alcanza sola, pero juntas cada una encarece el ataque".

**Qué pasa cuando abro la bóveda.** Contar el camino de punta a punta, seis
pasos. Detenerse en el paso 3: la contraseña maestra nunca sale del
dispositivo, viaja solo una huella derivada. Esto prepara la idea central de la
conclusión: entrar no es lo mismo que leer.

## Segunda parte: una capa por filmina (7 min)

En cada una decir qué hace, qué frena y con qué prueba se validó. La prueba se
muestra con la captura que está acá abajo (también se abre tocando la prueba
en la filmina "Once pruebas").

**Firewall (T2).** "La notebook descarta todo lo que llega, salvo la VPN. Ni
siquiera contesta cerrado." Desde otra notebook en la misma red, los cien
puertos más comunes dan *filtered*. Es el *default deny* de la unidad 5.

![T2: escaneo con nmap desde otra notebook de la misma red; todos los puertos filtrados](img/pruebas/T2-firewall-nmap.png)

**VPN WireGuard (T9).** "Solo entran los dispositivos que yo autoricé. Un
dispositivo con otra clave no recibe ni un error." La misma interfaz, el mismo
destino, y el handshake aparece solo cuando la clave está registrada. Es
autenticación criptográfica, sin usuario ni contraseña.

![T9: con la clave sin registrar no hay handshake; al registrarla, conecta en segundos](img/pruebas/T9-autenticacion-dispositivos.png)

**Tráfico cifrado (T3 y T4).** "Quien esté en la misma Wi-Fi ve solo paquetes
WireGuard opacos. Adentro del túnel va TLS 1.3: dos capas de cifrado." Si hay
tiempo, la segunda captura: el certificado valida solo contra mi raíz; sin la
raíz, falla.

![T3: captura en la Wi-Fi (solo WireGuard) y dentro del túnel (TLS 1.3)](img/pruebas/T3-captura-trafico.png)

![T4: la cadena de certificados valida solo con mi raíz instalada](img/pruebas/T4-cadena-tls.png)

**Contraseña más código (T6).** "La contraseña sola no abre nada: el servidor
pide el código del celular." Decir que se ve en vivo en un minuto.

**Cinco errores, una hora bloqueado (T7).** "fail2ban lee el registro del
proxy; al quinto error en diez minutos bloquea la IP en el firewall." En la
captura: el bloqueo, y el pedido que no recibe respuesta mientras dura.

![T7: seis logins fallidos; al quinto fail2ban bloquea la IP y el servidor deja de responderle](img/pruebas/T7-fuerza-bruta.png)

**El servidor guarda ruido (T5 y T8).** Acá va el único comando en vivo. En la
terminal ya preparada, apretar Enter:

```
sqlite3 data/bitwarden/vault.db "select substr(Data,1,90) from Cipher limit 2"
```

"Esto es lo que hay en la base. Ni la contraseña, ni el usuario, ni la
dirección del sitio son legibles. Se descifra en mi dispositivo, nunca en el
servidor." Si la terminal falla, está la captura:

![T5: la base del servidor, campo por campo cifrado; el usuario de prueba no aparece en texto plano](img/pruebas/T5-zero-knowledge.png)

Después: si roban la base, lo único que la abre es la maestra, y cada intento
cuesta un tercio de segundo. La contraseña débil cayó en seis segundos porque
estaba en una lista de filtraciones; la fuerte, en esta CPU, llevaría más que
la edad del universo.

![T8: la contraseña débil cae en el intento 19; la fuerte es inviable](img/pruebas/T8-kdf.png)

**¿Por qué Bitwarden y no otro?** Una frase por alternativa. Vaultwarden: la
misma app, pero el código del servidor, que es el que decide quién entra y
pide el código, no tiene auditorías publicadas. KeePassXC: un archivo, sin
servidor; sirve para comparar la disponibilidad, no para este trabajo.

**Once pruebas.** Pasar rápido: "una prueba por capa, las once hechas; los
detalles están en el informe". Tocar una o dos si preguntan. La del respaldo
(T10) no se cuenta salvo que pregunten; la captura:

![T10: respaldo con hash verificado, ítem borrado a propósito y recuperado al restaurar](img/pruebas/T10-respaldo.png)

## Tercera parte: demo con el celular (6 min)

Mostrar la pantalla del celular al jurado (o levantarlo). Cada paso dice qué
tocar y qué decir.

**1. Sin VPN, nada responde (T1).**
Hacer: abrir la app de WireGuard y confirmar que `arys` está apagado. Abrir
Safari, escribir `https://10.8.0.1` y Enter. Esperar a que Safari diga que no
puede conectarse.
Decir: "La notebook está acá al lado, en la misma Wi-Fi, y no se ve. No hay
ningún puerto que conteste."

**2. Prendo la VPN.**
Hacer: volver a la app de WireGuard, tocar el interruptor de `arys`. Volver a
Safari y recargar (tirar la página hacia abajo). Aparece el login del web
vault.
Decir: "Ahora el celular es un dispositivo autorizado. Safari no avisa nada
del certificado porque instalé mi propia raíz."

**3. Contraseña más código (T6).**
Hacer: escribir el email de la cuenta de prueba y la contraseña maestra.
Cuando pide el código, escribir uno inventado (seis números cualesquiera).
Rechazado. Abrir el autenticador, leer el código de la cuenta de prueba,
escribirlo. Entra.
Decir: "La contraseña era correcta y no alcanzó. El servidor exige el código
del celular: algo que sé, más algo que tengo."
Cuidado: **un solo intento fallido**. Cada rechazo cuenta para fail2ban y el
login correcto suma otro; con cinco en diez minutos el celular queda una hora
afuera.

**4. La app solo pide la maestra.**
Hacer: cerrar Safari. Abrir la app de Bitwarden. Pide solo la contraseña
maestra; escribirla. Aparece la bóveda con los ítems de prueba.
Decir: "Esto no es iniciar sesión, es desbloquear la copia local que ya tiene
el celular. El código se pidió una sola vez, cuando di de alta este
dispositivo."

**5. Autocompletado por sitio.**
Hacer: abrir Safari, ir a `github.com/login`, tocar el campo de usuario. Sobre
el teclado aparece la sugerencia de Bitwarden con la cuenta de prueba de
GitHub; tocarla y se completan usuario y contraseña (no hace falta enviar el
formulario). Después ir a `gitlab.com/users/sign_in`, tocar el campo: no
sugiere esa cuenta.
Decir: "Sugiere la cuenta según el sitio en el que estoy. Una página falsa con
otra dirección no recibe nada: eso también frena el phishing."

**6. Notebook apagada: solo lectura (T11).**
Hacer: ir a la app de WireGuard y **apagar** `arys` (equivale a que la
notebook no esté). Volver a Bitwarden, abrir el ítem de GitHub, tocar el ojo
para ver la contraseña: se ve. Tocar Editar, cambiar una letra de la
contraseña, Guardar. Queda esperando y termina en "se agotó el tiempo de
espera", con Reintentar y Cancelar. Volver a WireGuard, **prender** `arys`,
volver a Bitwarden y tocar Reintentar: se guarda.
Decir: "Con el servidor apagado la bóveda es de solo lectura: ver y
autocompletar andan desde la caché, guardar necesita el servidor. El cambio no
se pierde, queda pendiente hasta reconectar. Es la limitación de usar una
notebook como servidor, y la cuento como tal."

Dejar el túnel **prendido** al terminar, por si piden algo más.

## Cuarta parte: cierre (2 min)

**Lo que no resuelve.** Decirlas antes de que las pregunten: notebook apagada
es solo lectura; sin passkey en el celular porque entra por IP; sin monitoreo
central porque para un equipo no se justifica. Mencionar el hallazgo propio:
un registro interno guardaba la credencial de sesión legible por cualquier
usuario del sistema, y se corrigió.

**Dos ideas para llevarse.** Entrar no es leer: el 2FA cuida la puerta, la
maestra cuida el contenido. Y ninguna capa alcanza sola. Terminar con: "y
queda funcionando como mi gestor real".

**¿Preguntas?** Dejar esa filmina. Las respuestas cortas están en la filmina
anterior; `I` abre el índice para volver a cualquier tema.

## Opcional: bloqueo en vivo (T7), solo al final

Si el jurado quiere ver fail2ban actuar, hacerlo **después** de la demo del
celular, porque bloquea a la propia notebook durante una hora:

```
sudo scripts/pruebas/t7-fuerza-bruta.sh
```

Y tener el desbloqueo a mano:

```
sudo fail2ban-client set bitwarden-caddy unbanip 10.8.0.1
```

## Si algo falla

- El celular no conecta: `sudo wg show`. Sin handshake, revisar la IP de la
  notebook (`ip -4 -br addr show wlan0`) y el `Endpoint` del túnel. Si la red
  del aula no deja pasar UDP, hotspot del Android y repetir.
- Safari avisa del certificado: el túnel está bien pero la raíz no está activa
  en el celular (Ajustes → General → Acerca de → Ajustes de confianza).
- La app del celular se queda "cargando": apagar y prender el túnel.
- Se bloqueó un dispositivo por error: el desbloqueo de arriba, cambiando la
  IP (`10.8.0.2` es el celular).
- Nada anda: seguir con las capturas de este guion. Las once pruebas ya están
  hechas y documentadas; la demo ilustra, no demuestra.
