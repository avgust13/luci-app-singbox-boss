#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
# Dev-host helper: scp the source tree to the router, then run install.sh remotely.
# Usage: scripts/deploy.sh [user@host]   (default root@192.168.8.1)
set -e

TARGET="${1:-root@192.168.8.1}"
SRC="$(cd "$(dirname "$0")/.." && pwd)"
DEST="/tmp/singbox-boss-src"

echo "Deploying $SRC -> $TARGET:$DEST"
ssh "$TARGET" "rm -rf $DEST && mkdir -p $DEST"
scp -r "$SRC/root" "$SRC/htdocs" "$SRC/scripts" "$TARGET:$DEST/"
ssh "$TARGET" "sh $DEST/scripts/install.sh"
