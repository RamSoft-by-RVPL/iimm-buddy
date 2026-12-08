#!/bin/bash
# Nightly database dump (cron, 21:30 UTC = 03:00 IST). Keeps 14 days.
set -euo pipefail
B="$HOME/crony/backups"; mkdir -p "$B"
f="$B/crony-$(date -u +%F).dump"
docker exec crony-db pg_dump -h 127.0.0.1 -p 5433 -U crony -Fc crony > "$f.part"
mv "$f.part" "$f"
find "$B" -name 'crony-*.dump' -mtime +14 -delete
