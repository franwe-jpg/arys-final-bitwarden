# Ensayo en el aula del examen

Lista para el día que vaya al aula antes del examen. La idea es dejar todo
probado en esa red, para que el día del examen solo haya que prender y
confirmar.

## Antes de salir de casa

- Notebook y iPhone cargados, y el cargador de la notebook en la mochila.
- Bitwarden del iPhone sincronizado (abrirlo en casa con el túnel activo), así
  la demo sin conexión muestra datos actuales.
- La app de WireGuard instalada en el Android, por si hay que usar su hotspot
  (el Android solo da la red: no necesita un peer).

## En el aula

**1. Conectar la notebook al Wi-Fi.** Si la red tiene una página de login
(portal cautivo), completarla en el navegador. Anotar el nombre de la red
(SSID) y la IP de la notebook:

```
ip -4 -br addr show wlan0
```

**2. Confirmar que todo arrancó.** Tienen que decir `active`:

```
systemctl is-active wg-quick@wg0 arys-firewall fail2ban docker
```

**3. Conectar el iPhone a la misma red** y, en la app de WireGuard, editar el
túnel `arys`: cambiar el `Endpoint` por `<IP de la notebook>:51820`. En
"Activación a pedido" agregar el SSID del aula (o prender el túnel a mano).

**4. Ver si hay handshake:**

```
sudo wg show
```

Tiene que aparecer `latest handshake` de hace unos segundos.

**5. Si no hay handshake**, ver si los paquetes del iPhone llegan a la notebook:

```
sudo tcpdump -ni wlan0 udp port 51820
```

- No aparece nada: la red aísla a los clientes entre sí o bloquea UDP. Pasar
  al plan B.
- Aparecen paquetes pero no hay handshake: revisar que el `Endpoint` y las
  claves del túnel sean las correctas.

**6. Probar la bóveda desde el iPhone:** Safari a `https://10.8.0.1` (sin
advertencia) y, en Bitwarden, deslizar la lista hacia abajo para sincronizar.

**7. Probar la notebook:** `https://boveda.arys.internal` en el navegador.

**8. Plan B, hotspot del Android:** conectar la notebook y el iPhone a ese
hotspot, repetir los pasos 1, 3, 4 y 6, y anotar también ese SSID. Probarlo
aunque el Wi-Fi del aula ande, para saber que el respaldo funciona.

**9. Mirar el lugar:** dónde hay enchufes, si hay proyector y con qué cable
se conecta la notebook (HDMI u otro), y cómo se ve la pantalla del iPhone para
mostrarla.

## Qué anotar

| Dato | Wi-Fi del aula | Hotspot Android |
|---|---|---|
| SSID | `universidad` | |
| IP de la notebook | `10.0.4.127` (2026-12-17) | |
| ¿Hubo handshake? | Sí | |
| ¿Abrió la bóveda en el iPhone? | Sí (guardar un ítem con el túnel apagado dio *tiempo de espera agotado*; con el túnel prendido, guardó) | |

## El día del examen

- Conectar a la misma red y **volver a mirar la IP**: si es la misma del
  ensayo, el túnel conecta solo. Si cambió, editar el `Endpoint`.
- `sudo wg show` para confirmar el handshake antes de empezar.
- Tener a mano el desbloqueo de fail2ban, por si la prueba de fuerza bruta deja
  bloqueado un dispositivo que se necesita después:

```
sudo fail2ban-client set bitwarden-caddy unbanip 10.8.0.X
```
