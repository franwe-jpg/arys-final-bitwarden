# HANDOFF — ARyS final project

Context transfer from the planning session (2026-12-08). Read this fully before
doing any work. All work continues on the **notebook** that will act as the
server; the planning machine is no longer used.

## 1. Project status

- **Topic approved** by prof. Bruno Zappellini.
- **Exam date:** ~2026-12-15 (one week from planning).
- **Report deadline:** must be sent *before* the exam so the three professors can
  review it and request corrections. Exact date still unknown → ask the professor.
- **Owner:** Franco Soler (GitHub `franwe-jpg`).

## 2. Approved scope

> Implementation and hardening of a self-hosted password manager, applying a
> defense-in-depth strategy.

| Layer | Tool | Purpose |
|---|---|---|
| Vault | **Bitwarden lite** (official, single container) | Client-side encrypted vault; server stores ciphertext only (zero-knowledge) |
| Authentication | Bitwarden 2FA: **TOTP** + **FIDO2/WebAuthn (passkeys)** | Second factor for vault login |
| Transport | **TLS** via reverse proxy (Caddy) | Encrypted, authenticated channel; web vault requires HTTPS (WebCrypto needs a secure context) |
| Network access | **WireGuard** VPN | Service never exposed to the internet; only enrolled devices reach it |
| Brute-force defense | **fail2ban** | Detect failed logins in logs, ban IPs in the firewall |
| Logging | journald/syslog, proxy access log, fail2ban log | Audit of authentication and access attempts |

Extensions explicitly **out of scope**: SSO (Authelia/Keycloak).

## 3. Professor's requirements (from his reply)

The work must **not** be an installation tutorial. It must research and explain
how each mechanism works, and validate it in the lab.

Topics the report must explain:

1. How the vault is encrypted/decrypted, which algorithms are used, how keys are
   generated and protected.
2. How the master password is used and the difference between **authenticating
   the user** and **decrypting the data**.
3. How KDFs work: **PBKDF2** and **Argon2id**.
4. How **TOTP, FIDO2, WebAuthn and passkeys** work and how they differ.
5. How **TLS**, digital certificates and chains of trust work.
6. How **WireGuard** works, its cryptographic mechanisms, and how devices
   authenticate.
7. How server access is restricted and how failed authentication attempts are
   detected and blocked.
8. Alternatives (**Vaultwarden**, **KeePassXC**, others) and justification of the
   chosen solution.

Lab: prepare **tests that prove the effectiveness** of each control, not just
show tools running. Use **fictional accounts and passwords** only.

Required report structure:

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

Exam day: present, defend, live demo, and answer questions on related course
concepts.

## 4. Decisions already made (do not re-litigate)

- **Bitwarden lite over Vaultwarden:** official and supported (exited beta Dec 2025,
  formerly "Bitwarden Unified"), ~200 MB RAM, single container, SQLite/PostgreSQL/
  MariaDB. Vaultwarden is unofficial (not audited by Bitwarden) → discussed as an
  alternative in the report.
- **Host:** the owner's notebook (i3, 8 GB RAM) running **Kali Linux**. This is the
  owner's choice. Do not suggest changing the OS and do not mention it as a
  limitation in deliverables.
- **No VM:** build directly on the notebook (it is carried to the exam and stays as
  the real server afterwards). Docker gives isolation.
- **No port forwarding to the internet.** Access only through WireGuard.
- **Framing:** tests are presented as *validation of controls* on our own lab, not
  as "attacks". The owner does not want an attacker narrative.
- **Real-life use after the exam:** owner will use it as their real password
  manager via browser extension, mobile app, desktop app and web vault. Demo uses
  fictional accounts; never show the real account on screen.

## 5. Verified facts (with sources)

- Standard self-hosted Bitwarden: min 2 GB RAM / 12 GB disk, multi-container,
  MSSQL only, x64 only. Lite: ≥200 MB RAM, ≥1 GB disk, single image, ARM support,
  intended for personal/home-lab use.
  <https://bitwarden.com/help/install-on-premise-linux/> ·
  <https://bitwarden.com/help/install-and-deploy-lite/>
- Both need a free **installation ID + key** from <https://bitwarden.com/host/>.
- In lite, events logging, SSO and SCIM are disabled by default (env vars); they
  are Teams/Enterprise features anyway.
