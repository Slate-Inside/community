# Putting Slate Community (Matrix) online

Complete production deployment and Discord cutover guide for Slate Community on Matrix.

## Architecture

- **Homeserver (`prod-01`):** `tuwunel.service` on `192.168.8.201:8008` (`server_name = "slateinside.com"`, federation disabled, EdDSA JWT login enabled, local presence enabled, 32 MiB media limit). See `deploy/tuwunel.toml.example`.
- **Auth & SSO bridge (`prod-01`):** `slate-community.service` on `192.168.8.201:8790` — exchanges Slate Account tickets (`rc1.*`, including desktop D-Bus silent login and browser `prompt=none` silent SSO), issues short-lived Matrix JWTs (`POST /api/matrix/token`), passes short-lived Slate Account avatar tokens (`av1.*`) for automatic Matrix avatar sync, and exposes `GET /api/stats`.
- **Account server (`data-01`):** `slate-account-server` — issues `POST /v1/community/ticket` (desktop auto-connect), `GET /account/community/ticket?prompt=none` (browser silent SSO), and `GET /v1/community/avatar` (CORS-scoped Slate Account profile picture handoff).
- **Web client (`infra-01`):** Branded Cinny v4.12.8 built with `deploy/build-cinny.sh` and served at `/srv/slate-matrix/cinny/` via `deploy/nginx-matrix.conf` (E2EE via `matrix-sdk-crypto-wasm`, image uploads, encrypted DMs, Discord-style status/presence picker, Slate Night theme, clean sign-out handoff).
- **Bots (`prod-01`):**
  - `slate-matrix-assistant.service` (`@slate-assistant:slateinside.com`): AI support assistant in `#help`, threads, `@mentions`, replies, and DMs (Claude primary + Ollama fallback, `support_facts.md` + `support_kb.json`).
  - `slate-matrix-staff.service` (`@slate-staff:slateinside.com`): private support tickets (`!ticket`, `!claim`, `!priority`, `!close` with Markdown transcripts in `#ticket-logs`, `!reopen`, `!tickets`), full moderation (`!warn`, `!mute`, `!kick`, `!ban`, `!purge`, `!lock`/`!unlock`, `!announce`, `!whois`, `!sync-roles`), timed auto-unmute/unban, and `#server-logs` / `#bot-actions` audit logging.
  - `slate-matrix-sync.timer`: reconciles Slate Account roles, badges, mutes, bans, and private beta/team room memberships every 5 minutes.

## Deployment steps

1. **Account server (`data-01`):** Build and deploy `slate-account-server` with `/v1/community/ticket`, `prompt=none`, and `/v1/community/avatar`.
2. **Community bridge (`prod-01`):**
   - `cargo build --release --locked` and install to `/opt/slate/community/slate-community`.
   - Copy `tools/` and `bots/` to `/opt/slate/community/`.
   - Ensure `/etc/slate-community/server.env` has `SLATE_COMMUNITY_MATRIX_SEED` (matching Tuwunel's EdDSA public key).
   - Restart `slate-community.service` (runs migrations `0003_matrix.sql` and `0004_avatar.sql` automatically).
3. **Tuwunel (`prod-01`):**
   - Update `/etc/tuwunel/tuwunel.toml` from `deploy/tuwunel.toml.example` (ensure `max_request_size = "32 MiB"`, `[global.presence]` `allow_local = true`, and `well_known.client = "https://community.slateinside.com"`).
   - Reload/restart `tuwunel.service`.
4. **Provision spaces, rooms, bots, and seed messages (`prod-01`):**
   - Log in the provisioning admin, `@slate-staff:slateinside.com`, and `@slate-assistant:slateinside.com` via JWT.
   - Run:
     ```sh
     SLATE_MATRIX_ADMIN_TOKEN=... python3 /opt/slate/community/tools/matrix-rooms.py provision \
       --homeserver http://127.0.0.1:8008 --domain slateinside.com \
       --staff-bot @slate-staff:slateinside.com --assistant-bot @slate-assistant:slateinside.com
     SLATE_MATRIX_ADMIN_TOKEN=... python3 /opt/slate/community/tools/matrix-rooms.py seed \
       --homeserver http://127.0.0.1:8008 --domain slateinside.com \
       --roadmap-json /opt/slate/site/tools/roadmap.json
     ```
5. **Cinny & Nginx (`infra-01`):**
   - Build Cinny on `claude` (`sh deploy/build-cinny.sh /tmp/cinny-dist`) and deploy `/tmp/cinny-dist` to `/srv/slate-matrix/cinny/` on `infra-01`.
   - Include `deploy/nginx-matrix.conf` in `/etc/nginx/sites-enabled/slate-community` and `deploy/nginx-matrix-discovery.conf` in `/etc/nginx/sites-enabled/slateos`.
   - `nginx -t && systemctl reload nginx`.
6. **Bots & Sync timer (`prod-01`):**
   - Install `deploy/slate-matrix-assistant.service`, `deploy/slate-matrix-staff.service`, `deploy/slate-matrix-sync.service`, and `deploy/slate-matrix-sync.timer` to `/etc/systemd/system/`.
   - Enable and start them (`systemctl enable --now slate-matrix-assistant slate-matrix-staff slate-matrix-sync.timer`).
7. **Desktop package (`slate-community`):**
   - Build and publish `slate-community` package with `slate-community-window` + updated `app/slate-community.qml` (tray, notifications, Qt6 load handling, and `org.slate.account` silent auto-connect).
8. **Replace Discord:**
   - Merge the `website` cutover branch (`feat/replace-discord-with-matrix`) so `slateinside.com` points Community links, live member counters, and AI support referrals to `https://community.slateinside.com`.
   - Post the migration announcement in Discord `#announcements`, lock Discord channels read-only, and disable `slate-discord-ai.service` once everyone has moved.
