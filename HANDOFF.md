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
- **Post-exam migration to Vaultwarden is planned (optional):** the owner likes
  Vaultwarden's free premium features for daily use. Keep the infrastructure
  (Caddy, WireGuard, firewall, fail2ban) server-agnostic so only the vault
  container and its fail2ban filter change. See §6.4.
- **The notebook will not be on 24/7.** Daily-use implications in §7 must be
  documented in the report's limitations section.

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

## 6. Alternatives research (feeds report section 4)

### 6.1 Bitwarden lite vs Vaultwarden

| Feature | Bitwarden lite | Vaultwarden |
|---|---|---|
| Vendor | Bitwarden Inc. (official) | Independent community project, "not associated with Bitwarden, Inc." (formerly bitwarden_rs) |
| Clients | Official Bitwarden apps | Same official Bitwarden apps (reimplements the server API in Rust) |
| Vault, zero-knowledge encryption, generator, passkeys | Free | Free |
| 2FA TOTP / FIDO2 WebAuthn / email | Free | Free |
| 2FA YubiKey OTP / Duo | Premium | Free |
| Integrated authenticator (store site TOTP seeds) | Premium | Free |
| Encrypted file attachments | Premium | Free |
| Emergency access | Premium | Free |
| Organization event logs | Teams/Enterprise | Free |
| Admin panel | Limited | Included |
| Security audits | Third-party audits published by Bitwarden | No formal audit mentioned; disclaims liability for data loss |

Bitwarden Premium: USD 19.80/year (Families USD 47.88/year, 6 users); for
self-hosted it is enabled by uploading a purchased license.
<https://bitwarden.com/pricing/> · <https://github.com/dani-garcia/vaultwarden>

Recent Vaultwarden CVEs (good discussion material; Bitwarden has had CVEs too —
the point is audit process, not perfection):

- **CVE-2025-24365** — broken access control: an authenticated user could obtain
  owner rights over another organization on the same instance. Fixed in 1.33.0.
  <https://nvd.nist.gov/vuln/detail/CVE-2025-24365>
- **CVE-2026-27801** — 2FA bypass on protected actions (faulty rate limiting).
  Fixed in 1.35.0. <https://nvd.nist.gov/vuln/detail/CVE-2026-27801>

### 6.2 Security argument for the defense (agreed reasoning)

- Vault confidentiality does **not** depend on the server implementation:
  encryption/decryption happens in the official clients in both cases; a stolen
  database yields ciphertext either way.
- The server **does** enforce authentication, 2FA and authorization, and it serves
  the web vault code. Server bugs (like the CVEs above) bypass those controls
  regardless of our configuration → "open source" ≠ "audited".
- In this deployment the exposure is low because only enrolled WireGuard peers can
  reach the server and there is a single user. The choice is defensible **because
  of defense in depth**, not because the software origin is irrelevant.
  Patching is mandatory either way.

### 6.3 KeePassXC

File-based (local encrypted KDBX database, synced e.g. with Syncthing), no server.
Supports offline editing — the one thing a self-hosted server cannot offer when it
is switched off (§7). Not suitable for the project's goal (securing a server), but
the right comparison point for the availability trade-off.

### 6.4 Migration path (Bitwarden lite → Vaultwarden)

Verified in <https://bitwarden.com/help/export-your-data/>:

1. Export as **`.json` (Encrypted, Password-protected)** or `.zip` (includes
   attachments). **Never "Account-restricted"**: it only imports into the same
   account. Avoid leaving plaintext `.json`/`.csv` exports around.
2. Swap the vault container; create the account; import.
3. Re-enable 2FA (account settings are not exported).
4. Clients keep the same server URL.

Not exported: trash, Sends, organization data (separate export). Passkeys are
included (those created before 2024.3.1 should not be used as long-term backups).

## 7. Daily-use constraints (server not always on)

Verified in <https://bitwarden.com/help/using-bitwarden-offline/>:

| With the notebook off | Works? |
|---|---|
| View passwords | Yes — clients cache the encrypted vault |
| Autofill | Yes |
| Save new / edit items | **No** — offline vault is read-only |
| Log in on a new device | No |
| Indefinite offline use | No — offline sessions expire after 30 days (browser/desktop), 90 days (mobile) |

Community reports of apps logging out when the server is unreachable — test it.
Mitigations: keep the notebook on while at home (low consumption; battery acts as
UPS), WireGuard always-on on the phone, **regular backups** (losing the notebook
without a backup loses the vault). Future idea: use `bw` CLI to inject secrets into
the owner's dev projects instead of plaintext `.env` files.

## 8. Open items to validate in the lab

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

## 9. Draft test plan (validation of controls)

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
| T11 | Availability | Stop the server; use mobile/browser clients | Vault readable and autofill works; saving/editing fails (documents §7) |

Capture evidence (screenshots, command output) for every test → section 7 of the
report.

## 10. Suggested week plan

| Day | Work |
|---|---|
| 1 | Architecture diagram + repo skeleton (`docker-compose.yml`, `Caddyfile`, `.env.example`, `setup.sh`) |
| 2 | Bitwarden lite + Caddy/TLS up; create fictional accounts; enable TOTP + passkey |
| 3 | WireGuard + firewall; fail2ban (resolve open items in §8) |
| 4 | Run tests T1–T11, collect evidence |
| 5 | Report: theory sections (crypto, KDF, auth, TLS, WireGuard) + alternatives |
| 6 | Report: design, implementation, results, limitations, conclusions; send to professors |
| 7 | Demo rehearsal (with hotspot), defense Q&A prep |

## 11. Repository conventions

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

## 12. Next step

Design the architecture and finalize the test plan, then create the repo
skeleton (Day 1).