- 2FA **free for all**: authenticator app (TOTP), FIDO2 WebAuthn, email. Premium:
  YubiKey OTP, Duo. <https://bitwarden.com/help/setup-two-step-login/>
- Bitwarden **event logs** (in-vault activity audit) are Teams/Enterprise only.
  <https://bitwarden.com/help/event-logs/> → Our audit relies on infrastructure
  logs instead (identity log, proxy access log, fail2ban, journald).
- Identity log line for failures: `[WRN] Failed login attempt, 2FA invalid.`
  (standard deployment path `bwdata/logs/identity/Identity/*.txt`).

## 6. Open items to validate in the lab

- [ ] **Log path in Bitwarden lite** (not documented; standard path above does
      not apply). Mount logs to the host so fail2ban can read them.
- [ ] **Does the identity log include the client IP?** Community reports say some
      versions omit it. If so, fail2ban must read the **Caddy access log**
      instead (HTTP 400 on `POST /identity/connect/token`). Reference:
      <https://github.com/movcmpret/bitwarden-fail2ban>
- [ ] Client IP seen behind Caddy + WireGuard (must be the real peer IP, not the
      proxy's), and that fail2ban bans on the right chain for Docker traffic
      (`DOCKER-USER`) rather than `INPUT`.
- [ ] TLS certificate strategy for a VPN-only hostname (internal CA via Caddy
      `tls internal` and installing the root on clients, or another approach).
      Document the trust-chain implications.
- [ ] University Wi-Fi may isolate clients or block UDP → **phone hotspot as
      backup network** for the demo. Test before exam day.

## 7. Draft test plan (validation of controls)

| # | Control | Test | Expected result |
|---|---|---|---|
| T1 | VPN | Reach the service without and with WireGuard up | No response without VPN; works with VPN |
| T2 | Firewall | Port scan of the notebook from the LAN | Only WireGuard UDP port open |
| T3 | TLS | Capture traffic (Wireshark/tcpdump) during login | Only TLS/WireGuard ciphertext visible |
| T4 | TLS | Inspect certificate and chain | Valid chain to the configured root |
| T5 | Zero-knowledge | Inspect the server database | Vault items stored as ciphertext only |
| T6 | MFA | Login with correct password but no/incorrect 2FA | Access denied; logged |
| T7 | Brute force | Repeated failed logins from a test client | IP banned by fail2ban; ban recorded in logs |
| T8 | KDF | Offline guessing on a test vault: weak vs strong master password | Weak recovered quickly; strong infeasible (links to TP7 Part B) |
| T9 | Device auth | WireGuard peer with unknown key tries to connect | Handshake rejected |
| T10 | Backup | Backup and restore of the vault | Data recovered intact |

Capture evidence (screenshots, command output) for every test → section 7 of the
report.

## 8. Suggested week plan

| Day | Work |
|---|---|
| 1 | Architecture diagram + repo skeleton (`docker-compose.yml`, `Caddyfile`, `.env.example`, `setup.sh`) |
| 2 | Bitwarden lite + Caddy/TLS up; create fictional accounts; enable TOTP + passkey |
| 3 | WireGuard + firewall; fail2ban (resolve open items in §6) |
| 4 | Run tests T1–T10, collect evidence |
| 5 | Report: theory sections (crypto, KDF, auth, TLS, WireGuard) + alternatives |
| 6 | Report: design, implementation, results, limitations, conclusions; send to professors |
| 7 | Demo rehearsal (with hotspot), defense Q&A prep |

## 9. Repository conventions

- **Secrets never committed:** `.env`, installation key, WireGuard private keys,
  TLS keys, database, backups. Commit `*.example` templates only (see
  `.gitignore`). Keys are generated on the notebook.
- Host-level setup (Docker, WireGuard, fail2ban, firewall) is scripted in
  `setup.sh` (needs `sudo`).
- Code, configs, comments and commit messages in **English**; conventional
  commits; **no AI attribution lines**.
- The **report and the demo are in Spanish** (neutral, professional).
- Course material for reference lives in the owner's other repo
  `franwe-jpg/laboratorios-RyA` (`docs/u05`–`u08`): firewall/IDS/IPS (U5),
  cryptography incl. TLS and WireGuard (U6), authentication incl. Argon2, TOTP,
  passkeys (U7), monitoring/syslog (U8).

## 10. Next step

Design the architecture and finalize the test plan, then create the repo
skeleton (Day 1).
