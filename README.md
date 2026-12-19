# arys-final-bitwarden

Trabajo final de *Administración de Redes y Seguridad* (ARyS · UNPSJB Trelew):
implementación y hardening de un gestor de contraseñas autoalojado (Bitwarden lite)
con una estrategia de defensa en profundidad.

La bóveda nunca se expone a internet: solo se llega a ella desde dispositivos
enrolados en una VPN WireGuard, a través de un proxy TLS, con contraseña maestra
más segundo factor y con fail2ban bloqueando los intentos fallidos.

| Capa | Herramienta |
|---|---|
| Bóveda cifrada del lado del cliente | Bitwarden lite (Docker) |
| Segundo factor | TOTP |
| Transporte | TLS con Caddy y CA propia |
| Acceso de red | WireGuard + firewall nftables |
| Fuerza bruta | fail2ban sobre el log de acceso de Caddy |

Cada control se validó con una prueba propia (11 en total: VPN, firewall,
captura de tráfico, cadena TLS, zero-knowledge, MFA, fuerza bruta, KDF,
autenticación de dispositivos, respaldo y disponibilidad).

- Arquitectura: [`docs/arquitectura.md`](docs/arquitectura.md)
- Plan de pruebas: [`docs/plan-de-pruebas.md`](docs/plan-de-pruebas.md)
- Resultados y evidencia: [`docs/resultados-pruebas.md`](docs/resultados-pruebas.md)

## Puesta en marcha

```sh
cp .env.example .env            # completar BW_INSTALLATION_ID / KEY
sudo ./setup.sh                 # paquetes, WireGuard, firewall, fail2ban, contenedores
sudo scripts/agregar-peer.sh celular
```

| Ruta | Contenido |
|---|---|
| `docker-compose.yml` | Bitwarden lite + Caddy |
| `caddy/Caddyfile` | Proxy TLS, solo en la IP de WireGuard |
| `firewall/arys.nft` | Reglas nftables del host |
| `fail2ban/` | Filtro y jail para logins fallidos |
| `wireguard/` | Plantillas de servidor y cliente |
| `scripts/` | Alta de peers, respaldo y restauración |
