#!/bin/bash
# Run by cron every minute on rvpl-srv. Keeps ~/crony/repo on origin/main
# (like Cloudflare Pages did): copies in the newest app release, installs
# packages when the lock files change, restarts the app when server code changes.
set -euo pipefail
H="$HOME/crony"; R="$H/repo"; DC="$H/dc"
exec 9>"$H/.sync.lock"; flock -n 9 || exit 0
cd "$R"
log() { echo "$(date -u '+%F %T') $*" >> "$H/sync.log"; }

git fetch -q origin main
old=$(git rev-parse HEAD); new=$(git rev-parse origin/main)
[ "$old" = "$new" ] && [ -f server/public/version.json ] && exit 0

changed=$(git diff --name-only "$old" "$new" -- server/ || true)
git reset -q --hard origin/main          # also puts back index.html, which fetch-release edits
log "at $(git log -1 --format='%h %s' | cut -c1-80)"

if [ ! -d server/node_modules ] || echo "$changed" | grep -q '^server/package-lock.json$'; then
  "$DC" run --rm --no-deps -T app sh -c 'npm ci --omit=dev --no-audit --no-fund' >> "$H/sync.log" 2>&1
  log "npm ci (server)"
fi
if [ ! -d server/host/node_modules ] || echo "$changed" | grep -q '^server/host/package'; then
  "$DC" run --rm --no-deps -T app sh -c 'cd host && npm install --omit=dev --no-audit --no-fund' >> "$H/sync.log" 2>&1
  log "npm install (host)"
fi

if "$DC" run --rm --no-deps -T app node lib/fetch-release.js >> "$H/sync.log" 2>&1; then
  log "release copied"
else
  log "fetch-release FAILED (old APK kept)"
fi

if echo "$changed" | grep -q '^server/host/compose.yaml$'; then
  "$DC" up -d >> "$H/sync.log" 2>&1; log "compose up"
elif echo "$changed" | grep -E -q '^server/(api|lib|host)/'; then
  docker restart crony > /dev/null; log "app restarted"
fi
