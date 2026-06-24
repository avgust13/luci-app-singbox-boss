#!/bin/sh
# SPDX-License-Identifier: GPL-2.0-only
#
# Emergency rollback watcher for singbox-boss.
# Launched detached (setsid) by the rpcd "apply" method as:
#     setsid /usr/share/singbox-boss/rollback-timer.sh <seconds> &
#
# Waits <seconds>; if the user has not confirmed connectivity in the UI
# (which drops RUN_DIR/confirm, and also kills this PID), it restores the
# previous config and restarts sing-box. This protects against a config
# that passes "sing-box check" but breaks the chain / locks the user out.

RUN_DIR=/var/run/singbox-boss
SB_CONFIG=/etc/sing-box/config.json
SB_PREV=/etc/sing-box/config.previous.json
SECS="${1:-60}"

mkdir -p "$RUN_DIR"
echo $$ > "$RUN_DIR/timer.pid"
rm -f "$RUN_DIR/confirm"

i=0
while [ "$i" -lt "$SECS" ]; do
	if [ -f "$RUN_DIR/confirm" ]; then
		rm -f "$RUN_DIR/confirm" "$RUN_DIR/timer.pid"
		exit 0
	fi
	sleep 1
	i=$((i + 1))
done

# Final check, then roll back.
if [ -f "$RUN_DIR/confirm" ]; then
	rm -f "$RUN_DIR/confirm" "$RUN_DIR/timer.pid"
	exit 0
fi

logger -t singbox-boss "emergency rollback: no confirmation within ${SECS}s, restoring previous config"
if [ -f "$SB_PREV" ]; then
	cp -f "$SB_PREV" "$SB_CONFIG"
	chmod 600 "$SB_CONFIG"
	/etc/init.d/sing-box restart
fi
rm -f "$RUN_DIR/timer.pid"
exit 0
