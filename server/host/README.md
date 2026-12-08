# Crony on our own server (rvpl-srv)

Since 8 Dec 2026 Crony's site and API run on rvpl-srv, with the database in
Postgres next to it. Cloudflare Pages (buddy.iimmumbai.in, iimm-buddy.pages.dev)
only passes requests on (`functions/_middleware.js`).

On the server, everything is in `~/crony`:

| What | Where |
|---|---|
| Code | `repo/` (clone of this repo; `sync.sh` keeps it on origin/main) |
| Settings | `.env` (PG_PASSWORD, ADMIN_KEY, FCM_SERVICE_ACCOUNT, CRONY_HOME), never in git |
| Tunnel | `cloudflared/` (tunnel `crony`, crony.ramyaventures.in -> 127.0.0.1:8790) |
| Database | Docker volume `crony-pg`, Postgres 18 on 127.0.0.1:5433 |
| Backups | `backups/crony-YYYY-MM-DD.dump`, nightly, 14 kept |
| Logs | `sync.log`; `docker logs crony` |

- `~/crony/dc ps|logs|up -d|restart app` runs docker compose with the right settings.
- Cron: `sync.sh` every minute (pull main, copy the newest release, restart the
  app when api/, lib/ or host/ changed), `backup.sh` at 21:30 UTC.
- A release still works as before: the workflow's bot commit reaches the
  server within a minute and `fetch-release.js` copies the APK in.
- Restore a backup: `docker exec -i crony-db pg_restore -h 127.0.0.1 -p 5433 -U crony -d crony --clean --no-owner < backups/<file>.dump`
- Quick check: `curl -s http://127.0.0.1:8790/healthz` on the server.
