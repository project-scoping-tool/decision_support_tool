#!/usr/bin/env bash
# rollback.sh — run on pst-server as root (via `sudo bash rollback.sh ...`),
# never directly. deploy.sh copies this file over and invokes it through
# `ssh -t` so sudo can prompt for a password interactively.
#
# Usage: rollback.sh <release_name>
#
# Atomically re-points the /var/www/html/pst symlink at an existing
# release directory under /var/www/pst_releases (outside the DocumentRoot)
# — including the original pre-migration release, e.g. 000-original-live.
# Does not delete, rebuild, or retransfer anything.
set -euo pipefail

RELEASE_NAME="${1:?Usage: rollback.sh <release_name>}"

RELEASES_DIR="/var/www/pst_releases"
LIVE_LINK="/var/www/html/pst"
LOG_FILE="$RELEASES_DIR/deploy.log"
RELEASE_DIR="$RELEASES_DIR/$RELEASE_NAME"

if [[ ! -d "$RELEASE_DIR" ]]; then
  echo "ERROR: release '$RELEASE_NAME' not found at $RELEASE_DIR." >&2
  echo "Available releases:" >&2
  ls -1 "$RELEASES_DIR" >&2
  exit 1
fi

echo "==> Atomically pointing $LIVE_LINK at $RELEASE_DIR"
TMP_LINK="$LIVE_LINK.tmp-$$"
ln -s "$RELEASE_DIR" "$TMP_LINK"
mv -T "$TMP_LINK" "$LIVE_LINK"

echo "$(date -Iseconds)  ROLLBACK  $RELEASE_NAME" >> "$LOG_FILE"

echo "Rolled back: $LIVE_LINK -> $RELEASE_DIR"
