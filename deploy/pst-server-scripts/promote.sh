#!/usr/bin/env bash
# promote.sh — run on pst-server as root (via `sudo bash promote.sh ...`),
# never directly. deploy.sh copies this file over and invokes it through
# `ssh -t` so sudo can prompt for a password interactively.
#
# Usage: promote.sh <staging_dir> <release_name> ["message"]
#
# Copies a staged PST build (already rsynced to the server by deploy.sh,
# no sudo needed for that part) into /var/www/pst_releases/<release_name>
# — deliberately OUTSIDE Apache's DocumentRoot (/var/www/html) — then
# atomically re-points the /var/www/html/pst symlink at it. Never touches
# /var/www/html/index.html, /var/www/html/img, or /var/www/html/ots.
set -euo pipefail

STAGING_DIR="${1:?Usage: promote.sh <staging_dir> <release_name> [\"message\"]}"
RELEASE_NAME="${2:?Usage: promote.sh <staging_dir> <release_name> [\"message\"]}"
MESSAGE="${3:-}"

RELEASES_DIR="/var/www/pst_releases"
LIVE_LINK="/var/www/html/pst"
LOG_FILE="$RELEASES_DIR/deploy.log"
RELEASE_DIR="$RELEASES_DIR/$RELEASE_NAME"

if [[ ! -d "$STAGING_DIR" ]]; then
  echo "ERROR: staging directory '$STAGING_DIR' not found." >&2
  exit 1
fi

mkdir -p "$RELEASES_DIR"

if [[ -e "$RELEASE_DIR" ]]; then
  echo "ERROR: release '$RELEASE_NAME' already exists at $RELEASE_DIR." >&2
  exit 1
fi

echo "==> Copying staged build into $RELEASE_DIR"
cp -a "$STAGING_DIR" "$RELEASE_DIR"
chown -R www-data:www-data "$RELEASE_DIR"

echo "==> Atomically pointing $LIVE_LINK at $RELEASE_DIR"
TMP_LINK="$LIVE_LINK.tmp-$$"
ln -s "$RELEASE_DIR" "$TMP_LINK"
mv -T "$TMP_LINK" "$LIVE_LINK"

echo "$(date -Iseconds)  DEPLOY  $RELEASE_NAME  $MESSAGE" >> "$LOG_FILE"

rm -rf "$STAGING_DIR"

echo "Promoted release '$RELEASE_NAME' -> $LIVE_LINK"
