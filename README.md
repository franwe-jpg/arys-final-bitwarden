# arys-final-bitwarden

Trabajo final de *Administración de Redes y Seguridad* (ARyS · UNPSJB Trelew):
implementación y hardening de un gestor de contraseñas autoalojado (Bitwarden lite)
con una estrategia de defensa en profundidad.

- Contexto y decisiones: [`HANDOFF.md`](HANDOFF.md)
- Arquitectura: [`docs/arquitectura.md`](docs/arquitectura.md)
- Plan de pruebas: [`docs/plan-de-pruebas.md`](docs/plan-de-pruebas.md)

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
