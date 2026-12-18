#!/usr/bin/env bash
# Daily encrypted backup of schema app: pg_dump -> gpg (AES256) -> rclone. Keeps the 7 newest copies.
# The log says only "ok" or "failed": this repository is public.
#
# Env:
#   DATABASE_URL       libpq URI (Supabase Session Pooler, read-only role). Never printed.
#   BACKUP_PASSPHRASE  gpg passphrase. Never printed, never passed as an argument.
#   BACKUP_REMOTE      rclone destination (default backup:tatagiba)
set -euo pipefail
trap 'echo "backup FAILED" >&2' ERR

: "${DATABASE_URL:?DATABASE_URL is required}"
: "${BACKUP_PASSPHRASE:?BACKUP_PASSPHRASE is required}"
REMOTE="${BACKUP_REMOTE:-backup:tatagiba}"
DAY="$(date -u +%F)"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
NAME="tatagiba-$DAY.dump.gpg"

pg_dump --format=custom --schema=app --no-owner --no-privileges --dbname="$DATABASE_URL" --file="$WORK/db.dump"
gpg --batch --yes --quiet --pinentry-mode loopback --symmetric --cipher-algo AES256 \
    --passphrase-fd 3 --output "$WORK/$NAME" "$WORK/db.dump" 3<<<"$BACKUP_PASSPHRASE"
rm -f "$WORK/db.dump"

rclone copyto "$WORK/$NAME" "$REMOTE/daily/$NAME"

# Retention by count: the 7 newest names (they sort by date) stay. Only tatagiba-YYYY-MM-DD.dump.gpg is touched.
KEEP=7
rclone lsf --files-only "$REMOTE/daily" | grep -E '^tatagiba-[0-9]{4}-[0-9]{2}-[0-9]{2}\.dump\.gpg$' | sort \
  | head -n -"$KEEP" | while read -r old; do rclone deletefile "$REMOTE/daily/$old"; done

echo "backup ok: $NAME"
