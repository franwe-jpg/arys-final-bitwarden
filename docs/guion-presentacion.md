# Guion de la presentación

Qué decir y qué mostrar, filmina por filmina (`filminas.html`, `N` abre las
notas). La demo se hace casi toda desde el celular y con las capturas de
`img/pruebas/`; en la terminal hay un solo comando obligatorio y uno opcional
al final. Duración pensada: 20 minutos de exposición y el resto para preguntas.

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

- Las filminas en el navegador. Para ensayar, este guion y las filminas pueden
  ir a media pantalla cada uno: las filminas se adaptan a una ventana angosta
  (una columna, con desplazamiento). En el examen, pantalla completa (`F`).
- Una terminal con el comando de la base ya escrito, sin ejecutar (está más
  abajo).
- La carpeta `docs/img/pruebas/` en el visor de imágenes, para pasar de una
  captura a otra con la flecha.

En el celular: túnel `arys` **apagado**, Safari sin pestañas, la app de
Bitwarden cerrada. Nunca en pantalla: la cuenta real, `.env`, `wireguard/`,
`backups/`.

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
muestra con la captura, no se repite.

**Firewall (T2).** "La notebook descarta todo lo que llega, salvo la VPN. Ni
siquiera contesta cerrado." Mostrar `T2-firewall-nmap.png`: desde otra notebook
en la misma red, los cien puertos más comunes dan *filtered*. Es el *default
deny* de la unidad 5.

**VPN WireGuard (T9).** "Solo entran los dispositivos cuya clave registré. Un
dispositivo con otra clave no recibe ni un error." Mostrar
`T9-autenticacion-dispositivos.png`: la misma interfaz, el mismo destino, y el
handshake aparece solo cuando la clave está registrada. Es autenticación
criptográfica, sin usuario ni contraseña.

**Tráfico cifrado (T3 y T4).** "Quien esté en la misma Wi-Fi ve solo paquetes
WireGuard opacos. Adentro del túnel va TLS 1.3: dos capas de cifrado." Mostrar
`T3-captura-trafico.png`. Si hay tiempo, `T4-cadena-tls.png`: el certificado
valida solo contra mi raíz; sin la raíz, falla.

**Contraseña más código (T6).** "La contraseña sola no abre nada: el servidor
pide el código del celular." Decir que se ve en vivo en un minuto.

**Cinco errores, una hora bloqueado (T7).** "fail2ban lee el registro del
proxy; al quinto error en diez minutos bloquea la IP en el firewall." Mostrar
`T7-fuerza-bruta.png`: el bloqueo, y el pedido que no recibe respuesta mientras
dura.

**El servidor guarda ruido (T5 y T8).** Acá va el único comando en vivo. En la
terminal ya preparada:

```
sqlite3 data/bitwarden/vault.db "select substr(Data,1,90) from Cipher limit 2"
```

"Esto es lo que hay en la base. Ni la contraseña, ni el usuario, ni la
dirección del sitio son legibles. Se descifra en mi dispositivo, nunca en el
servidor." Después, `T8-kdf.png`: si roban la base, lo único que la abre es la
maestra, y cada intento cuesta un tercio de segundo. La contraseña débil cayó
en seis segundos porque estaba en una lista de filtraciones; la fuerte, en
esta CPU, llevaría más que la edad del universo.

**¿Por qué Bitwarden y no otro?** Una frase por alternativa. Vaultwarden: la
misma app, pero el código del servidor, que es el que decide quién entra y
pide el código, no tiene auditorías publicadas. KeePassXC: un archivo, sin
servidor; sirve para comparar la disponibilidad, no para este trabajo.

**Once pruebas.** Pasar rápido: "una prueba por capa, las once hechas; los
detalles están en el informe". Tocar una o dos si preguntan.

## Tercera parte: demo con el celular (6 min)

Mostrar la pantalla del celular al jurado (o levantarlo). Orden:

**1. Sin VPN, nada responde (T1).** Con el túnel apagado, abrir Safari en
`https://10.8.0.1`. No carga. "La notebook está acá al lado, en la misma Wi-Fi,
y no se ve."

**2. Prendo la VPN.** Activar `arys` en la app de WireGuard. Volver a Safari y
recargar: aparece el login del web vault, sin advertencia de certificado.
"Safari lo acepta porque instalé mi propia raíz."

**3. Contraseña más código (T6).** Entrar con la cuenta de prueba: contraseña
correcta y un código TOTP inventado. Denegado. Repetir con el código real del
autenticador: entra. **Un solo intento fallido**, no más: cada rechazo cuenta
para fail2ban y el login correcto suma otro.

**4. La app solo pide la maestra.** Abrir la app de Bitwarden: pide solo la
contraseña maestra, sin código. "Esto no es iniciar sesión, es desbloquear la
copia local. El código se pidió una vez, cuando di de alta el celular."

**5. Autocompletado.** Si hay tiempo, abrir `github.com/login` en Safari y
mostrar que iOS sugiere la cuenta de prueba ahí y no en otro sitio.

**6. Servidor apagado, solo lectura (T11).** No hace falta apagar nada en la
notebook: apagar el túnel en el celular equivale a que el servidor no esté.
En la app, ver una contraseña (anda, viene de la caché), editarla y guardar:
queda esperando y termina en "se agotó el tiempo de espera". Prender el túnel
y tocar Reintentar: se guarda. "La bóveda sin servidor es de solo lectura, y
el cambio no se pierde." Esto mismo pasó sin querer en el ensayo del aula.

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
- Nada anda: seguir con las capturas. Las once pruebas ya están hechas y
  documentadas; la demo ilustra, no demuestra.
