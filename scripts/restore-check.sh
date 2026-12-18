#!/usr/bin/env bash
# Restore test: downloads the newest backup, decrypts it, restores it into an EMPTY throwaway database and checks
# that every table in the dump exists afterwards. Also fails if the newest backup is more than 2 days old.
# The log says only "ok" or "failed": this repository is public.
#
# Env:
#   RESTORE_URL        libpq URI of an EMPTY throwaway database (never production).
#   BACKUP_PASSPHRASE  gpg passphrase.
#   BACKUP_REMOTE      rclone source (default backup:tatagiba)
#   BACKUP_FILE        optional file name to test instead of the newest one (no age check)
set -euo pipefail

: "${RESTORE_URL:?RESTORE_URL is required}"
: "${BACKUP_PASSPHRASE:?BACKUP_PASSPHRASE is required}"
REMOTE="${BACKUP_REMOTE:-backup:tatagiba}"
fail() { echo "restore check FAILED: $1" >&2; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

LIST="$(rclone lsf --files-only "$REMOTE/daily" | grep -E '^tatagiba-[0-9]{4}-[0-9]{2}-[0-9]{2}\.dump\.gpg$' | sort)"
if [ -n "${BACKUP_FILE:-}" ]; then
  grep -qxF "$BACKUP_FILE" <<<"$LIST" || fail "$BACKUP_FILE not found"
  LATEST="$BACKUP_FILE"
else
  LATEST="$(tail -n 1 <<<"$LIST")"
  [ -n "$LATEST" ] || fail "no backup found"
  DAY="${LATEST#tatagiba-}"; DAY="${DAY%.dump.gpg}"
  AGE_DAYS=$(( ( $(date -u +%s) - $(date -u -d "$DAY" +%s) ) / 86400 ))
  [ "$AGE_DAYS" -le 2 ] || fail "newest backup is $LATEST ($AGE_DAYS days old)"
fi

rclone copyto "$REMOTE/daily/$LATEST" "$WORK/backup.gpg"
gpg --batch --quiet --pinentry-mode loopback --decrypt \
    --passphrase-fd 3 --output "$WORK/db.dump" "$WORK/backup.gpg" 3<<<"$BACKUP_PASSPHRASE" 2>/dev/null \
  || fail "could not decrypt $LATEST (wrong BACKUP_PASSPHRASE?)"

EXPECTED="$(pg_restore --list "$WORK/db.dump" | grep -c ' TABLE app ' || true)"
pg_restore --no-owner --no-privileges --exit-on-error --dbname="$RESTORE_URL" "$WORK/db.dump" 2>/dev/null \
  || fail "pg_restore of $LATEST stopped with an error"
RESTORED="$(psql "$RESTORE_URL" -Atc "SELECT count(*) FROM pg_tables WHERE schemaname = 'app'")"

if [ "$EXPECTED" -eq 0 ] || [ "$RESTORED" != "$EXPECTED" ]; then
  fail "$LATEST: restored tables do not match the dump"
fi
echo "restore ok: $LATEST"
